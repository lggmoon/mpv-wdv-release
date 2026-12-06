#requires -Version 7.0
<#
.SYNOPSIS
把一份静态构建产物发布为 mpv-wdv-release 的"最新版"，旧版自动删除。

.DESCRIPTION
1. 从 ArtifactDir 收集 mpv.exe / mpv.com / portable_config 等，剔除 cache、watch_later 与日志；
2. 打成固定文件名的 mpv-wdv-static.zip，算 SHA-256；
3. 更新 README 的版本表并提交；
4. 删除 GitHub 上旧的 latest Release 和 tag，新建 latest Release 并上传资产。

.PARAMETER ArtifactDir
构建产物目录，例如 E:\Develops\moompv\dist\mpv-wdv-static\artifact

.PARAMETER Version
版本串，默认 日期-g<上游短 sha>

.PARAMETER SkipPush
只打包并更新本地 README，不推远端、不发 Release

.EXAMPLE
pwsh -File .\publish.ps1 -ArtifactDir 'E:\Develops\moompv\dist\mpv-wdv-static\artifact'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ArtifactDir,
    [string]$Version,
    [string]$SourceRepo = 'E:\Develops\moompv\mpv-wdv',
    [string]$Repo = 'lggmoon/mpv-wdv-release',
    [string]$Notes = '',
    [switch]$SkipPush
)

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot
$assetName = 'mpv-wdv-static.zip'

if (-not (Test-Path -LiteralPath $ArtifactDir)) { throw "产物目录不存在：$ArtifactDir" }
foreach ($need in 'mpv.exe', 'mpv.com', 'portable_config\mpv.conf') {
    if (-not (Test-Path -LiteralPath (Join-Path $ArtifactDir $need))) { throw "产物缺少 $need" }
}

if (-not $Version) {
    $sha = (& git -C $SourceRepo rev-parse --short=9 HEAD 2>$null)
    if (-not $sha) { throw '取不到上游短 sha，请手工指定 -Version' }
    $Version = "$(Get-Date -Format yyyyMMdd)-g$sha".Trim()
}
$buildDate = (Get-Item -LiteralPath (Join-Path $ArtifactDir 'mpv.exe')).LastWriteTime.ToString('yyyy-MM-dd')

# --- 打包 ---------------------------------------------------------------
$stage = Join-Path $env:TEMP ("mpv-wdv-stage-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$zip = Join-Path $env:TEMP $assetName
New-Item -ItemType Directory -Path $stage | Out-Null

$skip = @('cache', 'watch_later', 'shader_cache')
Get-ChildItem -LiteralPath $ArtifactDir -Force |
    Where-Object {
        $_.Name -notin $skip -and
        $_.Name -notlike '*.bak*' -and
        $_.Name -notlike '*.log' -and
        $_.Name -ne $assetName
    } |
    ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $stage -Recurse -Force }

if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -CompressionLevel Optimal
Remove-Item -LiteralPath $stage -Recurse -Force

$sha256 = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
$sizeMB = [math]::Round((Get-Item -LiteralPath $zip).Length / 1MB, 1)
Write-Host "打包完成：$Version  $sizeMB MB  sha256=$sha256"

# --- 更新 README --------------------------------------------------------
$readmePath = Join-Path $repoRoot 'README.md'
$readme = [IO.File]::ReadAllText($readmePath)
$block = @"
<!-- latest:start -->
| 项 | 值 |
| --- | --- |
| 版本 | ``$Version`` |
| 构建日期 | $buildDate |
| 包大小 | $sizeMB MB |
| SHA-256 | ``$sha256`` |
<!-- latest:end -->
"@
$updated = [regex]::Replace($readme, '(?s)<!-- latest:start -->.*?<!-- latest:end -->', $block.TrimEnd())
if ($updated -eq $readme) { throw 'README 里找不到 latest 标记块' }
[IO.File]::WriteAllText($readmePath, $updated, (New-Object Text.UTF8Encoding($false)))

& git -C $repoRoot add README.md
& git -C $repoRoot commit -q -m "release: $Version"
if ($LASTEXITCODE -ne 0) { throw 'git commit 失败' }

if ($SkipPush) {
    Write-Host "已本地提交，未推送。zip 在 $zip"
    return
}

& git -C $repoRoot -c http.proxy= push -q origin master
if ($LASTEXITCODE -ne 0) { throw 'git push 失败' }

# --- 发布 Release -------------------------------------------------------
$cred = "protocol=https`nhost=github.com`n`n" | git credential fill 2>$null
$token = ($cred | Select-String '^password=').Line -replace '^password=', ''
if (-not $token) { throw '取不到 GitHub 凭据' }
$headers = @{
    Authorization          = "token $token"
    'User-Agent'           = 'mpv-wdv-release'
    Accept                 = 'application/vnd.github+json'
}

$api = "https://api.github.com/repos/$Repo"

$old = $null
try { $old = Invoke-RestMethod -Uri "$api/releases/tags/latest" -Headers $headers } catch { }
if ($old) {
    Invoke-RestMethod -Uri "$api/releases/$($old.id)" -Method Delete -Headers $headers | Out-Null
    Write-Host "已删除旧 Release：$($old.name)"
}
try { Invoke-RestMethod -Uri "$api/git/refs/tags/latest" -Method Delete -Headers $headers | Out-Null } catch { }

$bodyText = @"
静态包 ``$Version``

- 构建日期：$buildDate
- 大小：$sizeMB MB
- SHA-256：``$sha256``

解压后双击 ``mpv.exe`` 即可使用，``portable_config`` 已随包附带。
$Notes
"@

$newBody = @{
    tag_name         = 'latest'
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
Write-Host "完成。"
