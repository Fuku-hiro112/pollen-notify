# 開発用データベースのパスワードを、自動で作った新しいものに変える。
#   データベースと .env の両方を変え、新しいパスワードでつながることを確かめる。値は画面に出さない。
#   途中で失敗したら、元のパスワードに戻す。使い方: db-password.cmd をダブルクリック(DB を起動してから)
param(
    [string]$Container = 'pollen-notify-db',
    [string]$EnvFile = (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) '.env')
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$utf8 = New-Object Text.UTF8Encoding($false)

function Invoke-Sql([string]$sql) {
    # パスワードがコマンドの一覧に出ないよう、標準入力で渡す
    $sql | docker exec -i $Container psql -q -v ON_ERROR_STOP=1 -U $user -d $db | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'データベースのパスワードを変えられませんでした' }
}
function Test-Login([string]$pw) {
    # コンテナ自身のネットワークの番地を通すと、パスワードが必ず確かめられる(127.0.0.1 は確かめずに通す設定)
    # -e に名前だけを書くと、値は環境変数から渡り、コマンドの一覧に出ない
    $ip = ((docker exec $Container hostname -i) -split '\s+')[0]
    $env:PGPASSWORD = $pw
    $ErrorActionPreference = 'Continue'   # 5.1 は、つなげないときの標準エラーを例外にしてしまう
    try { docker exec -e PGPASSWORD $Container psql -w -h $ip -U $user -d $db -tAc 'select 1' 2>$null | Out-Null; return ($LASTEXITCODE -eq 0) }
    finally { Remove-Item Env:PGPASSWORD }
}

try {
    if (-not (Test-Path $EnvFile)) { throw '.env がありません' }
    $text = [IO.File]::ReadAllText($EnvFile)
    $map = @{}
    foreach ($line in ($text -split "`r?`n")) { if ($line -match '^\s*([A-Z_]+)=(.*)$') { $map[$Matches[1]] = $Matches[2].Trim() } }
    $user = $map['POSTGRES_USER']; $db = $map['POSTGRES_DB']; $old = $map['POSTGRES_PASSWORD']
    if ($user -notmatch '^\w+$' -or $db -notmatch '^\w+$' -or -not $old) { throw '.env の POSTGRES_USER / POSTGRES_DB / POSTGRES_PASSWORD を確かめてください' }
    if ((docker ps --format '{{.Names}}') -notcontains $Container) { throw "データベース($Container)が動いていません。先に db-start.cmd を実行してください" }

    if (-not (Test-Login $old)) { throw '.env の今のパスワードでつながりません。データベースと .env がずれています' }

    $bytes = New-Object byte[] 24
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $rng.GetBytes($bytes); $rng.Dispose()
    $new = -join ($bytes | ForEach-Object { $_.ToString('x2') })

    Invoke-Sql "ALTER USER $user PASSWORD '$new';"
    try {
        if (-not (Test-Login $new)) { throw '新しいパスワードでつながりませんでした' }
        $changed = [regex]::Replace($text, '(?m)^(\s*POSTGRES_PASSWORD=)[^\r\n]*', { param($m) $m.Groups[1].Value + $new })
        [IO.File]::WriteAllText($EnvFile, $changed, $utf8)
    } catch {
        Invoke-Sql ("ALTER USER $user PASSWORD '" + $old.Replace("'", "''") + "';")
        throw ($_.Exception.Message + '。元のパスワードに戻しました')
    }
    Write-Host '変えました。データベースと .env の両方が新しいパスワードです。'
    Write-Host 'アプリを動かしているときは、起動し直してください。IntelliJ などの DB 接続は、.env の値を入れ直してください。'
    exit 0
} catch {
    Write-Host ('変えていません: ' + $_.Exception.Message)
    exit 1
}
