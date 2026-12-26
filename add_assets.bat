@echo off
setlocal
cd /d "%~dp0"
if not exist ".env" (
  echo First launch: configuring Roblox Open Cloud credentials.
  powershell -NoProfile -ExecutionPolicy Bypass -File "tools\configure_upload.ps1"
  if errorlevel 1 goto failed
)
where py >nul 2>nul
if %errorlevel%==0 (
  py -3 -m pip install -r requirements.txt
  if errorlevel 1 goto failed
  py -3 tools\add_assets.py
) else (
  python -m pip install -r requirements.txt
  if errorlevel 1 goto failed
  python tools\add_assets.py
)
if errorlevel 1 goto failed
echo.
echo DONE: new asset IDs merged into the existing registry.
echo Review data\Added_Assets.txt for the names and IDs added in this run.
pause
exit /b 0
:failed
echo.
echo Asset addition failed. Read the error above; completed uploads are saved and will be reused on retry.
pause
exit /b 1
