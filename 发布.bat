@echo off
setlocal
cd /d "%~dp0"
title JRÌôÆ¬ÆÌ - ·¢²¼
set "PS=powershell"
where pwsh >nul 2>nul && set "PS=pwsh"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0publish.ps1"