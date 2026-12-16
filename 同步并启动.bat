@echo off
setlocal
cd /d "%~dp0"
title JR挑片铺 - 同步并启动
set "PS=powershell"
where pwsh >nul 2>nul && set "PS=pwsh"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0serve.ps1" -Build
echo.
echo 已停止。按任意键关闭窗口。
pause >nul