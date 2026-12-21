@echo off
REM Fallback launcher for machines where Windows Script Host (run.vbs) is
REM disabled by policy. Prefer run.cmd / the Start Menu shortcut; this path
REM may flash a console briefly. -ExecutionPolicy Bypass keeps a locked-down
REM policy from blocking the app for this process only.
start "" pwsh -WindowStyle Hidden -STA -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\Slop.ps1"
