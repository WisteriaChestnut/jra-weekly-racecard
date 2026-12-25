@echo off
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -WindowStyle Hidden -File "%~dp0JRA.ps1"
if errorlevel 1 pause
