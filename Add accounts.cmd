@echo off
title Add accounts
if not exist "%~dp0add-accounts.ps1" (echo Unpack the ZIP first: right-click it, Extract All, then start this from the new folder. & pause & exit /b 1)
powershell -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0add-accounts.ps1" -File "%~1"
pause
