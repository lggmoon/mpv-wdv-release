#requires -Version 7.0
<#
.SYNOPSIS
把一份 mpv-wdv 静态包发布到 mpv-wdv-release，只保留最新一版；包名与 mpv-wdv 仓库保持一致。

.DESCRIPTION
两种用法：
  1. -ZipPath     直接发布现成的 zip，沿用原文件名、原内容，不重新打包；
  2. -ArtifactDir 从构建产物目录打包，按 mpv-wdv 的命名规则生成
     mpv-wdv-x86_64-<日期>-g<短sha>.zip，并剔除 cache/、watch_later/。

发布流程：更新 README 版本表并提交 → 删掉旧的 Release 和 tag → 新建并上传。

.PARAMETER ZipPath
现成的静态包，例如从 mpv-wdv 的 Release 下载下来的 mpv-wdv-x86_64-20261205-g8786a5a32.zip

.PARAMETER ArtifactDir
构建产物目录，例如 E:\Develops\moompv\dist\mpv-wdv-static\artifact

.PARAMETER Version
版本串，默认从文件名里的 <日期>-g<sha> 推断

.PARAMETER SkipPush
只更新本地 README 并提交，不推远端、不发 Release

.EXAMPLE
pwsh -File .\publish.ps1 -ZipPath 'D:\download\mpv-wdv-x86_64-20261205-g8786a5a32.zip'

.EXAMPLE
pwsh -File .\publish.ps1 -ArtifactDir 'E:\Develops\moompv\dist\mpv-wdv-static\artifact'
#>
[CmdletBinding(DefaultParameterSetName = 'Dir')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Dir')][string]$ArtifactDir,
    [Parameter(Mandatory, ParameterSetName = 'Zip')][string]$ZipPath,
    [string]$Version,
    [string]$SourceRepo = 'E:\Develops\moompv\mpv-wdv',
    [string]$Repo = 'lggmoon/mpv-wdv-release',
    [string]$Notes = '',
    [switch]$SkipPush
)

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot

if ($PSCmdlet.ParameterSetName -eq 'Zip') {
    if (-not (Test-Path -LiteralPath $ZipPath)) { throw "找不到 zip：$ZipPath" }
    $zip = (Resolve-Path -LiteralPath $ZipPath).Path
    $assetName = Split-Path -Leaf $zip
} else {
    if (-not (Test-Path -LiteralPath $ArtifactDir)) { throw "产物目录不存在：$ArtifactDir" }
    foreach ($need in 'mpv.exe', 'mpv.com', 'portable_config\mpv.conf') {
        if (-not (Test-Path -LiteralPath (Join-Path $ArtifactDir $need))) { throw "产物缺少 $need" }
    }
    $sha = (& git -C $SourceRepo rev-parse --short=9 HEAD 2>$null)
    if (-not $sha) { throw '取不到上游短 sha，请改用 -ZipPath 或指定 -Version' }
    $buildDate = (Get-Item -LiteralPath (Join-Path $ArtifactDir 'mpv.exe')).LastWriteTime.ToString('yyyyMMdd')
    $assetName = "mpv-wdv-x86_64-$buildDate-g$sha.zip"

    $stage = Join-Path $env:TEMP ("mpv-wdv-stage-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $zip = Join-Path $env:TEMP $assetName
    New-Item -ItemType Directory -Path $stage | Out-Null
    $skip = @('cache', 'watch_later', 'shader_cache')
    Get-ChildItem -LiteralPath $ArtifactDir -Force |
        Where-Object {
            $_.Name -notin $skip -and
            $_.Name -notlike '*.bak*' -and
            $_.Name -notlike '*.log'
        } |
        ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $stage -Recurse -Force }
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -CompressionLevel Optimal
    Remove-Item -LiteralPath $stage -Recurse -Force
}

if (-not $Version) {
    if ($assetName -match '(\d{8})-g([0-9a-f]{7,9})') {
        $Version = "$($matches[1])-g$($matches[2])"
    } else {
        $Version = (Get-Date -Format yyyyMMdd)
    }
}

$sha256 = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
$sizeMB = [math]::Round((Get-Item -LiteralPath $zip).Length / 1MB, 1)
Write-Host "准备发布：$assetName  $sizeMB MB  sha256=$sha256"

# --- 更新 README --------------------------------------------------------
$readmePath = Join-Path $repoRoot 'README.md'
$readme = [IO.File]::ReadAllText($readmePath)
$block = @"
<!-- latest:start -->
| 项 | 值 |
| --- | --- |
| 版本 | ``$Version`` |
| 文件 | [``$assetName``](https://github.com/$Repo/releases/download/$Version/$assetName) |
| 大小 | $sizeMB MB |
| SHA-256 | ``$sha256`` |
<!-- latest:end -->
"@
if ($readme -notmatch '(?s)<!-- latest:start -->.*?<!-- latest:end -->') { throw 'README 里找不到 latest 标记块' }
$updated = [regex]::Replace($readme, '(?s)<!-- latest:start -->.*?<!-- latest:end -->', $block.TrimEnd())
if ($updated -ne $readme) {
    [IO.File]::WriteAllText($readmePath, $updated, (New-Object Text.UTF8Encoding($false)))
}

& git -C $repoRoot add README.md
& git -C $repoRoot diff --cached --quiet
if ($LASTEXITCODE -ne 0) {
    & git -C $repoRoot commit -q -m "release: $Version"
    if ($LASTEXITCODE -ne 0) { throw 'git commit 失败' }
}

if ($SkipPush) {
    Write-Host "已本地提交，未推送。zip：$zip"
    return
}

& git -C $repoRoot -c http.proxy= -c http.version=HTTP/1.1 push -q origin master
if ($LASTEXITCODE -ne 0) { throw 'git push 失败' }

# --- 替换 Release -------------------------------------------------------
$cred = "protocol=https`nhost=github.com`n`n" | git credential fill 2>$null
$token = ($cred | Select-String '^password=').Line -replace '^password=', ''
if (-not $token) { throw '取不到 GitHub 凭据' }
$headers = @{
    Authorization = "token $token"
    'User-Agent'  = 'mpv-wdv-release'
    Accept        = 'application/vnd.github+json'
}
$api = "https://api.github.com/repos/$Repo"

$old = Invoke-RestMethod -Uri "$api/releases" -Headers $headers
foreach ($r in @($old)) {
    Invoke-RestMethod -Uri "$api/releases/$($r.id)" -Method Delete -Headers $headers | Out-Null
    try { Invoke-RestMethod -Uri "$api/git/refs/tags/$($r.tag_name)" -Method Delete -Headers $headers | Out-Null } catch { }
    Write-Host "已删除旧 Release：$($r.tag_name)"
}

$bodyText = @"
``$assetName``

- 版本：$Version
- 大小：$sizeMB MB
- SHA-256：``$sha256``

解压后双击 ``mpv.exe`` 即可使用，``portable_config`` 已随包附带。
$Notes
"@

$newBody = @{
    tag_name         = $Version
    target_commitish = 'master'
    name             = "mpv-wdv 静态包 $Version"
    body             = $bodyText
    draft            = $false
    prerelease       = $false
} | ConvertTo-Json

$rel = Invoke-RestMethod -Uri "$api/releases" -Method Post -Headers $headers -ContentType 'application/json' -Body $newBody
Write-Host "已创建 Release：$($rel.html_url)"

$uploadUrl = "https://uploads.github.com/repos/$Repo/releases/$($rel.id)/assets?name=$assetName"
$asset = Invoke-RestMethod -Uri $uploadUrl -Method Post -Headers $headers -ContentType 'application/zip' -InFile $zip -TimeoutSec 1800
Write-Host "已上传：$($asset.browser_download_url)"
Write-Host '完成。'
