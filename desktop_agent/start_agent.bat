@echo off
title PocketOps Desktop Agent
cd /d "%~dp0"
where python >nul 2>nul
if errorlevel 1 (
  echo Python 3 is not installed. Get it from https://www.python.org/downloads/
  pause
  exit /b 1
)
python -c "import psutil, PIL" 2>nul || (
  echo Installing required packages...
  python -m pip install --user -r requirements.txt
)
python -c "import winsdk" 2>nul || (
  echo Installing optional music info support...
  python -m pip install --user -r requirements-optional.txt >nul 2>nul
)
echo.
echo If Windows Firewall asks, allow access on PRIVATE networks.
echo.
python pocketops_agent.py %*
pause
