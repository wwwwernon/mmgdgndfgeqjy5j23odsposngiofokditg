@echo off
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "tools\configure_upload.ps1"
if errorlevel 1 (
  echo.
  echo Setup failed. Read the message above and run this file again.
  pause
  exit /b 1
)
pause
exit /b 0
