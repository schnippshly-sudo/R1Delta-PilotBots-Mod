@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0Install-PilotBotsCompat.ps1" %*
endlocal
