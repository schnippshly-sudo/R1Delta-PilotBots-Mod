@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0Uninstall-PilotBotsCompat.ps1" %*
endlocal
