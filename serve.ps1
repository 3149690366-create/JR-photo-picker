param(
  [int]$Port = 8790,
  [switch]$NoBrowser,
  [switch]$Build
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$root = Join-Path $here 'dist'

function Find-Node {
  $cmd = Get-Command node -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }

  $fixed = @(
    (Join-Path $env:ProgramFiles 'nodejs\node.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'nodejs\node.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\nodejs\node.exe'),
    (Join-Path $env:APPDATA 'npm\node.exe')
  )
  foreach ($p in $fixed) {
    if ($p -and (Test-Path -LiteralPath $p)) { return $p }
  }

  $bases = @(
    (Join-Path $env:LOCALAPPDATA 'Doubao\User Data\sandbox_runtime\bases'),
    (Join-Path $env:LOCALAPPDATA 'Programs')
  )
  foreach ($base in $bases) {
    if (-not (Test-Path -LiteralPath $base)) { continue }
    $hit = Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue |
      ForEach-Object { Join-Path $_.FullName 'node\node.exe' } |
      Where-Object { Test-Path -LiteralPath $_ } |
      Select-Object -First 1
    if ($hit) { return $hit }
  }
  return $null
}

if ($Build) {
  Write-Host ''
  Write-Host '  [1/2] 从 sorter.py 重新生成网页版 ...' -ForegroundColor Cyan
  $buildScript = Join-Path $here 'build.mjs'
  if (-not (Test-Path -LiteralPath $buildScript)) {
    Write-Host '        找不到 build.mjs，跳过生成，直接用现有 dist。' -ForegroundColor Yellow
  } else {
    $node = Find-Node
    if (-not $node) {
      Write-Host '        没有 Node.js，跳过生成，直接用现有 dist。' -ForegroundColor Yellow
      Write-Host '        要自动同步请装 LTS 版：https://nodejs.org/zh-cn/download' -ForegroundColor DarkGray
    } else {
      Push-Location $here
      try {
        $out = & $node $buildScript 2>&1
        $code = $LASTEXITCODE
      } finally {
        Pop-Location
      }
      if ($code -ne 0) {
        Write-Host ''
        Write-Host '        生成失败，网页版保持上一版没动。' -ForegroundColor Red
        $out | ForEach-Object { Write-Host "        $_" -ForegroundColor DarkYellow }
        Write-Host ''
        Write-Host '        多半是 sorter.py 里的界面代码改了，和 build.mjs 的替换规则对不上。' -ForegroundColor DarkGray
        Write-Host '        上面那条消息会写出是哪一段对不上。' -ForegroundColor DarkGray
        Write-Host ''
        Read-Host '按回车退出'
        exit 1
      }
      $out | ForEach-Object { Write-Host "        $_" -ForegroundColor DarkGray }
      Write-Host '        已同步。' -ForegroundColor Green
    }
  }
}

if (-not (Test-Path -LiteralPath $root)) {
  Write-Host "找不到 dist 目录：$root" -ForegroundColor Red
  Write-Host '先跑一次「同步并启动.bat」生成网页版。' -ForegroundColor Yellow
  Read-Host '按回车退出'
  exit 1
}
$rootFull = (Resolve-Path -LiteralPath $root).ProviderPath.TrimEnd('\') + '\'

$mime = @{
  '.html'        = 'text/html; charset=utf-8'
  '.js'          = 'text/javascript; charset=utf-8'
  '.mjs'         = 'text/javascript; charset=utf-8'
  '.css'         = 'text/css; charset=utf-8'
  '.json'        = 'application/json; charset=utf-8'
  '.webmanifest' = 'application/manifest+json; charset=utf-8'
  '.png'         = 'image/png'
  '.jpg'         = 'image/jpeg'
  '.jpeg'        = 'image/jpeg'
  '.webp'        = 'image/webp'
  '.svg'         = 'image/svg+xml'
  '.ico'         = 'image/x-icon'
  '.txt'         = 'text/plain; charset=utf-8'
  '.woff2'       = 'font/woff2'
}

$listener = [System.Net.HttpListener]::new()
$prefix = "http://127.0.0.1:$Port/"
$listener.Prefixes.Add($prefix)
try {
  $listener.Start()
} catch {
  Write-Host "端口 $Port 起不来，可能被别的程序占了。" -ForegroundColor Red
  Write-Host '改一个端口再试，例如：serve.ps1 -Port 8791' -ForegroundColor Yellow
  Read-Host '按回车退出'
  exit 1
}

if ($Build) { Write-Host '' ; Write-Host '  [2/2] 启动本地服务 ...' -ForegroundColor Cyan }
Write-Host ''
Write-Host '  JR挑片铺 · 网页版' -ForegroundColor Cyan
Write-Host "  地址    : $prefix"
Write-Host "  目录    : $rootFull"
Write-Host '  关掉这个窗口就停止。'
Write-Host ''

if (-not $NoBrowser) { Start-Process $prefix }

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  $req = $ctx.Request
  $res = $ctx.Response
  try {
    $rel = [System.Uri]::UnescapeDataString($req.Url.AbsolutePath).TrimStart('/')
    if ([string]::IsNullOrWhiteSpace($rel)) { $rel = 'index.html' }

    $target = [System.IO.Path]::GetFullPath((Join-Path $rootFull $rel))
    if (-not $target.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)) {
      $res.StatusCode = 403
      $res.Close()
      continue
    }
    if (Test-Path -LiteralPath $target -PathType Container) {
      $target = Join-Path $target 'index.html'
    }

    if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
      $msg = [System.Text.Encoding]::UTF8.GetBytes("404 Not Found: $rel")
      $res.StatusCode = 404
      $res.ContentType = 'text/plain; charset=utf-8'
      $res.ContentLength64 = $msg.Length
      if ($req.HttpMethod -ne 'HEAD') { $res.OutputStream.Write($msg, 0, $msg.Length) }
      $res.KeepAlive = $false
      $res.Close()
      continue
    }

    $ext = [System.IO.Path]::GetExtension($target).ToLowerInvariant()
    $type = $mime[$ext]
    if (-not $type) { $type = 'application/octet-stream' }

    $bytes = [System.IO.File]::ReadAllBytes($target)
    $res.ContentType = $type
    $res.Headers.Add('Cache-Control', 'no-cache')
    $res.Headers.Add('Service-Worker-Allowed', '/')
    $res.ContentLength64 = $bytes.Length
    if ($req.HttpMethod -ne 'HEAD') { $res.OutputStream.Write($bytes, 0, $bytes.Length) }
    $res.KeepAlive = $false
    $res.Close()
  } catch {
    try {
      $res.StatusCode = 500
      $res.Close()
    } catch { }
  }
}
