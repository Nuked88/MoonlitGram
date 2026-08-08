@echo off
rem Double-click this. Everything happens in packaging\release-local.ps1.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0packaging\release-local.ps1"
echo.
pause
