# PocketOps Desktop Agent

Small Python server that lets the Workstation app monitor and control this PC over your local Wi-Fi.

## Setup (Windows)

1. Install **Python 3.9+** from https://www.python.org/downloads/ (tick *Add Python to PATH*).
2. Double-click **`start_agent.bat`**. The first run installs `psutil` and `pillow`.
3. When Windows Firewall asks, allow access on **Private networks**.
4. The window shows the PC address (e.g. `192.168.1.20:47800`) and an 8-character **pairing code**.
5. In the app: **Ops → Add desktop → Scan**, pick your PC, enter the code, **Connect**.

Keep the window open while you want to monitor the PC. To start it with Windows, put a shortcut to `start_agent.bat` in `shell:startup`.

## Options

```powershell
python pocketops_agent.py --port 47800 --name "Work PC"
python pocketops_agent.py --reset-token     # new pairing code (re-pair the phone)
```

Config (pairing code + managed dev servers) lives in `%APPDATA%\PocketOps\config.json`. Set `POCKETOPS_HOME` to use another folder.

## What it exposes

- HTTP API on TCP **47800** (every call needs the pairing code in the `X-Token` header).
- UDP **47801** for "Scan network" discovery (it only replies with the PC name and port).

GPU usage comes from `nvidia-smi` on NVIDIA cards and from Windows performance counters for other GPUs. Screenshots need Pillow.

## Security notes

Anyone on your network who has the pairing code can run commands on this PC, the same as you can from the app. Use it on trusted home or office Wi-Fi only, don't forward the ports to the internet, and run `--reset-token` if the code leaks. Actions like shutdown, ending processes, and assistant-run commands always ask for confirmation in the app.
