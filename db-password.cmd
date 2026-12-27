@echo off
rem pollen-notify: change the development database password to a new random one (database and .env)
rem Windows PowerShell 5.1 must not load PowerShell 7 modules (happens when started from pwsh)
set "PSModulePath="
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\db\password.ps1"
set "RC=%ERRORLEVEL%"
pause
exit /b %RC%
