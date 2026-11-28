@echo off
title PocketOps - start automatically with Windows
cd /d "%~dp0"

where python >nul 2>nul
if errorlevel 1 (
  echo Python 3 is not installed. Get it from https://www.python.org/downloads/
  echo Tick "Add Python to PATH" while installing, then run this file again.
  pause
  exit /b 1
)

python -c "import psutil, PIL" 2>nul || (
  echo Installing required packages...
  python -m pip install --user -r requirements.txt
)
python -c "import winsdk" 2>nul || python -m pip install --user -r requirements-optional.txt >nul 2>nul

for /f "delims=" %%P in ('where python') do (
  set "PY=%%P"
  goto :found
)
:found

set "DIR=%APPDATA%\PocketOps"
if not exist "%DIR%" mkdir "%DIR%"
set "VBS=%DIR%\start_hidden.vbs"
> "%VBS%" echo Set sh = CreateObject("WScript.Shell")
>>"%VBS%" echo sh.Run """%PY%"" ""%~dp0pocketops_agent.py"" --background", 0, False

set "LNK=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\PocketOps Agent.lnk"
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$s = (New-Object -ComObject WScript.Shell).CreateShortcut($env:LNK); $s.TargetPath = 'wscript.exe'; $s.Arguments = '\"' + $env:VBS + '\"'; $s.WorkingDirectory = '%~dp0'; $s.Description = 'PocketOps agent for the Workstation app'; $s.Save()"

rem start it right now too (does nothing if it is already running)
start "" wscript.exe "%VBS%"

echo.
echo  ======================================================
echo   Done! PocketOps now starts silently every time you
echo   sign in to Windows - no window, nothing to click.
echo  ======================================================
echo.
python pocketops_agent.py --code
echo.
echo  Pair once from the app (PC tab, Find my PC). After that
echo  your phone reconnects by itself whenever the PC is on.
echo.
echo  If Windows Firewall asks, allow it on Private networks.
echo  To turn this off later, run remove_autostart.bat
echo.
pause
