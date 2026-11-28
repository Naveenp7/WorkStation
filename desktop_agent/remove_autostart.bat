@echo off
title PocketOps - stop starting with Windows
set "LNK=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\PocketOps Agent.lnk"
if exist "%LNK%" del "%LNK%"
if exist "%APPDATA%\PocketOps\start_hidden.vbs" del "%APPDATA%\PocketOps\start_hidden.vbs"
powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name like 'python%%'\" | Where-Object { $_.CommandLine -like '*pocketops_agent.py*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }"
echo.
echo  PocketOps will no longer start with Windows, and the
echo  background copy has been stopped.
echo  (Your pairing code and settings are kept.)
echo.
pause
