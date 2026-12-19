@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0nuget_fetch.ps1" %*
exit /b %ERRORLEVEL%
