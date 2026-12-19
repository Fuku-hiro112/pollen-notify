@echo off
rem pollen-notify: start the development PostgreSQL (Docker if available, otherwise the portable one)
rem Windows PowerShell 5.1 must not load PowerShell 7 modules (happens when started from pwsh)
set "PSModulePath="
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\db\db.ps1" start %*
exit /b %ERRORLEVEL%
