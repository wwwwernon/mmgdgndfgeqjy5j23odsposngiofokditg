@echo off
setlocal
cd /d "%~dp0"
where py >nul 2>nul
if %errorlevel%==0 (
  py -3 tools\sync_asset_registry.py --refresh
) else (
  python tools\sync_asset_registry.py --refresh
)
if errorlevel 1 (
  echo.
  echo Registry sync failed. See error above.
  pause
  exit /b 1
)

echo.
echo Building updated Roblox place from the approved asset registry...
where py >nul 2>nul
if %errorlevel%==0 (
  py -3 tools\build_place.py
) else (
  python tools\build_place.py
)
if errorlevel 1 (
  echo.
  echo Registry was synced, but place build failed. See error above.
  pause
  exit /b 1
)

echo.
echo DONE: registry, generation maps and VerticalFrontier.rbxlx are updated.
echo Review data\Asset_Integration_Report.md and data\Model_Usage_Map.csv.
echo Restart Rojo sync or open the rebuilt VerticalFrontier.rbxlx in Studio.
pause
endlocal
