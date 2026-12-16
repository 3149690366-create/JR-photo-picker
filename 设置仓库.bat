@echo off
setlocal
cd /d "%~dp0"
title JR挑片铺 - 设置仓库
set "PS=powershell"
where pwsh >nul 2>nul && set "PS=pwsh"
echo.
echo   把仓库地址粘到下面，只需做一次。
echo   GitHub ：https://github.com/用户名/仓库名.git
echo   AtomGit：https://atomgit.com/用户名/仓库名.git
echo.
set "URL="
set /p "URL=仓库地址："
if "%URL%"=="" (
  echo.
  echo 没输入地址，什么都没改。
  pause
  exit /b
)
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0publish.ps1" -SetRemote "%URL%"