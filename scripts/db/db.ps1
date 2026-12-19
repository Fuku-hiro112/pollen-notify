# 開発用の PostgreSQL を起動・停止する(管理者権限は不要)
#
#   db-start.cmd / db-stop.cmd から呼ばれる。
#   Docker が使える PC では docker compose を使う(今までどおり)。
#   Docker が無い PC では、setup.cmd が用意した持ち運び用の PostgreSQL を使う。
#   ユーザー名・パスワード・DB 名は .env の POSTGRES_USER / POSTGRES_PASSWORD / POSTGRES_DB。
#
#   使い方: powershell -ExecutionPolicy Bypass -File scripts\db\db.ps1 start|stop|status
#   引数(主に動作確認用): -Port <番号>(既定 5432) -DataDir <dir> -ToolsRoot <dir> -Local(Docker があっても持ち運び用を使う)

param(
    [Parameter(Mandatory = $true)][ValidateSet('start', 'stop', 'status')][string]$Action,
    [int]$Port = 5432,
    [string]$DataDir = (Join-Path $env:LOCALAPPDATA 'pollen-notify\pgdata'),
    [string]$ToolsRoot = (Join-Path $env:LOCALAPPDATA 'pollen-notify\tools'),
    [switch]$Local
)

$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }   # 日本語の表示を UTF-8 にそろえる
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

function Write-Step($msg) { Write-Host "[db] $msg" }

function Read-DotEnv {
    $file = Join-Path $RepoRoot '.env'
    if (-not (Test-Path $file)) { throw ".env がありません。先に setup.cmd を実行してください" }
    $map = @{}
    foreach ($line in Get-Content $file) {
        if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$') { $map[$Matches[1]] = $Matches[2].Trim() }
    }
    foreach ($k in 'POSTGRES_DB', 'POSTGRES_USER', 'POSTGRES_PASSWORD') {
        if (-not $map[$k]) { throw ".env に $k がありません" }
    }
    return $map
}

function Test-Docker {
    $d = Get-Command docker.exe -ErrorAction SilentlyContinue
    if (-not $d) { return $false }
    & $d.Source info *> $null
    return ($LASTEXITCODE -eq 0)
}

try {
    $useDocker = (-not $Local) -and (Test-Docker)
    if ($useDocker) {
        Push-Location $RepoRoot
        switch ($Action) {
            'start'  { Write-Step 'Docker で起動します(docker compose up -d)'; docker compose up -d }
            'stop'   { Write-Step 'Docker の DB を止めます(docker compose stop。データは残る)'; docker compose stop }
            'status' { docker compose ps }
        }
        $code = $LASTEXITCODE
        Pop-Location
        exit $code
    }

    $bin = Join-Path $ToolsRoot 'pgsql\bin'
    if (-not (Test-Path (Join-Path $bin 'pg_ctl.exe'))) {
        throw "Docker が使えず、持ち運び用の PostgreSQL もありません($bin)。先に setup.cmd を実行してください"
    }
    $pgctl = Join-Path $bin 'pg_ctl.exe'
    $log = "$DataDir-$Port.log"

    if ($Action -eq 'status') { & $pgctl -D $DataDir status; exit $LASTEXITCODE }
    if ($Action -eq 'stop') {
        if (-not (Test-Path $DataDir)) { Write-Step 'まだ一度も起動していません'; exit 0 }
        & $pgctl -D $DataDir stop -m fast
        exit $LASTEXITCODE
    }

    # ---- start
    $envs = Read-DotEnv
    $user = $envs['POSTGRES_USER']; $db = $envs['POSTGRES_DB']
    $env:PGPASSWORD = $envs['POSTGRES_PASSWORD']

    if (-not (Test-Path (Join-Path $DataDir 'PG_VERSION'))) {
        Write-Step "初回の準備(initdb): $DataDir"
        New-Item -ItemType Directory -Force -Path (Split-Path $DataDir) | Out-Null
        $pw = [IO.Path]::GetTempFileName()
        try {
            [IO.File]::WriteAllText($pw, $envs['POSTGRES_PASSWORD'])
            & (Join-Path $bin 'initdb.exe') -D $DataDir -U $user "--pwfile=$pw" -A scram-sha-256 -E UTF8 --no-locale | Out-Host
            if ($LASTEXITCODE -ne 0) { throw 'initdb に失敗しました' }
        } finally { Remove-Item $pw -Force -ErrorAction SilentlyContinue }
    }

    & $pgctl -D $DataDir status *> $null
    if ($LASTEXITCODE -eq 0) {
        Write-Step 'もう起動しています'
    } else {
        Write-Step "起動します(port $Port。ログ: $log)"
        # 見えない別のウィンドウで起動する。このウィンドウを閉じても DB は止まらない
        # Start-Process -Wait は子のプロセス(起動した DB)の終了まで待ってしまうので使わず、pg_ctl 本体の終了だけを待つ
        $p = Start-Process -FilePath $pgctl -ArgumentList @('-D', "`"$DataDir`"", '-l', "`"$log`"", '-o', "`"-p $Port`"", '-w', '-t', '60', 'start') `
            -WindowStyle Hidden -PassThru
        $null = $p.Handle   # 終了コードを後で読めるようにする(Windows PowerShell 5.1 対策)
        $p.WaitForExit()
        if ($p.ExitCode -ne 0) {
            Write-Step '起動に失敗しました。ログの最後:'
            if (Test-Path $log) { Get-Content $log -Tail 15 | Out-Host }
            exit 1
        }
    }

    $exists = & (Join-Path $bin 'psql.exe') -h localhost -p $Port -U $user -d postgres -Atc "select 1 from pg_database where datname = '$db'"
    if ($exists -ne '1') {
        Write-Step "DB $db を作ります"
        & (Join-Path $bin 'createdb.exe') -h localhost -p $Port -U $user $db
        if ($LASTEXITCODE -ne 0) { throw "DB $db の作成に失敗しました" }
    }
    Write-Step "準備できました: jdbc:postgresql://localhost:$Port/$db(ユーザー $user)"
    exit 0
} catch {
    Write-Host "[db] エラー: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
