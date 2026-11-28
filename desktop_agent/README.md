# PocketOps — PC helper for Workstation

This small folder lets the **Workstation** phone app see and control your Windows PC over your home Wi-Fi.

## Setup (2 minutes)

1. Install **Python 3** from [python.org/downloads](https://www.python.org/downloads/) — tick **“Add Python to PATH”**.
2. Double-click **`start_agent.bat`**.
3. If Windows Firewall asks, click **Allow** for **Private networks**.
4. In the app: **PC → Find my PC** → tap your PC → type the **pairing code** shown in the window.

**Start automatically with Windows (recommended):** double-click **`install_autostart.bat`** once. PocketOps then runs silently in the background every time you sign in — your phone reconnects on its own, even if the PC's Wi-Fi address changes. Undo with **`remove_autostart.bat`**.

**Resource use (measured):** ~0.02% CPU and ~33 MB RAM while idle; ~0.1% CPU while the phone shows the dashboard.

## Good to know

| | |
|---|---|
| Show address + pairing code | `start_agent.bat --code` |
| New pairing code | `start_agent.bat --reset-token` |
| Background log | `%APPDATA%\PocketOps\agent.log` |
| Different name or port | `start_agent.bat --name "Work PC" --port 47800` |
| Settings file | `%APPDATA%\PocketOps\config.json` |
| Ports used | TCP `47800` (app), UDP `47801` (“Find my PC”) |
| Song names in Standby | installed automatically (`winsdk`), optional |

🔐 Anyone with your pairing code on your network can control this PC. Use trusted Wi-Fi only and never forward these ports to the internet.
