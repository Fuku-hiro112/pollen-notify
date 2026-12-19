@echo off
rem pollen-notify: stop the development PostgreSQL (data is kept)
rem Windows PowerShell 5.1 must not load PowerShell 7 modules (happens when started from pwsh)
set "PSModulePath="
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\db\db.ps1" stop %*
exit /b %ERRORLEVEL%
