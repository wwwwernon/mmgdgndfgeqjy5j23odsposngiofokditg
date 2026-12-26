@echo off
cd /d "%~dp0"
py -3 -m pip install -r requirements.txt
if errorlevel 1 goto failed
py -3 tools\upload_assets.py
if errorlevel 1 goto failed
pause
exit /b 0
:failed
echo.
echo Scan failed. Make sure Python 3 is installed and the asset folders contain PNG/GLB files.
pause
exit /b 1
