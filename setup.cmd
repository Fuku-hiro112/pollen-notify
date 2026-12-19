@echo off
rem pollen-notify: prepare this PC (no admin rights needed). See docs/guides/2026-12-19_*.html
rem Windows PowerShell 5.1 must not load PowerShell 7 modules (happens when started from pwsh)
set "PSModulePath="
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\setup\setup.ps1" %*
set RC=%ERRORLEVEL%
echo.
pause
exit /b %RC%
