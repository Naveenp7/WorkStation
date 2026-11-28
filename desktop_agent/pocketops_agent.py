#!/usr/bin/env python3
"""
PocketOps Desktop Agent
=======================
Runs on your Windows PC and lets the Personal AI Workstation mobile app
monitor and control it over your local Wi-Fi network.

  * Live CPU / RAM / GPU / disk / network / battery stats
  * Process list + kill
  * Listening ports & dev-server detection
  * Managed dev servers (start / stop / restart / logs / health)
  * Remote commands (PowerShell / cmd), quick actions, clipboard, screenshot

Everything stays on your LAN. Every request (except discovery and ping) must
carry the pairing token shown when the agent starts.

Usage:  python pocketops_agent.py [--port 47800] [--name "My PC"]
"""

import argparse
import base64
import collections
import io
import json
import os
import platform
import secrets
import shutil
import socket
import subprocess
import sys
import threading
import time
import traceback
import uuid
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs
from urllib.request import Request, urlopen

try:
    import psutil
except ImportError:
    print("psutil is required. Install it with:  pip install psutil")
    sys.exit(1)

try:
    from PIL import ImageGrab  # optional, for screenshots
except Exception:  # pragma: no cover
    ImageGrab = None

try:  # optional: lets PocketOps show what is playing (pip install winsdk)
    import asyncio
    from winsdk.windows.media.control import         GlobalSystemMediaTransportControlsSessionManager as _MediaManager
except Exception:  # pragma: no cover
    _MediaManager = None

VERSION = "1.1.0"
IS_WIN = os.name == "nt"
DISCOVERY_PORT = 47801
CREATE_NO_WINDOW = 0x08000000 if IS_WIN else 0

CONFIG_DIR = os.environ.get("POCKETOPS_HOME") or os.path.join(os.environ.get("APPDATA") or os.path.expanduser("~"), "PocketOps")
CONFIG_PATH = os.path.join(CONFIG_DIR, "config.json")


# ───────────────────────────── config ─────────────────────────────

def load_config():
    os.makedirs(CONFIG_DIR, exist_ok=True)
    cfg = {}
    if os.path.exists(CONFIG_PATH):
        try:
            with open(CONFIG_PATH, "r", encoding="utf-8") as f:
                cfg = json.load(f)
        except Exception:
            cfg = {}
    if not cfg.get("token"):
        alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        cfg["token"] = "".join(secrets.choice(alphabet) for _ in range(8))
    cfg.setdefault("servers", [])
    cfg.setdefault("name", socket.gethostname())
    save_config(cfg)
    return cfg


def save_config(cfg):
    os.makedirs(CONFIG_DIR, exist_ok=True)
    tmp = CONFIG_PATH + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2)
    os.replace(tmp, CONFIG_PATH)


CFG = load_config()
CFG_LOCK = threading.Lock()


# ───────────────────────────── sampler ─────────────────────────────

class Sampler(threading.Thread):
    """Background thread that keeps rate-based metrics fresh."""

    def __init__(self):
        super().__init__(daemon=True)
        self.lock = threading.Lock()
        self.cpu = 0.0
        self.per_core = []
        self.net_up = 0.0
        self.net_down = 0.0
        self.disk_read = 0.0
        self.disk_write = 0.0
        self.gpus = []
        self.procs = []
        self.history = collections.deque(maxlen=600)  # ~10 minutes at 1s
        self._proc_cache = {}
        self._last_gpu = 0
        self._last_procs = 0
        self._plock = threading.Lock()
        self._total_mem = psutil.virtual_memory().total or 1
        self.last_client = 0.0         # last authenticated request from the app
        self.last_procs_request = 0.0  # last time the Processes screen asked
        self._gpu_name = None
        psutil.cpu_percent(None)
        psutil.cpu_percent(None, percpu=True)

    def run(self):
        last_net = psutil.net_io_counters()
        last_disk = psutil.disk_io_counters() if hasattr(psutil, "disk_io_counters") else None
        last_t = time.time()
        while True:
            # Adaptive: full detail only while the phone is looking.
            active = time.time() - self.last_client < 20
            time.sleep(1 if active else 5)
            try:
                now = time.time()
                dt = max(now - last_t, 0.001)
                cpu = psutil.cpu_percent(None)
                per_core = psutil.cpu_percent(None, percpu=True)
                net = psutil.net_io_counters()
                up = (net.bytes_sent - last_net.bytes_sent) / dt
                down = (net.bytes_recv - last_net.bytes_recv) / dt
                last_net = net
                dr = dw = 0.0
                try:
                    disk = psutil.disk_io_counters()
                    if disk and last_disk:
                        dr = (disk.read_bytes - last_disk.read_bytes) / dt
                        dw = (disk.write_bytes - last_disk.write_bytes) / dt
                    last_disk = disk
                except Exception:
                    pass
                last_t = now
                mem = psutil.virtual_memory().percent
                with self.lock:
                    self.cpu, self.per_core = cpu, per_core
                    self.net_up, self.net_down = max(up, 0), max(down, 0)
                    self.disk_read, self.disk_write = max(dr, 0), max(dw, 0)
                    gpu_util = self.gpus[0]["util"] if self.gpus else None
                    self.history.append({"t": int(now * 1000), "cpu": cpu, "mem": mem,
                                         "up": self.net_up, "down": self.net_down, "gpu": gpu_util})
                if now - self.last_procs_request < 15 and now - self._last_procs > 3:
                    self._last_procs = now
                    self._sample_procs()
                if active and now - self._last_gpu > 4:
                    self._last_gpu = now
                    self._sample_gpu()
            except Exception:
                traceback.print_exc()

    def _sample_procs(self):
        with self._plock:
            self._sample_procs_locked()

    def _sample_procs_locked(self):
        cores = psutil.cpu_count() or 1
        out = []
        seen = set()
        # Only cheap attributes on every pass; the slow owner lookup is cached per process.
        for p in psutil.process_iter(["pid", "name", "memory_info", "create_time"]):
            try:
                pid = p.info["pid"]
                seen.add(pid)
                cached = self._proc_cache.get(pid)
                if cached is None or cached[0].info.get("create_time") != p.info.get("create_time"):
                    try:
                        user = (p.username() or "").split("\\")[-1]
                    except (psutil.AccessDenied, OSError):
                        user = ""
                    cached = (p, user)
                    self._proc_cache[pid] = cached
                    p.cpu_percent(None)
                    cpu = 0.0
                else:
                    cpu = cached[0].cpu_percent(None) / cores
                mi = p.info.get("memory_info")
                rss = mi.rss if mi else 0
                out.append({
                    "pid": pid,
                    "name": p.info.get("name") or "?",
                    "user": cached[1],
                    "cpu": round(cpu, 1),
                    "mem": round(rss / self._total_mem * 100, 2),
                    "rss": rss,
                    "status": "running",
                })
            except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
                continue
        for pid in list(self._proc_cache.keys()):
            if pid not in seen:
                self._proc_cache.pop(pid, None)
        out = [p for p in out if p["pid"] != 0 and p["name"] != "System Idle Process"]
        with self.lock:
            self.procs = out

    def _sample_gpu(self):
        gpus = []
        smi = shutil.which("nvidia-smi")
        if smi:
            try:
                r = subprocess.run(
                    [smi, "--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu",
                     "--format=csv,noheader,nounits"],
                    capture_output=True, text=True, timeout=5, creationflags=CREATE_NO_WINDOW)
                for line in r.stdout.strip().splitlines():
                    parts = [x.strip() for x in line.split(",")]
                    if len(parts) >= 5:
                        gpus.append({
                            "name": parts[0],
                            "util": _num(parts[1]),
                            "mem_used": _num(parts[2]) * 1024 * 1024,
                            "mem_total": _num(parts[3]) * 1024 * 1024,
                            "temp": _num(parts[4]),
                        })
            except Exception:
                pass
        if not gpus and IS_WIN:
            try:
                if self._gpu_name is None:
                    r = subprocess.run(
                        ["powershell", "-NoProfile", "-Command",
                         "(Get-CimInstance Win32_VideoController | Select-Object -First 1 -ExpandProperty Name)"],
                        capture_output=True, text=True, timeout=10, creationflags=CREATE_NO_WINDOW)
                    self._gpu_name = r.stdout.strip() or "GPU"
                r = subprocess.run(
                    ["powershell", "-NoProfile", "-Command",
                     "$s=(Get-Counter '\\GPU Engine(*engtype_3D)\\Utilization Percentage' -ErrorAction SilentlyContinue).CounterSamples;"
                     "if($s){[math]::Round(($s | Measure-Object -Property CookedValue -Sum).Sum,1)}else{-1}"],
                    capture_output=True, text=True, timeout=10, creationflags=CREATE_NO_WINDOW)
                util = _num(r.stdout.strip(), -1)
                if util >= 0:
                    gpus.append({"name": self._gpu_name, "util": min(util, 100.0),
                                 "mem_used": None, "mem_total": None, "temp": None})
            except Exception:
                pass
        with self.lock:
            self.gpus = gpus


def _num(s, default=0.0):
    try:
        return float(str(s).replace(",", "."))
    except Exception:
        return default


SAMPLER = Sampler()


# ───────────────────────────── system info ─────────────────────────────

VIRTUAL_IFACES = ("vethernet", "wsl", "hyper-v", "virtualbox", "vmware", "vmnet", "loopback", "docker", "tailscale", "zerotier")


def local_ips():
    ips = []
    for name, addrs in psutil.net_if_addrs().items():
        for a in addrs:
            if a.family == socket.AF_INET and not a.address.startswith("127.") and not a.address.startswith("169.254"):
                if any(v in name.lower() for v in VIRTUAL_IFACES):
                    continue  # WSL, Hyper-V, VPN and VM adapters can't be reached from the phone
                ips.append({"iface": name, "ip": a.address})
    return ips


def cpu_name():
    if IS_WIN:
        try:
            import winreg
            k = winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"HARDWARE\DESCRIPTION\System\CentralProcessor\0")
            return winreg.QueryValueEx(k, "ProcessorNameString")[0].strip()
        except Exception:
            pass
    return platform.processor() or platform.machine()


CPU_NAME = cpu_name()


def stats():
    vm = psutil.virtual_memory()
    sw = psutil.swap_memory()
    disks = []
    for part in psutil.disk_partitions(all=False):
        if IS_WIN and ("cdrom" in part.opts or part.fstype == ""):
            continue
        try:
            u = psutil.disk_usage(part.mountpoint)
            disks.append({"mount": part.mountpoint, "fs": part.fstype, "total": u.total,
                          "used": u.used, "free": u.free, "percent": u.percent})
        except Exception:
            continue
    battery = None
    try:
        b = psutil.sensors_battery()
        if b:
            battery = {"percent": b.percent, "plugged": b.power_plugged,
                       "secs_left": b.secsleft if isinstance(b.secsleft, int) and b.secsleft > 0 else None}
    except Exception:
        pass
    freq = None
    try:
        f = psutil.cpu_freq()
        freq = f.current if f else None
    except Exception:
        pass
    net = psutil.net_io_counters()
    with SAMPLER.lock:
        data = {
            "cpu": {"percent": SAMPLER.cpu, "per_core": SAMPLER.per_core, "freq": freq,
                    "cores": psutil.cpu_count(logical=False), "threads": psutil.cpu_count(), "name": CPU_NAME},
            "mem": {"total": vm.total, "used": vm.total - vm.available, "available": vm.available,
                    "percent": vm.percent, "swap_total": sw.total, "swap_used": sw.used},
            "disks": disks,
            "disk_io": {"read": SAMPLER.disk_read, "write": SAMPLER.disk_write},
            "net": {"up": SAMPLER.net_up, "down": SAMPLER.net_down,
                    "total_sent": net.bytes_sent, "total_recv": net.bytes_recv},
            "gpus": list(SAMPLER.gpus),
            "battery": battery,
            "uptime": int(time.time() - psutil.boot_time()),
            "hostname": socket.gethostname(),
            "os": f"{platform.system()} {platform.release()} ({platform.version()})",
            "user": os.environ.get("USERNAME") or os.environ.get("USER") or "",
            "process_count": len(psutil.pids()),
            "time": int(time.time() * 1000),
        }
    return data


# ───────────────────────────── ports / dev servers ─────────────────────────────

DEV_HINTS = {
    "node": "Node.js", "python": "Python", "pythonw": "Python", "java": "Java", "dotnet": ".NET",
    "php": "PHP", "ruby": "Ruby", "go": "Go", "deno": "Deno", "bun": "Bun", "nginx": "nginx",
    "httpd": "Apache", "docker": "Docker", "com.docker": "Docker", "postgres": "PostgreSQL",
    "mysqld": "MySQL", "mongod": "MongoDB", "redis-server": "Redis", "code": "VS Code", "studio64": "Android Studio",
    "dart": "Dart", "flutter": "Flutter", "uvicorn": "Python", "gunicorn": "Python",
}


def listening_ports():
    out = {}
    try:
        conns = psutil.net_connections(kind="inet")
    except Exception:
        conns = []
    for c in conns:
        if c.status != psutil.CONN_LISTEN or not c.laddr:
            continue
        port = c.laddr.port
        if port in out:
            continue
        name, cmd = "", ""
        if c.pid:
            try:
                p = psutil.Process(c.pid)
                name = p.name()
                try:
                    cmd = " ".join(p.cmdline())[:300]
                except Exception:
                    cmd = ""
            except Exception:
                pass
        base = name.lower().replace(".exe", "")
        kind = DEV_HINTS.get(base, "")
        out[port] = {"port": port, "address": c.laddr.ip, "pid": c.pid, "process": name,
                     "cmdline": cmd, "kind": kind, "dev": bool(kind) or port in (3000, 3001, 4200, 5000, 5173, 8000, 8080, 8081, 8888, 9000)}
    return sorted(out.values(), key=lambda x: (not x["dev"], x["port"]))


def port_open(port, host="127.0.0.1"):
    try:
        with socket.create_connection((host, int(port)), timeout=0.4):
            return True
    except Exception:
        return False


def http_health(url, timeout=4):
    t = time.time()
    try:
        req = Request(url, headers={"User-Agent": "PocketOps"})
        with urlopen(req, timeout=timeout) as r:
            return {"ok": 200 <= r.status < 400, "status": r.status, "ms": int((time.time() - t) * 1000)}
    except Exception as e:
        code = getattr(e, "code", None)
        return {"ok": False, "status": code, "ms": int((time.time() - t) * 1000), "error": str(e)[:200]}


class ManagedServer:
    def __init__(self, sid):
        self.id = sid
        self.proc = None
        self.logs = collections.deque(maxlen=3000)
        self.started = None
        self.lock = threading.Lock()

    def running(self):
        return self.proc is not None and self.proc.poll() is None

    def start(self, command, cwd):
        if self.running():
            return
        if cwd and not os.path.isdir(cwd):
            raise ValueError(f"Working directory not found: {cwd}")
        self.logs.append(f"$ {command}")
        kwargs = dict(cwd=cwd or None, shell=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                      stdin=subprocess.DEVNULL, bufsize=1, text=True, encoding="utf-8", errors="replace")
        if IS_WIN:
            kwargs["creationflags"] = subprocess.CREATE_NEW_PROCESS_GROUP | CREATE_NO_WINDOW
        else:
            kwargs["start_new_session"] = True
        self.proc = subprocess.Popen(command, **kwargs)
        self.started = time.time()
        threading.Thread(target=self._pump, args=(self.proc,), daemon=True).start()

    def _pump(self, proc):
        try:
            for line in proc.stdout:
                self.logs.append(line.rstrip("\n"))
        except Exception:
            pass
        code = proc.wait()
        self.logs.append(f"[process exited with code {code}]")

    def stop(self):
        if not self.running():
            return
        pid = self.proc.pid
        if IS_WIN:
            subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True, creationflags=CREATE_NO_WINDOW)
        else:
            try:
                os.killpg(os.getpgid(pid), 15)
            except Exception:
                self.proc.terminate()
        try:
            self.proc.wait(timeout=5)
        except Exception:
            pass
        self.logs.append("[stopped by PocketOps]")


MANAGED = {}


def server_status(s):
    m = MANAGED.get(s["id"])
    running = bool(m and m.running())
    port = s.get("port")
    listening = port_open(port) if port else None
    health = None
    if s.get("health_url") and (running or listening):
        health = http_health(s["health_url"], timeout=3)
    return {**s, "running": running, "managed_pid": m.proc.pid if running else None,
            "listening": listening, "health": health,
            "started": int(m.started * 1000) if running and m.started else None}


# ───────────────────────────── actions ─────────────────────────────

def run_command(command, cwd=None, timeout=60, shell="powershell"):
    t = time.time()
    if cwd and not os.path.isdir(cwd):
        return {"code": -1, "stdout": "", "stderr": f"Directory not found: {cwd}", "ms": 0}
    if IS_WIN:
        if shell == "cmd":
            args = ["cmd", "/c", command]
        else:
            args = ["powershell", "-NoProfile", "-NonInteractive", "-Command",
                    "[Console]::OutputEncoding=[Text.Encoding]::UTF8; " + command]
    else:
        args = ["/bin/bash", "-lc", command]
    try:
        r = subprocess.run(args, cwd=cwd or None, capture_output=True, timeout=timeout,
                           stdin=subprocess.DEVNULL, creationflags=CREATE_NO_WINDOW)
        out = r.stdout.decode("utf-8", errors="replace")
        err = r.stderr.decode("utf-8", errors="replace")
        return {"code": r.returncode, "stdout": out[-60000:], "stderr": err[-20000:], "ms": int((time.time() - t) * 1000)}
    except subprocess.TimeoutExpired:
        return {"code": -1, "stdout": "", "stderr": f"Timed out after {timeout}s", "ms": int((time.time() - t) * 1000)}
    except Exception as e:
        return {"code": -1, "stdout": "", "stderr": str(e), "ms": int((time.time() - t) * 1000)}


def ps_quote(s):
    return "'" + str(s).replace("'", "''") + "'"


def do_action(action, value):
    value = value or ""
    if action == "lock":
        if IS_WIN:
            subprocess.Popen(["rundll32.exe", "user32.dll,LockWorkStation"])
        else:
            subprocess.Popen(["loginctl", "lock-session"])
        return "Screen locked"
    if action == "sleep":
        if IS_WIN:
            subprocess.Popen(["rundll32.exe", "powrprof.dll,SetSuspendState", "0,1,0"])
        else:
            subprocess.Popen(["systemctl", "suspend"])
        return "Going to sleep"
    if action == "shutdown":
        subprocess.Popen(["shutdown", "/s", "/t", "30"] if IS_WIN else ["shutdown", "-h", "+1"])
        return "Shutting down in 30 seconds (cancel available)"
    if action == "restart":
        subprocess.Popen(["shutdown", "/r", "/t", "30"] if IS_WIN else ["shutdown", "-r", "+1"])
        return "Restarting in 30 seconds (cancel available)"
    if action == "cancel_shutdown":
        subprocess.Popen(["shutdown", "/a"] if IS_WIN else ["shutdown", "-c"])
        return "Shutdown cancelled"
    if action == "open_url":
        url = value if "://" in value else "https://" + value
        webbrowser.open(url)
        return f"Opened {url}"
    if action == "open_app":
        if IS_WIN:
            os.startfile(value) if os.path.exists(value) else subprocess.Popen(value, shell=True)
        else:
            subprocess.Popen(value, shell=True)
        return f"Launched {value}"
    if action == "open_folder":
        if IS_WIN:
            os.startfile(value)
        else:
            subprocess.Popen(["xdg-open", value])
        return f"Opened {value}"
    if action == "notify":
        if IS_WIN:
            script = ("Add-Type -AssemblyName PresentationFramework;"
                      f"[System.Windows.MessageBox]::Show({ps_quote(value)}, 'PocketOps') | Out-Null")
            subprocess.Popen(["powershell", "-NoProfile", "-WindowStyle", "Hidden", "-Command", script],
                             creationflags=CREATE_NO_WINDOW)
        return "Message shown on desktop"
    if action == "clipboard_set":
        if IS_WIN:
            subprocess.run(["powershell", "-NoProfile", "-Command", f"Set-Clipboard -Value {ps_quote(value)}"],
                           creationflags=CREATE_NO_WINDOW, timeout=10)
        return "Copied to desktop clipboard"
    if action == "volume_mute":
        if IS_WIN:
            subprocess.run(["powershell", "-NoProfile", "-Command",
                            "(New-Object -ComObject WScript.Shell).SendKeys([char]173)"], creationflags=CREATE_NO_WINDOW)
        return "Toggled mute"
    raise ValueError(f"Unknown action: {action}")


def get_clipboard():
    if IS_WIN:
        r = subprocess.run(["powershell", "-NoProfile", "-Command", "Get-Clipboard -Raw"],
                           capture_output=True, timeout=10, creationflags=CREATE_NO_WINDOW)
        return r.stdout.decode("utf-8", errors="replace").rstrip("\r\n")
    return ""


def screenshot_png():
    if ImageGrab is None:
        raise RuntimeError("Screenshots need Pillow:  pip install pillow")
    img = ImageGrab.grab(all_screens=True)
    max_w = 1920
    if img.width > max_w:
        img = img.resize((max_w, int(img.height * max_w / img.width)))
    buf = io.BytesIO()
    img.save(buf, format="PNG", optimize=True)
    return buf.getvalue()



# ───────────────────────────── media ─────────────────────────────

MEDIA_KEYS = {"play_pause": 0xB3, "next": 0xB0, "previous": 0xB1, "stop": 0xB2,
              "volume_up": 0xAF, "volume_down": 0xAE, "mute": 0xAD}


def media_key(action):
    vk = MEDIA_KEYS.get(action)
    if vk is None:
        raise ValueError(f"Unknown media action: {action}")
    if not IS_WIN:
        raise RuntimeError("Media keys are only supported on Windows")
    import ctypes
    user32 = ctypes.windll.user32
    user32.keybd_event(vk, 0, 0, 0)
    user32.keybd_event(vk, 0, 2, 0)  # KEYEVENTF_KEYUP


def now_playing():
    if _MediaManager is None:
        return {"available": False}

    async def _read():
        mgr = await _MediaManager.request_async()
        s = mgr.get_current_session()
        if s is None:
            return {"available": True, "playing": False, "title": "", "artist": "", "app": ""}
        props = await s.try_get_media_properties_async()
        info = s.get_playback_info()
        app = (s.source_app_user_model_id or "").split("!")[-1].replace(".exe", "")
        return {"available": True, "playing": int(info.playback_status) == 4,
                "title": props.title or "", "artist": props.artist or "", "album": props.album_title or "", "app": app}

    try:
        return asyncio.run(_read())
    except Exception as e:
        return {"available": True, "playing": False, "title": "", "artist": "", "app": "", "error": str(e)[:120]}


# ───────────────────────────── files ─────────────────────────────

def _quick_places():
    home = os.path.expanduser("~")
    places = []
    for name in ("Desktop", "Downloads", "Documents", "Pictures", "Videos", "Music"):
        p = os.path.join(home, name)
        if os.path.isdir(p):
            places.append({"name": name, "path": p})
    places.append({"name": "Home", "path": home})
    return places


def list_dir(path):
    if not path:
        drives = []
        for part in psutil.disk_partitions(all=False):
            if IS_WIN and ("cdrom" in part.opts or part.fstype == ""):
                continue
            try:
                u = psutil.disk_usage(part.mountpoint)
                drives.append({"name": part.mountpoint, "path": part.mountpoint, "is_dir": True, "drive": True,
                               "size": u.total, "free": u.free})
            except Exception:
                continue
        return {"path": "", "parent": None, "entries": drives, "places": _quick_places()}
    path = os.path.abspath(path)
    if not os.path.isdir(path):
        raise FileNotFoundError(f"Folder not found: {path}")
    entries = []
    with os.scandir(path) as it:
        for e in it:
            try:
                if e.name.startswith(".") or e.name in ("desktop.ini", "$RECYCLE.BIN", "System Volume Information"):
                    continue
                st = e.stat(follow_symlinks=False)
                is_dir = e.is_dir(follow_symlinks=False)
                entries.append({"name": e.name, "path": e.path, "is_dir": is_dir,
                                "size": 0 if is_dir else st.st_size, "modified": int(st.st_mtime * 1000)})
            except (PermissionError, OSError):
                continue
    entries.sort(key=lambda x: (not x["is_dir"], x["name"].lower()))
    parent = os.path.dirname(path)
    if parent == path:
        parent = ""
    writable = False
    try:
        probe = os.path.join(path, f".pocketops-{uuid.uuid4().hex[:6]}")
        with open(probe, "wb"):
            pass
        os.remove(probe)
        writable = True
    except Exception:
        writable = False
    return {"path": path, "parent": parent, "entries": entries[:3000], "truncated": len(entries) > 3000, "writable": writable}


def unique_path(folder, name):
    base, ext = os.path.splitext(os.path.basename(name))
    candidate = os.path.join(folder, base + ext)
    n = 1
    while os.path.exists(candidate):
        candidate = os.path.join(folder, f"{base} ({n}){ext}")
        n += 1
    return candidate

# ───────────────────────────── HTTP API ─────────────────────────────

class Handler(BaseHTTPRequestHandler):
    server_version = "PocketOps/" + VERSION

    def log_message(self, fmt, *args):
        pass

    def _send(self, code, payload=None, raw=None, ctype="application/json"):
        body = raw if raw is not None else json.dumps(payload if payload is not None else {}).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def _authed(self):
        ok = self._token_ok()
        if ok:
            SAMPLER.last_client = time.time()
        return ok

    def _token_ok(self):
        tok = self.headers.get("X-Token", "").strip().upper().replace("-", "").replace(" ", "")
        return secrets.compare_digest(tok.encode("utf-8"), CFG["token"].encode("utf-8"))

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        if n <= 0:
            return {}
        raw = self.rfile.read(n)
        try:
            return json.loads(raw.decode("utf-8"))
        except Exception:
            return {}

    def do_GET(self):
        self._route("GET")

    def do_POST(self):
        self._route("POST")

    def do_DELETE(self):
        self._route("DELETE")

    def _route(self, method):
        url = urlparse(self.path)
        path = url.path.rstrip("/")
        q = {k: v[0] for k, v in parse_qs(url.query).items()}
        try:
            if path == "/api/ping":
                return self._send(200, {"app": "pocketops", "name": CFG["name"], "version": VERSION,
                                        "os": platform.system(), "auth": self._token_ok()})
            if not self._authed():
                return self._send(401, {"error": "Invalid pairing code"})

            if path == "/api/stats" and method == "GET":
                return self._send(200, stats())
            if path == "/api/history" and method == "GET":
                with SAMPLER.lock:
                    return self._send(200, {"samples": list(SAMPLER.history)})
            if path == "/api/system" and method == "GET":
                vm = psutil.virtual_memory()
                return self._send(200, {
                    "name": CFG["name"], "hostname": socket.gethostname(),
                    "os": f"{platform.system()} {platform.release()}", "os_version": platform.version(),
                    "cpu": CPU_NAME, "cores": psutil.cpu_count(logical=False), "threads": psutil.cpu_count(),
                    "ram": vm.total, "python": platform.python_version(), "ips": local_ips(),
                    "boot_time": int(psutil.boot_time() * 1000), "agent_version": VERSION,
                    "screenshot": ImageGrab is not None,
                })
            if path == "/api/processes" and method == "GET":
                if time.time() - SAMPLER.last_procs_request > 15 and not SAMPLER.procs:
                    # cold start: one pass now; CPU % fills in on the next refresh
                    SAMPLER._sample_procs()
                SAMPLER.last_procs_request = time.time()
                sort = q.get("sort", "cpu")
                limit = int(q.get("limit", "150"))
                with SAMPLER.lock:
                    procs = list(SAMPLER.procs)
                key = {"cpu": lambda p: p["cpu"], "mem": lambda p: p["rss"], "name": lambda p: p["name"].lower()}.get(sort, lambda p: p["cpu"])
                procs.sort(key=key, reverse=(sort != "name"))
                return self._send(200, {"processes": procs[:limit], "total": len(procs)})
            if path == "/api/processes/kill" and method == "POST":
                b = self._body()
                pid = int(b.get("pid"))
                p = psutil.Process(pid)
                name = p.name()
                if IS_WIN and b.get("tree"):
                    subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True, creationflags=CREATE_NO_WINDOW)
                else:
                    p.kill()
                return self._send(200, {"ok": True, "message": f"Ended {name} ({pid})"})
            if path == "/api/network" and method == "GET":
                stats_if = psutil.net_if_stats()
                io_if = psutil.net_io_counters(pernic=True)
                ifaces = []
                for name, addrs in psutil.net_if_addrs().items():
                    st = stats_if.get(name)
                    io_ = io_if.get(name)
                    ipv4 = [a.address for a in addrs if a.family == socket.AF_INET]
                    ifaces.append({"name": name, "ipv4": ipv4, "up": bool(st and st.isup), "speed": st.speed if st else 0,
                                   "sent": io_.bytes_sent if io_ else 0, "recv": io_.bytes_recv if io_ else 0})
                ifaces.sort(key=lambda x: (not x["up"], -(x["sent"] + x["recv"])))
                try:
                    conns = psutil.net_connections(kind="inet")
                    established = sum(1 for c in conns if c.status == psutil.CONN_ESTABLISHED)
                    listening = sum(1 for c in conns if c.status == psutil.CONN_LISTEN)
                except Exception:
                    established = listening = 0
                return self._send(200, {"interfaces": ifaces, "established": established, "listening": listening})
            if path == "/api/ports" and method == "GET":
                return self._send(200, {"ports": listening_ports()})
            if path == "/api/health" and method == "GET":
                return self._send(200, http_health(q.get("url", "")))

            if path == "/api/servers" and method == "GET":
                with CFG_LOCK:
                    servers = list(CFG["servers"])
                return self._send(200, {"servers": [server_status(s) for s in servers]})
            if path == "/api/servers" and method == "POST":
                b = self._body()
                if not b.get("name") or not b.get("command"):
                    return self._send(400, {"error": "name and command are required"})
                with CFG_LOCK:
                    sid = b.get("id") or uuid.uuid4().hex[:10]
                    entry = {"id": sid, "name": b["name"], "command": b["command"], "cwd": b.get("cwd", ""),
                             "port": int(b["port"]) if str(b.get("port") or "").isdigit() else None,
                             "health_url": b.get("health_url", "")}
                    CFG["servers"] = [s for s in CFG["servers"] if s["id"] != sid] + [entry]
                    save_config(CFG)
                return self._send(200, {"ok": True, "server": entry})
            if path.startswith("/api/servers/"):
                parts = path.split("/")
                sid = parts[3]
                action = parts[4] if len(parts) > 4 else None
                with CFG_LOCK:
                    s = next((x for x in CFG["servers"] if x["id"] == sid), None)
                if s is None:
                    return self._send(404, {"error": "Server not found"})
                m = MANAGED.setdefault(sid, ManagedServer(sid))
                if method == "DELETE" and action is None:
                    m.stop()
                    with CFG_LOCK:
                        CFG["servers"] = [x for x in CFG["servers"] if x["id"] != sid]
                        save_config(CFG)
                    MANAGED.pop(sid, None)
                    return self._send(200, {"ok": True})
                if action == "start":
                    m.start(s["command"], s.get("cwd"))
                    return self._send(200, {"ok": True, "message": f"Started {s['name']}"})
                if action == "stop":
                    m.stop()
                    return self._send(200, {"ok": True, "message": f"Stopped {s['name']}"})
                if action == "restart":
                    m.stop()
                    time.sleep(0.8)
                    m.start(s["command"], s.get("cwd"))
                    return self._send(200, {"ok": True, "message": f"Restarted {s['name']}"})
                if action == "logs":
                    n = int(q.get("lines", "300"))
                    return self._send(200, {"lines": list(m.logs)[-n:]})
                return self._send(404, {"error": "Unknown server action"})

            if path == "/api/exec" and method == "POST":
                b = self._body()
                cmd = (b.get("command") or "").strip()
                if not cmd:
                    return self._send(400, {"error": "command is required"})
                timeout = min(int(b.get("timeout") or 60), 600)
                return self._send(200, run_command(cmd, b.get("cwd") or None, timeout, b.get("shell", "powershell")))
            if path == "/api/action" and method == "POST":
                b = self._body()
                msg = do_action(b.get("action"), b.get("value"))
                return self._send(200, {"ok": True, "message": msg})
            if path == "/api/files/list" and method == "GET":
                return self._send(200, list_dir(q.get("path", "")))
            if path == "/api/files/download" and method == "GET":
                fp = os.path.abspath(q.get("path", ""))
                if not os.path.isfile(fp):
                    return self._send(404, {"error": "File not found"})
                size = os.path.getsize(fp)
                self.send_response(200)
                self.send_header("Content-Type", "application/octet-stream")
                self.send_header("Content-Length", str(size))
                self.send_header("Content-Disposition", 'attachment; filename="%s"' % os.path.basename(fp).replace('"', ""))
                self.end_headers()
                with open(fp, "rb") as fh:
                    while True:
                        chunk = fh.read(256 * 1024)
                        if not chunk:
                            break
                        self.wfile.write(chunk)
                return
            if path == "/api/files/upload" and method == "POST":
                folder = os.path.abspath(q.get("dir", ""))
                name = os.path.basename(q.get("name", "") or "upload.bin")
                if not os.path.isdir(folder):
                    return self._send(404, {"error": "Folder not found"})
                n = int(self.headers.get("Content-Length") or 0)
                target = unique_path(folder, name)
                with open(target, "wb") as out:
                    left = n
                    while left > 0:
                        chunk = self.rfile.read(min(256 * 1024, left))
                        if not chunk:
                            break
                        out.write(chunk)
                        left -= len(chunk)
                return self._send(200, {"ok": True, "path": target, "message": f"Saved to {target}"})
            if path == "/api/media" and method == "GET":
                return self._send(200, now_playing())
            if path == "/api/media" and method == "POST":
                b = self._body()
                media_key(b.get("action"))
                time.sleep(0.25)
                return self._send(200, {"ok": True, **now_playing()})
            if path == "/api/clipboard" and method == "GET":
                return self._send(200, {"text": get_clipboard()})
            if path == "/api/screenshot" and method == "GET":
                png = screenshot_png()
                return self._send(200, raw=png, ctype="image/png")
            return self._send(404, {"error": "Not found"})
        except FileNotFoundError as e:
            return self._send(404, {"error": str(e)})
        except PermissionError:
            return self._send(403, {"error": "Windows denied access to this location"})
        except psutil.NoSuchProcess:
            return self._send(404, {"error": "Process no longer exists"})
        except psutil.AccessDenied:
            return self._send(403, {"error": "Access denied — run the agent as administrator for this action"})
        except Exception as e:
            traceback.print_exc()
            return self._send(500, {"error": str(e)})


# ───────────────────────────── discovery ─────────────────────────────

def discovery_loop(port):
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        sock.bind(("", DISCOVERY_PORT))
    except OSError as e:
        print(f"  (discovery disabled: {e})")
        return
    while True:
        try:
            data, addr = sock.recvfrom(1024)
            if data.strip() == b"POCKETOPS_DISCOVER":
                reply = json.dumps({"app": "pocketops", "name": CFG["name"], "port": port, "version": VERSION})
                sock.sendto(reply.encode("utf-8"), addr)
        except Exception:
            time.sleep(0.5)


def main():
    ap = argparse.ArgumentParser(description="PocketOps desktop agent")
    ap.add_argument("--port", type=int, default=int(os.environ.get("POCKETOPS_PORT", 47800)))
    ap.add_argument("--name", default=None, help="Display name for this PC")
    ap.add_argument("--reset-token", action="store_true", help="Generate a new pairing code")
    ap.add_argument("--code", action="store_true", help="Print this PC's address and pairing code, then exit")
    ap.add_argument("--background", action="store_true", help="Run silently and write output to agent.log in the PocketOps settings folder")
    args = ap.parse_args()

    if args.code:
        tok = CFG["token"]
        print(f"  PC name      : {CFG['name']}")
        for ip in local_ips():
            print(f"  Address      : {ip['ip']}:{args.port}   ({ip['iface']})")
        print(f"  Pairing code : {tok[:4]}-{tok[4:]}")
        return

    if args.background or sys.stdout is None:
        log_path = os.path.join(CONFIG_DIR, "agent.log")
        try:
            if os.path.exists(log_path) and os.path.getsize(log_path) > 1_000_000:
                os.replace(log_path, log_path + ".old")
        except OSError:
            pass
        log = open(log_path, "a", encoding="utf-8", buffering=1)
        sys.stdout = sys.stderr = log
        print()
        print(f"--- started {time.strftime('%Y-%m-%d %H:%M:%S')} ---")

    if args.name:
        CFG["name"] = args.name
    if args.reset_token:
        alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        CFG["token"] = "".join(secrets.choice(alphabet) for _ in range(8))
    save_config(CFG)

    try:
        httpd = ThreadingHTTPServer(("0.0.0.0", args.port), Handler)
    except OSError:
        print("=" * 56)
        print(f"  PocketOps is already running on port {args.port}.")
        print("  (Probably in the background via autostart — nothing to do.)")
        print(f"  Pairing code : {CFG['token'][:4]}-{CFG['token'][4:]}")
        print("=" * 56)
        return
    SAMPLER.start()
    threading.Thread(target=discovery_loop, args=(args.port,), daemon=True).start()

    tok = CFG["token"]
    print("=" * 56)
    print(f"  PocketOps Desktop Agent v{VERSION}")
    print("=" * 56)
    print(f"  PC name      : {CFG['name']}")
    for ip in local_ips():
        print(f"  Address      : {ip['ip']}:{args.port}   ({ip['iface']})")
    print(f"  Pairing code : {tok[:4]}-{tok[4:]}")
    print(f"  Screenshots  : {'enabled' if ImageGrab else 'disabled (pip install pillow)'}")
    print(f"  Now playing  : {'enabled' if _MediaManager else 'controls only (pip install winsdk for track info)'}")
    print("-" * 56)
    print("  In the app: PC tab > Find my PC, then type the pairing code.")
    print("  Keep this window open (or run install_autostart.bat once")
    print("  to start PocketOps silently with Windows). Ctrl+C stops it.")
    print("=" * 56)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping…")
        for m in MANAGED.values():
            try:
                m.stop()
            except Exception:
                pass


if __name__ == "__main__":
    main()
