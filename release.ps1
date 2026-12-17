<#
  JR挑片铺 · 一键发版（Gitee 安装包 + 落地页链接）

  平时怎么用：
    双击 发布.bat          先把网页版代码推到线上
    双击 发版.bat          再发安装包（就是本脚本）

  命令行：
    pwsh -File release.ps1                 自动推导下一个版本号，回车间确认
    pwsh -File release.ps1 -Version v1.2.0 直接指定版本号
    pwsh -File release.ps1 -DryRun         只打印要做什么，不真发

  做的事：
    1. 在 发布包\Win版、发布包\Mac版 里找最新的 zip
    2. 复制成 ASCII 文件名（中文名会被平台截断）
    3. 在 Gitee 建发行版 + 上传附件（直连约 2MB/s，45MB 约 20 秒）
    4. 把 index.html / README.md 的下载链接换成新版本号
    5. 提交并推送（GitHub + Gitee 镜像）

  令牌从哪来：优先 -Token，其次环境变量 GITEE_TOKEN，最后从 git 的 gitee 远端地址里取。
#>
param(
  [string]$Version = '',
  [string]$Repo = 'cheyu0101/jr-photo-picker',
  [string]$Token = '',
  [switch]$DryRun,
  [switch]$SkipLinkUpdate
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$root = Split-Path $here -Parent

function Write-Step($text) { Write-Host ""; Write-Host "  $text" -ForegroundColor Cyan }
function Write-Ok($text) { Write-Host "        $text" -ForegroundColor Green }
function Write-Note($text) { Write-Host "        $text" -ForegroundColor DarkGray }
function Write-Warn($text) { Write-Host "        $text" -ForegroundColor Yellow }
function Fail($text) {
  Write-Host ""
  Write-Host "  $text" -ForegroundColor Red
  Write-Host ""
  Read-Host '按回车退出'
  exit 1
}

function Find-Git {
  $cmd = Get-Command git -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  $ghd = Join-Path $env:LOCALAPPDATA 'GitHubDesktop'
  if (Test-Path -LiteralPath $ghd) {
    $hit = Get-ChildItem -LiteralPath $ghd -Directory -Filter 'app-*' -ErrorAction SilentlyContinue |
      Sort-Object Name -Descending |
      ForEach-Object { Join-Path $_.FullName 'resources\app\git\cmd\git.exe' } |
      Where-Object { Test-Path -LiteralPath $_ } |
      Select-Object -First 1
    if ($hit) { return $hit }
  }
  foreach ($p in @(
      (Join-Path $env:ProgramFiles 'Git\cmd\git.exe'),
      (Join-Path ${env:ProgramFiles(x86)} 'Git\cmd\git.exe'),
      (Join-Path $env:LOCALAPPDATA 'Programs\Git\cmd\git.exe')
    )) { if ($p -and (Test-Path -LiteralPath $p)) { return $p } }
  return $null
}

function Get-Gitee($path, $method = 'Get', $body = $null, $form = $null, $timeout = 60) {
  $uri = "https://gitee.com/api/v5/repos/$Repo$path"
  $params = @{ Uri = $uri; Method = $method; NoProxy = $true; TimeoutSec = $timeout }
  if ($body) {
    $params.Body = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Depth 6 -Compress))
    $params.ContentType = 'application/json; charset=utf-8'
  }
  if ($form) {
    $params.Form = $form
    $params.TimeoutSec = $timeout
  }
  return Invoke-RestMethod @params
}

# ---------- 0. 环境 ----------
$git = Find-Git
Push-Location $here
try {
  if (-not $git) { Fail '没有找到 Git，无法发版。' }

  if (-not $Token) { $Token = $env:GITEE_TOKEN }
  if (-not $Token) {
    $remote = (& $git remote get-url gitee 2>$null)
    if ($remote -match '//[^:@]+:([^@]+)@') { $Token = $Matches[1] }
  }
  if (-not $Token) {
    Fail "没有 Gitee 令牌。三种办法任选其一：`n        - 命令行加 -Token xxxx`n        - 设环境变量 GITEE_TOKEN`n        - git remote add gitee https://oauth2:<令牌>@gitee.com/$Repo.git"
  }

  # 代码是否已推送
  $dirty = (& $git status --porcelain) -join ''
  $ahead = (& $git rev-list --count '@{u}..HEAD' 2>$null)
  if ($dirty -and -not $DryRun) {
    Write-Warn '本地还有没提交的改动（安装包链接会被一起提交，没关系）。'
  }
  if ($ahead -and [int]$ahead -gt 0) {
    Write-Warn "本地比远端多 $ahead 个提交，建议先双击 发布.bat 或 git push。"
  }

  # ---------- 1. 找安装包 ----------
  Write-Step '[1/5] 找安装包 ...'
  $winZip = Get-ChildItem -LiteralPath (Join-Path $root '发布包\Win版') -Filter '*.zip' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
  $macZip = Get-ChildItem -LiteralPath (Join-Path $root '发布包\Mac版') -Filter '*.zip' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $winZip -and -not $macZip) { Fail '发布包\Win版 和 发布包\Mac版 里都没有 zip。' }
  if ($winZip) { Write-Note ("Windows：{0}（{1:N1} MB，{2}）" -f $winZip.Name, ($winZip.Length / 1MB), $winZip.LastWriteTime.ToString('MM-dd HH:mm')) }
  if ($macZip) { Write-Note ("Mac：{0}（{1:N1} MB，{2}）" -f $macZip.Name, ($macZip.Length / 1MB), $macZip.LastWriteTime.ToString('MM-dd HH:mm')) }

  # ---------- 2. 版本号 ----------
  Write-Step '[2/5] 定版本号 ...'
  if (-not $Version) {
    $guess = 'v1.1.0'
    try {
      $tags = Get-Gitee '/tags'
      $nums = $tags | ForEach-Object { if ($_.name -match '^v(\d+)\.(\d+)\.(\d+)$') { [version]("{0}.{1}.{2}" -f $Matches[1], $Matches[2], $Matches[3]) } }
      if ($nums) {
        $max = $nums | Sort-Object -Descending | Select-Object -First 1
        $guess = 'v{0}.{1}.{2}' -f $max.Major, ($max.Minor + 1), 0
      }
    } catch { Write-Note '查不到历史标签，用默认号。' }
    $typed = Read-Host "        新版本号（回车 = $guess）"
    if (-not [string]::IsNullOrWhiteSpace($typed)) { $guess = $typed.Trim() }
    $Version = $guess
  }
  if ($Version -notmatch '^v') { $Version = "v$Version" }
  if ($Version -notmatch '^v\d+\.\d+(\.\d+)?$') { Fail "版本号格式不对：$Version（要像 v1.1.0）" }
  $verNum = $Version.TrimStart('v')
  Write-Ok $Version

  $base = "https://gitee.com/$Repo/releases/download/$Version"
  $winName = "JR-photo-picker-$verNum-windows-portable.zip"
  $macName = "JR-photo-picker-$verNum-mac.zip"
  $winUrl = if ($winZip) { "$base/$winName" } else { '' }
  $macUrl = if ($macZip) { "$base/$macName" } else { '' }

  if ($DryRun) {
    Write-Step '[DryRun] 计划如下，不实际发版：'
    Write-Note "版本：$Version"
    if ($winZip) { Write-Note "上传：$($winZip.FullName) -> $winName" }
    if ($macZip) { Write-Note "上传：$($macZip.FullName) -> $macName" }
    if (-not $SkipLinkUpdate) { Write-Note '改写：index.html / README.md 的下载链接与版本号' }
    Write-Note '提交并推送 origin + gitee'
    exit 0
  }

  # 版本已存在就不重复建（Gitee 对不存在的标签返回 200 + body "null"，只能看返回值）
  $existing = $null
  try { $existing = Get-Gitee "/releases/tags/$Version" 'Get' $null $null 20 } catch {
    $code = 0
    try { $code = [int]$_.Exception.Response.StatusCode } catch { $code = 0 }
    if ($code -eq 401 -or $code -eq 403) { Fail "令牌无效或权限不够（HTTP $code）。" }
    if ($code -and $code -ne 404) { Write-Warn "查重请求失败（HTTP $code），继续尝试创建。" }
  }
  if ($existing -and $existing.id) {
    Fail "Gitee 上已经有 $Version 这个发行版了。换个版本号，或先去网页删掉它再重发。"
  }

  # ---------- 3. 建发行版 ----------
  Write-Step '[3/5] 在 Gitee 建发行版 ...'
  $notes = @()
  if ($winZip) { $notes += ("Windows 便携版 {0:N1} MB，解压后双击「启动JR挑片铺.bat」。" -f ($winZip.Length / 1MB)) }
  if ($macZip) { $notes += ("Mac 启动包 {0:N1} MB，解压后按包内说明操作。" -f ($macZip.Length / 1MB)) }
  $notes += '原图不上传，全程在本机处理。'
  $rel = Get-Gitee '/releases' 'Post' @{
    access_token      = $Token
    tag_name          = $Version
    target_commitish  = 'main'
    name              = "JR挑片铺 $Version"
    body              = ($notes -join "`n")
    prerelease        = $false
  }
  if (-not $rel.id) { Fail '创建发行版没返回 id，看看网页上是否成功。' }
  Write-Ok "发行版 id=$($rel.id)"

  # ---------- 4. 传附件 ----------
  Write-Step '[4/5] 上传安装包 ...'
  $tmp = Join-Path $env:TEMP 'jr_release'
  New-Item -ItemType Directory -Force -Path $tmp | Out-Null
  $uploaded = @()
  foreach ($job in @(
      @{ zip = $winZip; name = $winName },
      @{ zip = $macZip; name = $macName }
    )) {
    if (-not $job.zip) { continue }
    $copy = Join-Path $tmp $job.name
    Copy-Item -LiteralPath $job.zip.FullName -Destination $copy -Force
    $sw = [Diagnostics.Stopwatch]::StartNew()
    # 附件上传走 multipart，令牌放在查询串里（放表单里 Gitee 会报 40001 登录失效）
    $uploadUri = "https://gitee.com/api/v5/repos/$Repo/releases/$($rel.id)/attach_files?access_token=$Token"
    $res = Invoke-RestMethod -Uri $uploadUri -Method Post -Form @{ file = (Get-Item -LiteralPath $copy) } -NoProxy -TimeoutSec 600
    $sw.Stop()
    $mb = $job.zip.Length / 1MB
    $sec = [Math]::Max(1, $sw.Elapsed.TotalSeconds)
    Write-Ok ("{0}  ({1:N1} MB, {2:N0}s, {3:N1} MB/s)" -f $res.name, $mb, $sec, ($mb / $sec))
    $uploaded += $res.browser_download_url
    Remove-Item -LiteralPath $copy -Force -ErrorAction SilentlyContinue
  }
  if (-not $uploaded) { Fail '一个附件都没传上去。' }

  # ---------- 5. 改链接并推送 ----------
  if (-not $SkipLinkUpdate) {
    Write-Step '[5/5] 更新落地页下载链接 ...'
    $idx = Join-Path $here 'index.html'
    if (Test-Path -LiteralPath $idx) {
      $html = Get-Content -LiteralPath $idx -Raw -Encoding UTF8
      if ($winUrl) { $html = [regex]::Replace($html, 'https://gitee\.com/[^"]*releases/download/v[^/]+/JR-photo-picker-[^"]*windows-portable\.zip', $winUrl) }
      if ($macUrl) { $html = [regex]::Replace($html, 'https://gitee\.com/[^"]*releases/download/v[^/]+/JR-photo-picker-[^"]*mac\.zip', $macUrl) }
      $html = [regex]::Replace($html, '版本 v\d+(\.\d+)*', "版本 $Version")
      if ($winZip) { $html = [regex]::Replace($html, '(Windows 便携版</div>\s*<div class="meta">)\d+(\.\d+)? MB', ('${1}' + ("{0:N1}" -f ($winZip.Length / 1MB)) + ' MB')) }
      if ($macZip) { $html = [regex]::Replace($html, '(Mac 启动包</div>\s*<div class="meta">)\d+(\.\d+)? MB', ('${1}' + ("{0:N1}" -f ($macZip.Length / 1MB)) + ' MB')) }
      Set-Content -LiteralPath $idx -Value $html -Encoding UTF8 -NoNewline
      Write-Ok 'index.html 已更新'
    }
    $rd = Join-Path $here 'README.md'
    if (Test-Path -LiteralPath $rd) {
      $md = Get-Content -LiteralPath $rd -Raw -Encoding UTF8
      if ($winUrl) { $md = [regex]::Replace($md, 'https://gitee\.com/[^\s)]*releases/download/v[^\s)]*/JR-photo-picker-[^\s)]*windows-portable\.zip', $winUrl) }
      if ($macUrl) { $md = [regex]::Replace($md, 'https://gitee\.com/[^\s)]*releases/download/v[^\s)]*/JR-photo-picker-[^\s)]*mac\.zip', $macUrl) }
      if ($winZip) { $md = [regex]::Replace($md, 'Windows 便携版（[0-9.]+ MB', ('Windows 便携版（{0:N1} MB' -f ($winZip.Length / 1MB))) }
      if ($macZip) { $md = [regex]::Replace($md, 'Mac 启动包（[0-9.]+ MB', ('Mac 启动包（{0:N1} MB' -f ($macZip.Length / 1MB))) }
      Set-Content -LiteralPath $rd -Value $md -Encoding UTF8 -NoNewline
      Write-Ok 'README.md 已更新'
    }

    & $git add index.html README.md 2>$null
    & $git diff --cached --quiet
    if ($LASTEXITCODE -ne 0) {
      & $git -c user.name='3149690366-create' -c user.email='3149690366@qq.com' commit -m "release: $Version 安装包" | Out-Null
      foreach ($r in @('origin', 'gitee')) {
        if (& $git remote get-url $r 2>$null) {
          & $git push $r HEAD:main 2>&1 | ForEach-Object { Write-Note $_ }
          if ($LASTEXITCODE -eq 0) { Write-Ok "已推送 $r" } else { Write-Warn "$r 推送失败，稍后手动 git push $r main" }
        }
      }
    } else {
      Write-Note '链接没变化，跳过提交。'
    }
  }

  Write-Host ''
  Write-Host "  发版完成：$Version" -ForegroundColor Green
  foreach ($u in $uploaded) { Write-Host "  $u" -ForegroundColor Cyan }
  Write-Host ''
  Write-Host "  发行版页：https://gitee.com/$Repo/releases/tag/$Version" -ForegroundColor DarkGray
  Write-Host ''
} finally {
  Pop-Location
}
Read-Host '按回车退出'
