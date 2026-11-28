@echo off
setlocal EnableDelayedExpansion
title PocketOps - Start automatically with Windows
cd /d "%~dp0"
set "POCKETOPS_DIR=%~dp0"

rem ---- colours (Windows 10+) ----
for /f %%a in ('echo prompt $E ^| cmd') do set "ESC=%%a"
set "G=%ESC%[92m"
set "Y=%ESC%[93m"
set "R=%ESC%[91m"
set "C=%ESC%[96m"
set "B=%ESC%[1m"
set "D=%ESC%[90m"
set "N=%ESC%[0m"

rem ---- locations (can be overridden for testing) ----
if not defined POCKETOPS_HOME set "POCKETOPS_HOME=%APPDATA%\PocketOps"
if not defined POCKETOPS_STARTUP set "POCKETOPS_STARTUP=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup"
if not defined POCKETOPS_PORT set "POCKETOPS_PORT=47800"
set "VBS=%POCKETOPS_HOME%\start_hidden.vbs"
set "LNK=%POCKETOPS_STARTUP%\PocketOps Agent.lnk"

cls
echo.
echo  %B%%C%=====================================================%N%
echo  %B%   PocketOps  -  Start automatically with Windows%N%
echo  %B%%C%=====================================================%N%
echo  %D%  Setting up the PC helper for the Workstation app.%N%
echo  %D%  The first time can take about a minute - please wait.%N%
echo.

rem ---- 1. Python ----
<nul set /p "=%N%  [1/5] Checking Python ................ "
where python >nul 2>nul
if errorlevel 1 goto :no_python
for /f "delims=" %%P in ('where python') do (
  set "PY=%%P"
  goto :pyfound
)
:pyfound
for /f "tokens=2" %%V in ('python --version 2^>^&1') do set "PYV=%%V"
echo %G%OK%N% %D%(Python !PYV!)%N%

rem ---- 2. required packages ----
<nul set /p "=%N%  [2/5] Checking required packages ..... "
python -c "import psutil, PIL" 2>nul
if not errorlevel 1 (
  echo %G%OK%N%
  goto :step3
)
echo %Y%installing%N%
echo  %D%        Downloading psutil and pillow, please wait...%N%
python -m pip install --user --disable-pip-version-check --no-warn-script-location -r requirements.txt
python -c "import psutil, PIL" 2>nul
if errorlevel 1 goto :pip_failed
echo  %G%        Packages installed OK%N%

:step3
rem ---- 3. optional music info ----
<nul set /p "=%N%  [3/5] Music info support (optional) .. "
python -c "import winsdk" 2>nul
if not errorlevel 1 (
  echo %G%OK%N%
  goto :step4
)
<nul set /p "=%Y%installing... %N%"
python -m pip install --user --quiet --disable-pip-version-check --no-warn-script-location -r requirements-optional.txt >nul 2>nul
python -c "import winsdk" 2>nul
if errorlevel 1 (
  echo %Y%skipped%N% %D%- music controls still work%N%
) else (
  echo %G%OK%N%
)

:step4
rem ---- 4. hidden launcher ----
<nul set /p "=%N%  [4/5] Creating background launcher ... "
if not exist "%POCKETOPS_HOME%" mkdir "%POCKETOPS_HOME%"
> "%VBS%" echo Set sh = CreateObject("WScript.Shell")
>>"%VBS%" echo sh.Run """%PY%"" ""%~dp0pocketops_agent.py"" --background", 0, False
if not exist "%VBS%" goto :failed
echo %G%OK%N%

rem ---- 5. startup shortcut ----
<nul set /p "=%N%  [5/5] Adding to Windows startup ....... "
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s = (New-Object -ComObject WScript.Shell).CreateShortcut($env:LNK); $s.TargetPath = 'wscript.exe'; $s.Arguments = '\"' + $env:VBS + '\"'; $s.WorkingDirectory = $env:POCKETOPS_DIR; $s.Description = 'PocketOps agent for the Workstation app'; $s.Save()" >nul 2>nul
if not exist "%LNK%" goto :failed
echo %G%OK%N%

rem ---- start it now and wait until it answers ----
echo.
call :port_open
if "!OPEN!"=="1" (
  echo  %G%PocketOps is already running in the background.%N%
  goto :summary
)
<nul set /p "=%N%  Starting PocketOps in the background "
start "" wscript.exe "%VBS%"
set /a tries=0
:wait
<nul set /p "=."
ping -n 2 127.0.0.1 >nul
call :port_open
if "!OPEN!"=="1" goto :started
set /a tries+=1
if !tries! lss 25 goto :wait
echo  %Y%still starting%N%
echo  %D%  If the app can't find it in a minute, check %POCKETOPS_HOME%\agent.log%N%
goto :summary
:started
echo  %G%running!%N%

:summary
echo.
echo  %B%%G%=====================================================%N%
echo  %B%%G%   All done - PocketOps now starts with Windows.%N%
echo  %B%%G%=====================================================%N%
echo   It runs quietly in the background every time you sign
echo   in - no window, nothing to click.
echo.
python pocketops_agent.py --code
echo.
echo  %B%Next:%N% in the app open %B%PC%N% ^> %B%Find my PC%N% and type the pairing code.
echo  You only pair once - your phone reconnects by itself.
echo.
echo  %D%If Windows Firewall asks, allow it on Private networks.%N%
echo  %D%To turn this off later, run remove_autostart.bat%N%
echo.
pause
exit /b 0

:no_python
echo %R%NOT FOUND%N%
echo.
echo  %Y%Python 3 is needed. Get it from https://www.python.org/downloads/%N%
echo  %Y%Tick "Add Python to PATH" while installing, then run this file again.%N%
echo.
pause
exit /b 1

:pip_failed
echo  %R%        Could not install the packages. Check your internet and try again.%N%
echo.
pause
exit /b 1

:failed
echo %R%FAILED%N%
echo.
echo  %Y%Something went wrong. Try right-clicking this file and choosing%N%
echo  %Y%"Run as administrator", or ask for help with the message above.%N%
echo.
pause
exit /b 1

:port_open
set "OPEN=0"
python -c "import socket,sys;s=socket.socket();s.settimeout(0.5);sys.exit(0 if s.connect_ex(('127.0.0.1',int('%POCKETOPS_PORT%')))==0 else 1)" 2>nul
if not errorlevel 1 set "OPEN=1"
exit /b 0
