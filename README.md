# Workstation — Personal AI Workstation

A local-first Flutter app that combines three tools with one central AI assistant (Gemini `gemini-3.5-flash-lite`).

| Module | What it does |
|---|---|
| **Work** | Tasks (natural-language quick add, priorities, subtasks, recurrence, reminders), projects with AI context, schedule/time blocks, work journal with mood & energy, ideas board, Pomodoro focus timer, insights charts |
| **PocketOps** | Live CPU / RAM / GPU / disks / network / battery of your Windows PC, process list + kill, listening ports, managed dev servers (start/stop/restart/logs/health), PowerShell/cmd terminal with saved commands, power actions, clipboard sync, remote screenshot, alerts |
| **BrainVault** | Notes (markdown), voice memos, photos/screenshots, links, PDFs, files, code snippets, research. AI summarizes, tags, transcribes, reads images/PDFs; local search; "Ask your brain" Q&A with sources; weekly digest |
| **Assistant** | Chat that can act across all modules: create/complete tasks, schedule events, write journal, capture ideas, search/save BrainVault, check the PC, control dev servers, run commands (with your confirmation) |

Everything (tasks, notes, files, chats, settings) is stored only on the phone in SQLite + a private media folder. No account, no cloud backend. Everything except AI works offline. Backups are a single `.zip` you can save or share (Settings → Data).

## Run / build

```powershell
flutter pub get
flutter run            # on a connected Android phone
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

## Gemini

Get a key at https://aistudio.google.com/apikey and paste it in onboarding or **Settings → AI**. The key is kept in encrypted secure storage. The model id defaults to `gemini-3.5-flash-lite` (editable in Settings if Google renames it).

## PocketOps desktop agent

See [desktop_agent/README.md](desktop_agent/README.md). In short: install Python 3 on the PC, double-click `desktop_agent/start_agent.bat`, then in the app go to **Ops → Add desktop → Scan** and type the pairing code shown in the agent window.

## Quick-add syntax

`Fix login bug tomorrow 5pm p1 #auth @backend` → due tomorrow 17:00, urgent, tag `auth`, project starting with "backend".
Also understands: `today`, `tonight`, `mon…sun`, `next week`, `in 3 days`, `17:30`, `at 9`, `urgent/high/low`, `daily`, `weekdays`, `every monday`, `monthly`.
