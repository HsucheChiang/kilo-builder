@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0_internal\kilo-cli.ps1" %*
exit /b %ERRORLEVEL%