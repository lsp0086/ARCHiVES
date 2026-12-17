@echo off
rem Enregistre les associations et le menu contextuel d'ARCHiVES (HKEY_CURRENT_USER).
rem   register_associations.cmd              -> install
rem   register_associations.cmd -Uninstall   -> retrait
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0register_associations.ps1" %*
if errorlevel 1 (
  echo.
  echo Echec. Verifier que ARCHiVES.exe est compile ^(flutter build windows^)
  echo ou passer son chemin : powershell -File register_associations.ps1 -Exe "C:\chemin\ARCHiVES.exe"
)
pause
