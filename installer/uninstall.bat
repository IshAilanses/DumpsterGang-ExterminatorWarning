@echo off
setlocal
cd /d "%~dp0"
title DGExterminatorWarning Uninstaller
echo ============================================
echo  DGExterminatorWarning - Uninstaller
echo ============================================
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1" %*
set RC=%ERRORLEVEL%
echo.
if %RC% NEQ 0 (echo [FAILED] exit code %RC%) else (echo [DONE])
echo.
pause
exit /b %RC%