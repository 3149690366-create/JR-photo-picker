@echo off
setlocal
cd /d "%~dp0"
title JR挑片铺 - 本机网页版
set "PS=powershell"
where pwsh >nul 2>nul && set "PS=pwsh"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0serve.ps1"
echo.
echo 服务已停止。按任意键关闭窗口。
pause >nul