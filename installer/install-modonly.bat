@echo off
setlocal
cd /d "%~dp0"
title DGExterminatorWarning Installer
echo ============================================
echo  DGExterminatorWarning - Installer (mod only)
echo ============================================
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-modonly.ps1" %*
set RC=%ERRORLEVEL%
echo.
if %RC% NEQ 0 (echo [FAILED] exit code %RC%) else (echo [DONE])
echo.
pause
exit /b %RC%