@echo off
setlocal
cd /d "%~dp0"
if not exist Release-Windows\SummitRivals.exe (
  call Build-Windows.bat
  if errorlevel 1 (pause & exit /b 1)
)
if not "%~1"=="" (
  Release-Windows\SummitRivals.exe %* > race-log.txt 2>&1
  if errorlevel 1 (type race-log.txt & pause)
  exit /b
)
powershell.exe -NoLogo -NoProfile -File "%~dp0Garage.ps1"
if errorlevel 1 pause
