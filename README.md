<div align="center">

<img src="docs/images/logo.png" width="96" alt="Workstation app icon" />

# Workstation

### Standby mode, PC monitor & AI assistant — for developers

**Workstation** is a free, open-source Android app that turns your phone into a **standby desk clock**, a **remote monitor and controller for your Windows PC or laptop**, and an **AI-powered second brain** — local-first, no account, your data stays on your phone.

<br/>

<a href="release/Workstation-v1.0.0.apk?raw=true"><img src="docs/images/btn-android.svg" height="56" alt="Download Workstation for Android (APK)" /></a>
&nbsp;&nbsp;
<a href="release/PocketOps-Agent.zip?raw=true"><img src="docs/images/btn-pc.svg" height="56" alt="Download the PC helper for Windows" /></a>

<br/><br/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/features-dark.svg" />
  <img src="docs/images/features-light.svg" width="780" alt="Features: Standby mode, PC monitor, phone to PC file transfer, remote control, AI assistant, second brain, tasks and focus timer, voice typing" />
</picture>

<br/><br/>

<img src="docs/images/hero_standby.png" alt="Android standby mode showing a desk clock, music controls and live PC CPU, RAM and GPU stats" width="100%" />

<sub><b>Standby mode</b> — turn your phone sideways: big clock, music controls, live PC stats and today's tasks. Swipe between pages.</sub>

<br/><br/>

<img src="docs/images/banner.png" alt="Workstation screens: Today dashboard, Work tasks, AI Assistant, PC monitor and Vault notes" width="100%" />

<sub><b>Today</b> · <b>Work</b> · <b>Assistant</b> · <b>PC</b> · <b>Vault</b></sub>

</div>

<br/>

## Why Workstation?

- 🕰️ **Standby mode for developers** — an always-on landscape desk clock with music controls (phone or PC), live system stats, today's tasks and a Pomodoro focus timer.
- 💻 **Connect your phone to your PC or laptop over Wi-Fi** — live CPU, RAM, GPU, disk and network monitoring, a process manager and smart alerts.
- 📂 **Share files between phone and PC** — browse your computer's drives from Android, preview images and text, save files to your phone, send files to your PC, sync the clipboard.
- 🛠️ **Remote control for developers** — run PowerShell/cmd commands, start and stop dev servers (`npm run dev`), read live logs, lock, sleep or shut down your PC.
- 🤖 **AI assistant (Google Gemini)** — plans your day, creates tasks and events by chat, explains PC problems, answers from your own notes.
- 🧠 **Second brain** — notes, voice memos with transcription, screenshots with text recognition, links, PDFs and code snippets — all searchable.
- ✅ **Productivity** — tasks with natural-language quick add, projects, schedule, work journal, focus timer and insights.
- 🔒 **Private** — local-first, works offline, no account, no cloud. Built with Flutter, open source.

<br/>

## Download

<table>
<tr>
<td width="50%" valign="top">

### 📱 Android app
**[⬇ Workstation-v1.0.0.apk](release/Workstation-v1.0.0.apk?raw=true)** &nbsp;<sub>23 MB</sub>

Open it on your phone and tap **Install**.


</td>
<td width="50%" valign="top">

### 💻 PC helper
**[⬇ PocketOps-Agent.zip](release/PocketOps-Agent.zip?raw=true)** &nbsp;<sub>13 KB · only for PC features</sub>

Unzip on your Windows PC — see **[Connect your PC](#connect-your-pc)**.


</td>
</tr>
</table>

<br/>

## 🚀 Get started in 3 steps

| | Step | How |
|:-:|---|---|
| **1** | **Install the app** | Open `Workstation-v1.0.0.apk` on your phone. If Android asks, allow *Install unknown apps* for your browser or Files app. |
| **2** | **Add your free AI key** *(optional)* | Get a key at **[aistudio.google.com/apikey](https://aistudio.google.com/apikey)** → paste it on the welcome screen or in **Settings → API key**. Everything except AI works without it. |
| **3** | **Connect your PC** *(optional)* | Follow the 4 steps below ⬇️ |

<br/>

## Connect your PC

The PC features (live CPU/RAM/GPU, processes, dev servers, terminal, files, music control) need a small helper running on your Windows PC. You only need the **`PocketOps-Agent`** folder — not the whole project.

<table>
<tr><td width="40"><h3>1</h3></td><td>

**Install Python 3** from **[python.org/downloads](https://www.python.org/downloads/)**.
While installing, tick ✅ **“Add Python to PATH”**.

</td></tr>
<tr><td><h3>2</h3></td><td>

**Get the PocketOps folder** — pick one:

- **Easiest:** download **[PocketOps-Agent.zip](release/PocketOps-Agent.zip?raw=true)** and unzip it anywhere (e.g. your Desktop).
- **From GitHub (just this folder):** open **[this link](https://download-directory.github.io/?url=https://github.com/Naveenp7/WorkStation/tree/main/desktop_agent)** — it downloads only the `desktop_agent` folder.
- **With Git:**
  ```bash
  git clone --depth 1 --filter=blob:none --sparse https://github.com/Naveenp7/WorkStation.git
  cd WorkStation
  git sparse-checkout set desktop_agent
  ```

</td></tr>
<tr><td><h3>3</h3></td><td>

**Double-click `start_agent.bat`.**
It installs what it needs the first time, then shows something like:

```
  PC name      : MY-PC
  Address      : 192.168.1.20:47800
  Pairing code : ABCD-1234
```
If Windows Firewall asks, click **Allow** for **Private networks**. Keep this window open.

</td></tr>
<tr><td><h3>4</h3></td><td>

**Pair your phone.** Phone and PC on the **same Wi-Fi** → open the app → **PC** tab → **Find my PC** → tap your PC → type the **pairing code** → **Connect**. Done ✅

</td></tr>
</table>

<table>
<tr><td width="40"><h3>5</h3></td><td>

**Make it automatic (recommended).** Double-click **`install_autostart.bat`** once.
From now on PocketOps starts **silently every time you sign in to Windows** — no window, nothing to click — and your phone reconnects by itself, even if your PC gets a new Wi-Fi address.
To undo it, run **`remove_autostart.bat`**.

</td></tr>
</table>

> ⚡ **Light on your PC** (measured): about **0.02% CPU and 33 MB RAM** while idle, **~0.1% CPU** while your phone shows the PC dashboard. It only works harder while you have the Processes screen open.

<br/>

## ✨ What you can do

<table>
<tr>
<td width="33%" align="center"><img src="docs/images/today.png" width="230"/><br/><b>Today</b><br/><sub>Your day at a glance, AI day plan, PC status and quick capture.</sub></td>
<td width="33%" align="center"><img src="docs/images/work.png" width="230"/><br/><b>Work</b><br/><sub>Tasks, projects, schedule, journal, ideas, focus timer and insights.</sub></td>
<td width="33%" align="center"><img src="docs/images/assistant.png" width="230"/><br/><b>Assistant</b><br/><sub>Chat that actually does things — adds tasks, checks your PC, searches your notes.</sub></td>
</tr>
<tr>
<td align="center"><img src="docs/images/pc.png" width="230"/><br/><b>PC</b><br/><sub>Live stats, processes, dev servers, terminal, files, clipboard and power.</sub></td>
<td align="center"><img src="docs/images/vault.png" width="230"/><br/><b>Vault</b><br/><sub>Notes, voice memos, photos, links, PDFs and code — summarized and searchable.</sub></td>
<td align="center"><br/><b>🎙️ Speak instead of typing</b><br/><sub>Every text box has a mic button. Tap it and talk.</sub><br/><br/><b>🔒 Private by design</b><br/><sub>Everything lives on your phone. No account, no cloud.</sub><br/><br/><b>🌙 Light & dark</b><br/><sub>Light by default. Switch in Settings → Appearance.</sub></td>
</tr>
</table>

### 🕰️ Standby mode

Tap the **alarm-clock icon** on the Today or PC screen. Your phone turns sideways into a desk clock that stays on — with music controls (phone or PC), PC stats, today's tasks, a focus timer and an analog clock. **Swipe left/right** to switch pages, tap the moon for night mode, tap ✕ to exit.

<br/>

## 🧭 How to use

<details open>
<summary><b>Add tasks the fast way</b></summary>

Type naturally in **Work → Add a task** (or tap the mic and say it):

| You type | You get |
|---|---|
| `Review PR tomorrow 10am high #backend` | Due tomorrow 10:00, high priority, tag *backend* |
| `Pay rent every month` | Repeating monthly task |
| `Standup notes every weekday 9:30` | Repeats Mon–Fri |
| `Deploy friday 3pm p1 @payments` | Urgent, Friday 15:00, in project *Payments* |

Swipe a task **right** to complete it, **left** to delete it.
</details>

<details>
<summary><b>Let AI help</b> (needs the free Gemini key)</summary>

- **Plan my day** — builds a time-blocked plan from your tasks and calendar.
- **Prioritize** — re-orders your tasks by urgency and impact.
- **From text** — paste meeting notes, get tasks.
- **Break down** — splits a big task into steps.
- **Assistant tab** — just ask: *“What did I finish this week?”*, *“Is my PC okay?”*, *“Add a meeting tomorrow 4pm”*.
- **Vault** — every save gets a title, summary and tags; voice memos are transcribed; *Ask your vault* answers from your own notes.
</details>

<details>
<summary><b>Use your PC from your phone</b></summary>

- **Files** — browse drives and folders, preview images and text files, save anything to your phone, or send a phone file to your PC.
- **Servers** — add `npm run dev` style commands once, then start/stop/restart and read live logs.
- **Terminal** — run PowerShell or cmd; save commands you use often.
- **Health check** — AI explains what's slowing your PC down.
- **Clipboard / Open / Power** — sync clipboard, open a link or app on the PC, lock, sleep or shut down.
</details>

<details>
<summary><b>Back up your data</b></summary>

**Settings → Save a backup** creates one `.zip` with everything (including files). Restore it on any phone with **Settings → Restore from backup**.
</details>

<br/>

## ❓ Help

| Problem | Fix |
|---|---|
| **“Can't reach your PC”** | Make sure PocketOps is running (`start_agent.bat`, or `install_autostart.bat` once) and both devices are on the **same Wi-Fi**. Allow Python in Windows Firewall (Private networks). |
| **Pairing code rejected** | Re-type the code shown in the agent window. Forgot it? Run `start_agent.bat --code`. Want a new one? `start_agent.bat --reset-token`. |
| **AI says the key is invalid** | Settings → API key → paste it again → **Test connection**. |
| **Reminders arrive late** | Settings → **On-time reminders** → allow. |
| **No song name in Standby** | The PC helper shows controls only until the optional `winsdk` package installs — `start_agent.bat` does it for you. |

> 🔐 **Security:** anyone with your pairing code on the same network can control your PC like you can from the app. Use it on your home or office Wi-Fi only and never share the code.

<br/>

<details>
<summary><b>👩‍💻 For developers — build it yourself</b></summary>

Requires Flutter 3.47+.

```bash
flutter pub get
flutter run                    # run on a connected phone
flutter build apk --release    # → build/app/outputs/flutter-apk/app-release.apk
```

Project layout: `lib/` (Flutter app), `desktop_agent/` (Python PC helper), `tool/` (icon and brand asset scripts), `release/` (ready-to-share APK + agent zip)

Build the small per-phone APK like the one in `release/`:

```bash
flutter build apk --release --split-per-abi   # use app-arm64-v8a-release.apk
```.

The app is local-first (SQLite on device). AI uses Google Gemini (`gemini-3.5-flash-lite`).
</details>

<div align="center">
<br/>
Made with ☕ by <b>Naveen</b>
<br/><br/>
<sub>Android standby mode · use your phone as a PC monitor · control your Windows PC or laptop from your phone · phone ↔ laptop file transfer over Wi-Fi · remote terminal & dev server manager · AI productivity app for developers · second brain notes app · Pomodoro focus timer · Flutter</sub>
</div>
