# pollen-notify を、別の Windows PC でも動かすための準備(管理者権限は不要)
#
#   リポジトリ直下の setup.cmd から呼ばれる。何度実行しても同じ結果になる。
#   足りない道具だけを、持ち運び用(インストール不要)の版でダウンロードして使う。
#     - JDK 21        : ビルドとテスト(./gradlew)に必要
#     - Python 3       : ダッシュボード更新と e2e に必要
#     - PostgreSQL 16  : Docker が無い PC で、アプリと e2e の DB に使う
#   置き場所は %LOCALAPPDATA%\pollen-notify\tools (リポジトリの外)。
#
#   引数(主に動作確認用):
#     -ToolsRoot <dir>  道具の置き場所を変える
#     -ForcePortable    PC に道具があっても、持ち運び用を用意する
#     -NoUserEnv        ユーザー環境変数と ~/.gradle/gradle.properties を変更しない

param(
    [string]$ToolsRoot = (Join-Path $env:LOCALAPPDATA 'pollen-notify\tools'),
    [switch]$ForcePortable,
    [switch]$NoUserEnv
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }   # 日本語の表示を UTF-8 にそろえる
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

# 版とハッシュは固定する(2026-12-19 に取得して確かめた値)。上げるときは、ここを書き換える。
$Pkgs = @{
    jdk = @{
        Name    = 'JDK 21 (Eclipse Temurin)'
        Version = '21.0.13.1+2'
        Url     = 'https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.13.1%2B2/OpenJDK21U-jdk_x64_windows_hotspot_21.0.13.1_2.zip'
        Sha256  = 'bbebea1469996b276683c9299c227b294f85c847039c82633218186a4ad4fbf2'
        Inner   = 'jdk-21.0.13.1+2'
        Members = @()
    }
    python = @{
        Name    = 'Python 3.13 (embeddable)'
        Version = '3.13.17'
        Url     = 'https://www.python.org/ftp/python/3.13.17/python-3.13.17-embed-amd64.zip'
        Sha256  = '9e35319bffedab8b36ad44d8f377cb4f1733bcec257a0b6d04d94f01486ddb38'
        Inner   = ''
        Members = @()
    }
    pgsql = @{
        Name    = 'PostgreSQL 16 (binaries)'
        Version = '16.16-1'
        Url     = 'https://get.enterprisedb.com/postgresql/postgresql-16.16-1-windows-x64-binaries.zip'
        Sha256  = '5c0d06f3d26a929ecb36dd931409f1e51a4181355794a259b90aae8bffc57a9f'
        Inner   = 'pgsql'
        Members = @('pgsql/bin', 'pgsql/lib', 'pgsql/share')
    }
}

$Results = New-Object System.Collections.Generic.List[object]
function Add-Result($tool, $state, $detail) {
    $Results.Add([pscustomobject]@{ '道具' = $tool; '状態' = $state; '詳しく' = $detail })
}

function Write-Step($msg) { Write-Host "[setup] $msg" }

# ---------------------------------------------------------------- 調べる
function Get-JavaMajor($javaExe) {
    $ErrorActionPreference = 'Continue'   # java -version は標準エラーに出す。Windows PowerShell 5.1 で例外にしない
    try {
        $out = & $javaExe -version 2>&1 | Out-String
        if ($out -match 'version "(\d+)') { return [int]$Matches[1] }
    } catch { }
    return 0
}

function Find-Java21 {
    $cands = @()
    if ($env:JAVA_HOME) { $cands += (Join-Path $env:JAVA_HOME 'bin\java.exe') }
    $cmd = Get-Command java.exe -ErrorAction SilentlyContinue
    if ($cmd) { $cands += $cmd.Source }
    foreach ($c in $cands) {
        if ((Test-Path $c) -and (Get-JavaMajor $c) -eq 21) { return (Split-Path (Split-Path $c)) }
    }
    return $null
}

function Test-AnyJava {
    if ($env:JAVA_HOME -and (Test-Path (Join-Path $env:JAVA_HOME 'bin\java.exe'))) { return $true }
    return [bool](Get-Command java.exe -ErrorAction SilentlyContinue)
}

function Find-RealPython {
    $ErrorActionPreference = 'Continue'
    # Microsoft Store の偽 python(WindowsApps)は実行するとストアが開くことがあるので、実行せずに除く
    $py = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($py) {
        try { $v = & $py.Source -3 -c "import sys;print(sys.version_info[0])" 2>$null; if ($v -eq '3') { return "$($py.Source) -3" } } catch { }
    }
    foreach ($c in @(Get-Command python.exe -All -ErrorAction SilentlyContinue)) {
        if ($c.Source -like '*\WindowsApps\*') { continue }
        try { $v = & $c.Source -c "import sys;print(sys.version_info[0])" 2>$null; if ($v -eq '3') { return $c.Source } } catch { }
    }
    return $null
}

function Test-Docker {
    $ErrorActionPreference = 'Continue'
    $d = Get-Command docker.exe -ErrorAction SilentlyContinue
    if (-not $d) { return $false }
    try { & $d.Source info *> $null; return ($LASTEXITCODE -eq 0) } catch { return $false }
}

# ---------------------------------------------------------------- 用意する
function Get-Download($url, $dest) {
    $ErrorActionPreference = 'Continue'
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        & $curl.Source -L --fail --silent --show-error -o $dest $url
        if ($LASTEXITCODE -ne 0) { throw "ダウンロードに失敗しました: $url" }
    } else {
        Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing
    }
}

function Get-Sha256($path) {
    # Get-FileHash は、PowerShell 7 から起動したときなどに見つからないことがあるため、.NET で直接計算する
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($path)
    try { return (($sha.ComputeHash($fs) | ForEach-Object { $_.ToString('x2') }) -join '') }
    finally { $fs.Dispose(); $sha.Dispose() }
}

function Install-Portable($key) {
    $p = $Pkgs[$key]
    $target = Join-Path $ToolsRoot $key
    $marker = Join-Path $target '.pollen-version'
    if ((Test-Path $marker) -and ((Get-Content $marker -Raw).Trim() -eq $p.Version)) {
        return @{ Path = $target; Fresh = $false }
    }
    New-Item -ItemType Directory -Force -Path $ToolsRoot | Out-Null
    $zip = Join-Path $ToolsRoot "$key-$($p.Version).zip"
    Write-Step "$($p.Name) $($p.Version) をダウンロード中..."
    Get-Download $p.Url $zip
    $hash = Get-Sha256 $zip
    if ($hash -ne $p.Sha256) {
        Remove-Item $zip -Force
        throw "$($p.Name) のハッシュが一致しません(期待 $($p.Sha256) / 実際 $hash)。ダウンロードが壊れたか、差し替えられています。"
    }
    $tmp = Join-Path $ToolsRoot "_extract-$key"
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    Write-Step "$($p.Name) を展開中..."
    $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
    if (Test-Path $tar) {
        $ErrorActionPreference = 'Continue'
        $tarArgs = @('-xf', $zip, '-C', $tmp) + $p.Members
        & $tar @tarArgs
        if ($LASTEXITCODE -ne 0) { throw "$($p.Name) の展開に失敗しました" }
        $ErrorActionPreference = 'Stop'
    } else {
        Expand-Archive -Path $zip -DestinationPath $tmp -Force
    }
    $src = if ($p.Inner) { Join-Path $tmp $p.Inner } else { $tmp }
    if (Test-Path $target) { Remove-Item $target -Recurse -Force }
    Move-Item $src $target
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Remove-Item $zip -Force
    Set-Content -Path $marker -Value $p.Version -Encoding ASCII
    return @{ Path = $target; Fresh = $true }
}

function Set-UserEnv($name, $value) {
    if ($NoUserEnv) { Write-Step "(-NoUserEnv のため変更しない) ユーザー環境変数 $name = $value"; return }
    [Environment]::SetEnvironmentVariable($name, $value, 'User')
}

function Set-GradleJavaPath($jdkHome) {
    # Gradle がビルドに使う JDK 21 を見つけられるようにする(~/.gradle/gradle.properties。このリポジトリの外)
    $file = Join-Path $env:USERPROFILE '.gradle\gradle.properties'
    $line = 'org.gradle.java.installations.paths=' + ($jdkHome -replace '\\', '/')
    if ($NoUserEnv) { Write-Step "(-NoUserEnv のため変更しない) $file に $line"; return }
    New-Item -ItemType Directory -Force -Path (Split-Path $file) | Out-Null
    $lines = @()
    if (Test-Path $file) { $lines = @(Get-Content $file | Where-Object { $_ -notmatch '^\s*org\.gradle\.java\.installations\.paths\s*=' }) }
    $lines += $line
    Set-Content -Path $file -Value $lines -Encoding ASCII
}

function Copy-VcRuntime($pgBin, $jdkHome) {
    # PostgreSQL は Visual C++ の部品(DLL)を使う。PC に無いときは、JDK に同梱の同じ DLL を写す
    $dlls = @('vcruntime140.dll', 'vcruntime140_1.dll', 'msvcp140.dll')
    $sys = Join-Path $env:SystemRoot 'System32'
    $missing = @($dlls | Where-Object { -not (Test-Path (Join-Path $sys $_)) -and -not (Test-Path (Join-Path $pgBin $_)) })
    if ($missing.Count -eq 0) { return 'Visual C++ の部品は PC にあり' }
    if (-not $jdkHome) { return "Visual C++ の部品が足りません($($missing -join ', '))。JDK が見つからないため写せませんでした" }
    foreach ($d in $missing) {
        $from = Join-Path $jdkHome "bin\$d"
        if (Test-Path $from) { Copy-Item $from $pgBin }
    }
    $still = @($missing | Where-Object { -not (Test-Path (Join-Path $pgBin $_)) })
    if ($still.Count -gt 0) { return "Visual C++ の部品が足りません($($still -join ', '))" }
    return "Visual C++ の部品($($missing -join ', '))を JDK から写した"
}

# ---------------------------------------------------------------- 本体
Write-Step "リポジトリ: $RepoRoot"
Write-Step "道具の置き場所: $ToolsRoot"

# JDK 21
$jdkHome = $null
$found = if ($ForcePortable) { $null } else { Find-Java21 }
if ($found) {
    $jdkHome = $found
    Add-Result 'JDK 21' 'PC にあり' $found
} else {
    $r = Install-Portable 'jdk'
    $jdkHome = $r.Path
    $how = if ($r.Fresh) { '用意した' } else { '用意済み' }
    if ((Test-AnyJava) -and -not $ForcePortable) {
        Set-GradleJavaPath $jdkHome
        Add-Result 'JDK 21' $how "$jdkHome(別の版の Java があるので JAVA_HOME は変えず、Gradle にだけ教えた)"
    } else {
        Set-UserEnv 'JAVA_HOME' $jdkHome
        Add-Result 'JDK 21' $how "$jdkHome(ユーザー環境変数 JAVA_HOME に設定)"
    }
}

# Python
$found = if ($ForcePortable) { $null } else { Find-RealPython }
if ($found) {
    Add-Result 'Python 3' 'PC にあり' $found
} else {
    $r = Install-Portable 'python'
    $how = if ($r.Fresh) { '用意した' } else { '用意済み' }
    Add-Result 'Python 3' $how "$($r.Path)(scripts/python.sh が自動で使う)"
}

# PostgreSQL(Docker が無いときだけ)
$hasDocker = if ($ForcePortable) { $false } else { Test-Docker }
if ($hasDocker) {
    Add-Result 'DB' 'Docker を使う' 'docker compose で PostgreSQL を起動する'
} else {
    $r = Install-Portable 'pgsql'
    $how = if ($r.Fresh) { '用意した' } else { '用意済み' }
    $vc = Copy-VcRuntime (Join-Path $r.Path 'bin') $jdkHome
    Add-Result 'DB' $how "$($r.Path)(Docker の代わりに使う。$vc)"
}

# .env
$envFile = Join-Path $RepoRoot '.env'
if (Test-Path $envFile) {
    Add-Result '.env' 'あり' '変更しない'
} else {
    Copy-Item (Join-Path $RepoRoot '.env.example') $envFile
    Add-Result '.env' '作った' '.env.example の値で作成。Discord に通知したいときは WEBHOOK_URL を手で入れる'
}

Write-Host ''
$Results | Format-Table -AutoSize -Wrap | Out-String -Width 200 | Write-Host
Write-Host '次にやること:'
Write-Host '  1. ターミナル・IntelliJ・Claude Code を、いったん閉じて開き直す(設定した環境変数を読み込むため)'
Write-Host '  2. DB を起動する: db-start.cmd'
Write-Host '  3. テストを動かす: ./gradlew test --tests "com.fuku.pollen_notify.service.*"'
Write-Host '  詳しい手順: docs/guides/2026-12-19_別のPCで始める.html'
