@echo off
setlocal EnableDelayedExpansion
title PocketOps Desktop Agent
cd /d "%~dp0"

for /f %%a in ('echo prompt $E ^| cmd') do set "ESC=%%a"
set "G=%ESC%[92m"
set "Y=%ESC%[93m"
set "R=%ESC%[91m"
set "C=%ESC%[96m"
set "B=%ESC%[1m"
set "D=%ESC%[90m"
set "N=%ESC%[0m"

cls
echo.
echo  %B%%C%=====================================================%N%
echo  %B%   PocketOps  -  PC helper for the Workstation app%N%
echo  %B%%C%=====================================================%N%
echo.

<nul set /p "=%N%  [1/3] Checking Python ................ "
where python >nul 2>nul
if errorlevel 1 goto :no_python
for /f "tokens=2" %%V in ('python --version 2^>^&1') do set "PYV=%%V"
echo %G%OK%N% %D%(Python !PYV!)%N%

<nul set /p "=%N%  [2/3] Checking required packages ..... "
python -c "import psutil, PIL" 2>nul
if not errorlevel 1 (
  echo %G%OK%N%
  goto :step3
)
echo %Y%installing%N%
echo  %D%        First run: downloading psutil and pillow, please wait...%N%
python -m pip install --user --disable-pip-version-check --no-warn-script-location -r requirements.txt
python -c "import psutil, PIL" 2>nul
if errorlevel 1 goto :pip_failed
echo  %G%        Packages installed OK%N%

:step3
<nul set /p "=%N%  [3/3] Music info support (optional) .. "
python -c "import winsdk" 2>nul
if not errorlevel 1 (
  echo %G%OK%N%
  goto :run
)
<nul set /p "=%Y%installing... %N%"
python -m pip install --user --quiet --disable-pip-version-check --no-warn-script-location -r requirements-optional.txt >nul 2>nul
python -c "import winsdk" 2>nul
if errorlevel 1 (
  echo %Y%skipped%N% %D%- music controls still work%N%
) else (
  echo %G%OK%N%
)

:run
echo.
echo  %G%Starting PocketOps...%N%  %D%If Windows Firewall asks, allow it on Private networks.%N%
echo.
python pocketops_agent.py %*
echo.
echo  %D%PocketOps has stopped.%N%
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
