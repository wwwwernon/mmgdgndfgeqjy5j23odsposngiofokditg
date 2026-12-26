@echo off
cd /d "%~dp0"
if not exist ".env" (
  echo First launch: configuring Roblox Open Cloud credentials.
  powershell -NoProfile -ExecutionPolicy Bypass -File "tools\configure_upload.ps1"
  if errorlevel 1 goto failed
)
py -3 -m pip install -r requirements.txt
if errorlevel 1 goto failed
py -3 tools\upload_assets.py --upload
if errorlevel 1 goto failed
echo.
echo Upload run finished. Check data\upload_state.json and moderationState values.
pause
exit /b 0
:failed
echo.
echo Upload failed. Read the error above; completed uploads are saved and will be skipped on rerun.
pause
exit /b 1
