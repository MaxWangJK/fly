@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0upgrade_chrome_components.ps1" -Action Upgrade -BundleDirectory "%~dp0"
pause
