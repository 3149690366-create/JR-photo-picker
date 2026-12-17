@echo off
setlocal
cd /d "%~dp0"
title JR挑片铺 - 发版（安装包）
set "PS=powershell"
where pwsh >nul 2>nul && set "PS=pwsh"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0release.ps1"