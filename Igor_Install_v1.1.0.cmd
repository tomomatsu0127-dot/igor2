@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
where python.exe >nul 2>&1
if errorlevel 1 (
  py -3 "%~dp0Igor_Install_v1.1.0.py"
) else (
  python "%~dp0Igor_Install_v1.1.0.py"
)
echo.
pause

