param(
  [string]$Message = '',
  [switch]$SkipBuild,
  [switch]$NoPush,
  [string]$SetRemote = ''
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot

function Find-Node {
  $cmd = Get-Command node -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  $fixed = @(
    (Join-Path $env:ProgramFiles 'nodejs\node.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'nodejs\node.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\nodejs\node.exe')
  )
  foreach ($p in $fixed) { if ($p -and (Test-Path -LiteralPath $p)) { return $p } }
  $base = Join-Path $env:LOCALAPPDATA 'Doubao\User Data\sandbox_runtime\bases'
  if (Test-Path -LiteralPath $base) {
    $hit = Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue |
      ForEach-Object { Join-Path $_.FullName 'node\node.exe' } |
      Where-Object { Test-Path -LiteralPath $_ } |
      Select-Object -First 1
    if ($hit) { return $hit }
  }
  return $null
}

function Find-Git {
  $cmd = Get-Command git -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }

  # GitHub Desktop 自带的 git，带着凭证管理器，推送不需要令牌
  $ghd = Join-Path $env:LOCALAPPDATA 'GitHubDesktop'
  if (Test-Path -LiteralPath $ghd) {
    $hit = Get-ChildItem -LiteralPath $ghd -Directory -Filter 'app-*' -ErrorAction SilentlyContinue |
      Sort-Object Name -Descending |
      ForEach-Object { Join-Path $_.FullName 'resources\app\git\cmd\git.exe' } |
      Where-Object { Test-Path -LiteralPath $_ } |
      Select-Object -First 1
    if ($hit) { return $hit }
  }

  $fixed = @(
    (Join-Path $env:LOCALAPPDATA 'JR挑片铺\tools\mingit\cmd\git.exe'),
    (Join-Path $env:ProgramFiles 'Git\cmd\git.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Git\cmd\git.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\Git\cmd\git.exe')
  )
  foreach ($p in $fixed) { if ($p -and (Test-Path -LiteralPath $p)) { return $p } }
  return $null
}

$git = Find-Git
if (-not $git) {
  Write-Host ''
  Write-Host '  没有找到 Git，无法发布。' -ForegroundColor Red
  Write-Host '  装一个：https://git-scm.com/download/win  装完重开这个窗口。' -ForegroundColor Yellow
  Write-Host ''
  Read-Host '按回车退出'
  exit 1
}

# ---------- 0. 只设置远端 ----------
if (-not [string]::IsNullOrWhiteSpace($SetRemote)) {
  $url = $SetRemote.Trim()
  if ($url -notmatch '^(https?://|git@)') {
    Write-Host ''
    Write-Host '  仓库地址格式不对，应该以 https:// 或 git@ 开头。' -ForegroundColor Red
    Write-Host "  收到的是：$url" -ForegroundColor DarkGray
    Write-Host ''
    Read-Host '按回车退出'
    exit 1
  }
  Push-Location $here
  try {
    & $git rev-parse --git-dir *> $null
    if ($LASTEXITCODE -ne 0) { & $git init -b main | Out-Null }
    $existing = (& $git remote get-url origin 2>$null)
    if ([string]::IsNullOrWhiteSpace($existing)) {
      & $git remote add origin $url
    } else {
      & $git remote set-url origin $url
    }
    Write-Host ''
    Write-Host "  已连接远端：$url" -ForegroundColor Green
    Write-Host '  以后改完代码，双击「发布.bat」就会自动构建 + 提交 + 推送。' -ForegroundColor DarkGray
    Write-Host ''
  } finally { Pop-Location }
  Read-Host '按回车退出'
  exit 0
}

# ---------- 1. 构建 ----------
$release = ''
if (-not $SkipBuild) {
  Write-Host ''
  Write-Host '  [1/3] 从 sorter.py 重新生成网页版 ...' -ForegroundColor Cyan
  $node = Find-Node
  if (-not $node) {
    Write-Host '        没有 Node.js，跳过生成，用现有 dist 发布。' -ForegroundColor Yellow
  } else {
    Push-Location $here
    try {
      $out = & $node (Join-Path $here 'build.mjs') 2>&1
      $code = $LASTEXITCODE
    } finally { Pop-Location }
    if ($code -ne 0) {
      Write-Host ''
      Write-Host '        生成失败，什么都没提交。' -ForegroundColor Red
      $out | ForEach-Object { Write-Host "        $_" -ForegroundColor DarkYellow }
      Write-Host ''
      Write-Host '        多半是 sorter.py 的界面代码改了，build.mjs 的替换规则没跟上。' -ForegroundColor DarkGray
      Read-Host '按回车退出'
      exit 1
    }
    $out | ForEach-Object { Write-Host "        $_" -ForegroundColor DarkGray }
    $line = $out | Where-Object { $_ -match 'PWA · ([0-9a-f]{8,})' } | Select-Object -Last 1
    if ($line -and $line -match 'PWA · ([0-9a-f]+)') { $release = $Matches[1] }
  }
}

# ---------- 2. 提交 ----------
Write-Host ''
Write-Host '  [2/3] 提交改动 ...' -ForegroundColor Cyan

Push-Location $here
try {
  & $git rev-parse --git-dir *> $null
  if ($LASTEXITCODE -ne 0) {
    & $git init -b main | Out-Null
    Write-Host '        已初始化本地仓库（main 分支）' -ForegroundColor DarkGray
  }

  $name = (& $git config user.name) 2>$null
  $mail = (& $git config user.email) 2>$null
  if ([string]::IsNullOrWhiteSpace($name)) {
    & $git config user.name 'JR挑片铺' | Out-Null
    Write-Host '        提交身份缺失，已按仓库设置 user.name=JR挑片铺' -ForegroundColor DarkGray
  }
  if ([string]::IsNullOrWhiteSpace($mail)) {
    & $git config user.email 'jr@local' | Out-Null
    Write-Host '        提交身份缺失，已按仓库设置 user.email=jr@local' -ForegroundColor DarkGray
  }

  & $git add -A
  & $git diff --cached --quiet
  $dirty = ($LASTEXITCODE -ne 0)

  if (-not $dirty) {
    Write-Host '        没有变化，跳过提交。' -ForegroundColor DarkGray
  } else {
    if ([string]::IsNullOrWhiteSpace($Message)) {
      $stamp = Get-Date -Format 'MM-dd HH:mm'
      $Message = if ($release) { "同步 $release · $stamp" } else { "同步 $stamp" }
    }
    & $git commit -m $Message | Out-Null
    Write-Host "        已提交：$Message" -ForegroundColor Green
  }

  $head = (& $git rev-parse --short HEAD) 2>$null
  if ($head) { Write-Host "        当前提交：$head" -ForegroundColor DarkGray }

  # ---------- 3. 推送 ----------
  Write-Host ''
  Write-Host '  [3/3] 推送到远端 ...' -ForegroundColor Cyan

  $remote = (& $git remote get-url origin 2>$null)
  if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($remote)) {
    Write-Host '        还没连远端仓库。' -ForegroundColor Yellow
    Write-Host ''
    Write-Host '        双击同目录下的「设置仓库.bat」，把仓库地址粘进去，只需做一次。' -ForegroundColor White
    Write-Host '        GitHub： https://github.com/<用户名>/<仓库名>.git' -ForegroundColor DarkGray
    Write-Host '        AtomGit：https://atomgit.com/<用户名>/<仓库名>.git' -ForegroundColor DarkGray
    Write-Host ''
    Write-Host '        设好之后再双击「发布.bat」就会自动推送。' -ForegroundColor DarkGray
    Write-Host ''
    Read-Host '按回车退出'
    exit 0
  }

  Write-Host "        远端：$remote" -ForegroundColor DarkGray

  if ($NoPush) {
    Write-Host '        按要求只提交不推送。' -ForegroundColor Yellow
  } else {
    & $git push -u origin HEAD 2>&1 | ForEach-Object { Write-Host "        $_" -ForegroundColor DarkGray }
    if ($LASTEXITCODE -ne 0) {
      Write-Host ''
      Write-Host '        推送失败。常见原因：' -ForegroundColor Red
      Write-Host '        - 没登录：AtomGit 用「用户名 + 私人令牌」当密码，不是登录密码' -ForegroundColor DarkGray
      Write-Host '        - 网络不通：确认能打开 atomgit.com' -ForegroundColor DarkGray
      Write-Host '        - 远端已有内容：先 git pull --rebase origin main' -ForegroundColor DarkGray
      Write-Host ''
      Read-Host '按回车退出'
      exit 1
    }
    Write-Host '        已推送。' -ForegroundColor Green

    # Gitee 镜像（国内下载与备份）：配了 gitee 远端就一起推，失败不影响 GitHub
    $giteeUrl = (& $git remote get-url gitee 2>$null)
    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($giteeUrl)) {
      $shown = ($giteeUrl -replace '//[^@]*@', '//***@')
      Write-Host "        Gitee 镜像：$shown" -ForegroundColor DarkGray
      & $git push gitee HEAD:main 2>&1 | ForEach-Object { Write-Host "        $_" -ForegroundColor DarkGray }
      if ($LASTEXITCODE -eq 0) {
        Write-Host '        已同步到 Gitee 镜像。' -ForegroundColor Green
      } else {
        Write-Host '        Gitee 镜像推送失败（不影响 GitHub 那份），稍后手动 git push gitee main。' -ForegroundColor Yellow
      }
    }

    if ($remote -match 'github\.com[:/]+([^/]+)/([^/\.]+)') {
      Write-Host ''
      Write-Host "        Pages 地址（仓库设为公开并开启 Pages 后生效）：https://$($Matches[1]).github.io/$($Matches[2])/" -ForegroundColor Cyan
    } elseif ($remote -match 'atomgit\.com[:/]+([^/]+)/([^/\.]+)') {
      Write-Host ''
      Write-Host "        Pages 地址（开启 Pages 后生效）：https://$($Matches[1]).atomgit.net/$($Matches[2])/" -ForegroundColor Cyan
    }
  }
} finally {
  Pop-Location
}

Write-Host ''
Write-Host '  完成。' -ForegroundColor Green
Write-Host ''
Read-Host '按回车退出'
