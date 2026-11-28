<div align="center">

<img src="docs/images/logo.png" width="88" alt="Workstation logo" />

# Workstation

**Your tasks, your PC and everything you save — in one calm app.**
<br/>
Plan your day · Watch your Windows PC from your phone · Keep a searchable second brain · Ask an AI that can do it all

<br/>

<img src="docs/images/banner.png" alt="Workstation app screens" width="100%" />

</div>

<br/>

## ⬇️ Download

> ### 📱 Android app
> **Google Drive link:** &nbsp; `_______________________________________________`
>
> Download **`Workstation.apk`** and open it on your Android phone.

> ### 💻 PC helper (only needed for the PC features)
> **Google Drive link:** &nbsp; `_______________________________________________`
>
> Download **`PocketOps-Agent.zip`** on your Windows PC. It's a tiny folder (~20 KB).

<br/>

## 🚀 Get started in 3 steps

| | Step | How |
|:-:|---|---|
| **1** | **Install the app** | Open `Workstation.apk` on your phone. If Android asks, allow *Install unknown apps* for your browser or Files app. |
| **2** | **Add your free AI key** *(optional)* | Get a key at **[aistudio.google.com/apikey](https://aistudio.google.com/apikey)** → paste it on the welcome screen or in **Settings → API key**. Everything except AI works without it. |
| **3** | **Connect your PC** *(optional)* | Follow the 4 steps below ⬇️ |

<br/>

## 💻 Connect your PC

The PC features (live CPU/RAM/GPU, processes, dev servers, terminal, files, music control) need a small helper running on your Windows PC. You only need the **`PocketOps-Agent`** folder — not the whole project.

<table>
<tr><td width="40"><h3>1</h3></td><td>

**Install Python 3** from **[python.org/downloads](https://www.python.org/downloads/)**.
While installing, tick ✅ **“Add Python to PATH”**.

</td></tr>
<tr><td><h3>2</h3></td><td>

**Get the PocketOps folder** — pick one:

- **Easiest:** download `PocketOps-Agent.zip` from the Google Drive link above and unzip it anywhere (e.g. your Desktop).
- **From GitHub (just this folder):** paste the repo's `desktop_agent` folder URL into **[download-directory.github.io](https://download-directory.github.io/)** and it downloads only that folder.
- **With Git:**
  ```bash
  git clone --depth 1 --filter=blob:none --sparse <your-repo-url>
  cd <repo-folder>
  git sparse-checkout set desktop_agent
  ```

</td></tr>
<tr><td><h3>3</h3></td><td>

**Double-click `start_agent.bat`.**
It installs what it needs the first time, then shows something like:

```
  PC name      : MY-PC
  Address      : 192.168.1.20:47800
  Pairing code : 4QAW-FHF4
```
If Windows Firewall asks, click **Allow** for **Private networks**. Keep this window open.

</td></tr>
<tr><td><h3>4</h3></td><td>

**Pair your phone.** Phone and PC on the **same Wi-Fi** → open the app → **PC** tab → **Find my PC** → tap your PC → type the **pairing code** → **Connect**. Done ✅

</td></tr>
</table>

> 💡 Want it to start with Windows? Press `Win + R`, type `shell:startup`, and drop a shortcut to `start_agent.bat` in that folder.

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

Tap the **alarm-clock icon** on the Today or PC screen. Your phone turns sideways into a desk clock that stays on — with music controls (phone or PC), PC stats, today's tasks, a focus timer and an analog clock. **Swipe left/right** to switch pages, tap the moon for night mode.

<img src="docs/images/standby.png" width="49%"/> <img src="docs/images/standby_pc.png" width="49%"/>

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
| **“Can't reach your PC”** | Make sure `start_agent.bat` is still open and both devices are on the **same Wi-Fi**. Allow Python in Windows Firewall (Private networks). |
| **Pairing code rejected** | Re-type the code shown in the agent window. Lost it? Run `start_agent.bat --reset-token` for a new one. |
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

Project layout: `lib/` (Flutter app), `desktop_agent/` (Python PC helper), `tool/` (icon and brand asset scripts), `release/` (ready-to-share APK + agent zip).

The app is local-first (SQLite on device). AI uses Google Gemini (`gemini-3.5-flash-lite`).
</details>

<div align="center">
<br/>
Made with ☕ by <b>Naveen</b>
</div>
