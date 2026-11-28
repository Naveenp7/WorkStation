@echo off
setlocal EnableDelayedExpansion
title PocketOps - Stop starting with Windows

for /f %%a in ('echo prompt $E ^| cmd') do set "ESC=%%a"
set "G=%ESC%[92m"
set "Y=%ESC%[93m"
set "C=%ESC%[96m"
set "B=%ESC%[1m"
set "D=%ESC%[90m"
set "N=%ESC%[0m"

if not defined POCKETOPS_HOME set "POCKETOPS_HOME=%APPDATA%\PocketOps"
if not defined POCKETOPS_STARTUP set "POCKETOPS_STARTUP=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup"
set "LNK=%POCKETOPS_STARTUP%\PocketOps Agent.lnk"

cls
echo.
echo  %B%%C%=====================================================%N%
echo  %B%   PocketOps  -  Stop starting with Windows%N%
echo  %B%%C%=====================================================%N%
echo.

<nul set /p "=%N%  [1/3] Removing from Windows startup ... "
if exist "%LNK%" (
  del "%LNK%"
  echo %G%removed%N%
) else (
  echo %D%was not set up%N%
)

<nul set /p "=%N%  [2/3] Removing background launcher .... "
if exist "%POCKETOPS_HOME%\start_hidden.vbs" (
  del "%POCKETOPS_HOME%\start_hidden.vbs"
  echo %G%removed%N%
) else (
  echo %D%nothing to remove%N%
)

<nul set /p "=%N%  [3/3] Stopping the background helper .. "
for /f %%n in ('powershell -NoProfile -Command "$p = Get-CimInstance Win32_Process -Filter \"Name like 'python%%'\" | Where-Object { $_.CommandLine -like '*pocketops_agent.py*' }; $p | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }; @($p).Count"') do set "STOPPED=%%n"
if "!STOPPED!"=="0" (
  echo %D%was not running%N%
) else (
  echo %G%stopped%N%
)

echo.
echo  %B%%G%Done.%N% PocketOps will no longer start with Windows.
echo  %D%Your pairing code and settings are kept - run install_autostart.bat%N%
echo  %D%again any time to turn it back on.%N%
echo.
pause
