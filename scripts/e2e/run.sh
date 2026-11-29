#!/usr/bin/env bash
# pollen-notify 隔離e2e検証
#   作業ツリーをコピーし、ダミーDiscord/ダミー花粉API/検証用DBだけに繋いで、
#   通知判定(課題H/I)のシナリオを実行する。元のソース・開発用DB・実Discordには触れない。
#
# 使い方: bash scripts/e2e/run.sh
# 環境変数: E2E_WORKDIR(コピー先) / E2E_KEEP=1(コピー先を残す) / E2E_RUN_SECONDS(各シナリオの待ち秒数)

set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/../.." && pwd)"
WORK="${E2E_WORKDIR:-$(mktemp -d)}"
RUN_SECONDS="${E2E_RUN_SECONDS:-10}"

DB_CONTAINER="pollen-e2e-db"
DB_PORT=55432
DISCORD_PORT=18080
POLLEN_PORT=18081
APP_PORT=18082
DEV_CONTAINER="pollen-notify-db"

CSV_FILE="$WORK/_pollen.csv"
DISCORD_LOG="$WORK/_discord.jsonl"
POLLEN_LOG="$WORK/_pollen_requests.log"
APP_LOG="$WORK/_app.log"
BUILD_LOG="$WORK/_build.log"
SRC="$WORK/src-copy"
POLLEN_STATUS_FILE="$WORK/_pollen_status"     # ダミー花粉APIが返すHTTPステータス(失敗系シナリオ用)
DISCORD_STATUS_FILE="$WORK/_discord_status"   # ダミーDiscordが返すHTTPステータス

FAKE_PID=""
APP_PID=""
FAILS=0
RESULTS=()
WARNS=()

log() { printf '[e2e] %s\n' "$*"; }

record() { # name expected actual ok(0=成功 / 1=失敗)
  local mark="PASS"
  if [ "$4" -ne 0 ]; then mark="FAIL"; FAILS=$((FAILS + 1)); fi
  RESULTS+=("$(printf '%-30s | %-30s | %s | %s' "$1" "$2" "$3" "$mark")")
}

listen_winpid() { # $1=port -> LISTEN しているプロセスの Windows PID (無ければ空)
  netstat -ano 2>/dev/null | grep -E "[:.]$1[[:space:]].*LISTENING" | awk '{print $NF}' | head -1
}

stop_app() {
  if [ -n "$APP_PID" ]; then kill "$APP_PID" 2>/dev/null; fi
  local w i
  for i in $(seq 1 15); do
    w="$(listen_winpid "$APP_PORT")"
    if [ -z "$w" ]; then break; fi
    if [ "$i" -ge 3 ]; then taskkill //F //PID "$w" >/dev/null 2>&1; fi
    sleep 1
  done
  APP_PID=""
}

cleanup() {
  stop_app
  if [ -n "$FAKE_PID" ]; then kill "$FAKE_PID" 2>/dev/null; fi
  docker rm -f "$DB_CONTAINER" >/dev/null 2>&1
  if [ "${E2E_KEEP:-0}" != "1" ] && [ -z "${E2E_WORKDIR:-}" ]; then rm -rf "$WORK"; fi
}
trap cleanup EXIT

src_fingerprint() {
  (cd "$REPO" && find src scripts -type f -print0 | sort -z | xargs -0 sha1sum | sha1sum | cut -d' ' -f1)
}

dev_db_fingerprint() {
  local u d
  u="$(grep -E '^POSTGRES_USER=' "$REPO/.env" 2>/dev/null | cut -d= -f2 | tr -d '\r ')"
  d="$(grep -E '^POSTGRES_DB=' "$REPO/.env" 2>/dev/null | cut -d= -f2 | tr -d '\r ')"
  docker exec "$DEV_CONTAINER" psql -U "$u" -d "$d" -At \
    -c "select count(*) || '|' || coalesce(max(created_at)::text,'') from pollen_measurements" 2>/dev/null \
    || echo "unavailable"
}

count_non_race_errors() { # $1=app log -> duplicate key 由来ではない ERROR イベントの数
  LC_ALL=C awk '
    function flush() { if (ev != "" && lvl == "ERROR" && ev !~ /duplicate key value violates/) n++ }
    /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T/ { flush(); ev = $0; lvl = $2; next }
    { ev = ev "\n" $0 }
    END { flush(); print n + 0 }
  ' "$1"
}

gen_csv() { # last_value prior_peak("-"=なし) | no-data
  local last="$1" peak="$2"
  echo "citycode,date,pollen" > "$CSV_FILE"
  if [ "$last" = "no-data" ]; then return; fi
  local h v today
  today="$(TZ=JST-9 date +%F)"   # アプリは「今日のデータ」だけを判定するので、日本時間の今日にする
  for h in $(seq 0 23); do
    v=0
    if [ "$peak" != "-" ] && [ "$h" -eq 12 ]; then v="$peak"; fi
    if [ "$h" -eq 23 ]; then v="$last"; fi
    printf '27123,%sT%02d:00:00+09:00,%s\n' "$today" "$h" "$v" >> "$CSV_FILE"
  done
}

test_psql() { docker exec "$DB_CONTAINER" psql -U e2e -d e2e -At -c "$1" 2>/dev/null; }

set_status() { # pollen_status discord_status : ダミーサーバーが返すHTTPステータスを切り替える
  echo "$1" > "$POLLEN_STATUS_FILE"
  echo "$2" > "$DISCORD_STATUS_FILE"
}

reset_run() { # DB・各ログを空にし、ステータスを正常(200/204)に戻す
  test_psql "drop schema public cascade; create schema public;" >/dev/null
  : > "$DISCORD_LOG"
  : > "$POLLEN_LOG"
  : > "$APP_LOG"
  set_status 200 204
}

launch_app() { # name -> 0=起動した / 1=起動失敗(record済み)
  local name="$1"
  (cd "$SRC" && exec env \
    SPRING_DATASOURCE_URL="jdbc:postgresql://localhost:$DB_PORT/e2e" \
    POSTGRES_DB=e2e POSTGRES_USER=e2e POSTGRES_PASSWORD=e2e \
    WEBHOOK_URL="http://127.0.0.1:$DISCORD_PORT/webhook" \
    POLLEN_API_BASE_URL="http://127.0.0.1:$POLLEN_PORT/pollen" \
    SERVER_PORT="$APP_PORT" \
    LOGGING_LEVEL_ORG_HIBERNATE_SQL=WARN LOGGING_LEVEL_ORG_HIBERNATE_ORM_JDBC_BIND=WARN \
    SPRING_JPA_SHOW_SQL=false \
    java -jar "$JAR" > "$APP_LOG" 2>&1) &
  APP_PID=$!

  local started=0 i
  for i in $(seq 1 60); do
    if grep -aq "Started PollenNotifyApplication" "$APP_LOG"; then started=1; break; fi
    if ! kill -0 "$APP_PID" 2>/dev/null; then break; fi
    sleep 1
  done
  if [ "$started" -ne 1 ]; then
    record "$name" "起動する" "起動失敗: $(grep -a -m1 -E 'APPLICATION FAILED|ERROR' "$APP_LOG" | cut -c1-60)" 1
    stop_app
    return 1
  fi
  return 0
}

# 失敗系シナリオ(課題J): 404 / 取得失敗 / Discord障害 での run() の振る舞いを確認する。
# ログ文言(日本語)は端末の文字コードに依存するので、ASCII の印(citycode=…, 例外クラス名, ロガー名)で判定する。
run_failure_scenario() { # name pollen_status discord_status kind(not-found|ingest-fail|send-fail)
  local name="$1" pstatus="$2" dstatus="$3" kind="$4"
  # send-fail は「通知が必要な値(15)」を取り込めた状態で Discord だけを落とす。他は値は使われない
  if [ "$kind" = "send-fail" ]; then gen_csv 15 -; else gen_csv 0 -; fi
  reset_run
  set_status "$pstatus" "$dstatus"
  launch_app "$name" || return

  sleep "$RUN_SECONDS"
  local alive=1 reqs latest total valid fail sched_err cause_cls skipped escaped
  if kill -0 "$APP_PID" 2>/dev/null; then alive=0; fi   # 0=生きている
  reqs="$(grep -ac 'citycode=27123' "$POLLEN_LOG")"
  latest="$(test_psql "select pollen_count from pollen_measurements order by measured_at desc limit 1")"
  sched_err="$(grep -a ' ERROR ' "$APP_LOG" | grep -ac 'PollenNotificationScheduler')"       # run() 自身が出した error ログ
  cause_cls="$(grep -ac 'HttpServerErrorException' "$APP_LOG")"                                # 500 由来の例外がログに残っているか
  skipped="$(grep -a ' INFO ' "$APP_LOG" | grep -ac 'PollenNotificationScheduler.*citycode=27123, date=')"  # 404 を info で skip したログ
  escaped="$(grep -ac 'Unexpected error occurred in scheduled task' "$APP_LOG")"             # run() から例外が漏れた印(Spring)
  stop_app
  read -r total valid fail < <(python -I "$SCRIPT_DIR/fake_servers.py" summarize --discord-log "$DISCORD_LOG" | tr -d '\r')
  cp "$APP_LOG" "$WORK/_app_${name//[^A-Za-z0-9]/_}.log" 2>/dev/null
  cp "$DISCORD_LOG" "$WORK/_discord_${name//[^A-Za-z0-9]/_}.jsonl" 2>/dev/null

  local ok=0 exp_txt n
  for n in "$reqs" "$sched_err" "$cause_cls" "$skipped" "$escaped" "$total" "$valid" "$fail"; do
    if ! [[ "$n" =~ ^[0-9]+$ ]]; then ok=1; fi   # 読めない値は「確認できていない」→ 失敗
  done
  if [ "$ok" -eq 0 ]; then
    if [ "$alive" -ne 0 ] || [ "$reqs" -lt 1 ] || [ "$escaped" -ne 0 ]; then ok=1; fi
    case "$kind" in
      not-found)   # 正常扱い: 通知0件、error ログなし、info で skip、DBは空
        exp_txt="通知0件・errorログ0・infoでskip"
        if [ "$total" -ne 0 ] || [ "$sched_err" -ne 0 ] || [ "$skipped" -lt 1 ] || [ -n "$latest" ]; then ok=1; fi ;;
      ingest-fail) # 異常: 失敗通知のみ(全件【異常】)、error ログあり、花粉判定には進まない
        exp_txt="失敗通知のみ1件以上・errorログあり"
        if [ "$total" -lt 1 ] || [ "$fail" -ne "$total" ] || [ "$valid" -ne "$total" ] \
           || [ "$sched_err" -lt 1 ] || [ "$cause_cls" -lt 1 ] || [ -n "$latest" ]; then ok=1; fi ;;
      send-fail)   # 通知が500でも落ちない: 送信は試みる、errorログあり、例外は外へ漏れない、取り込みは成功
        exp_txt="アプリ生存・送信を試行・errorログあり・例外が漏れない"
        if [ "$total" -lt 1 ] || [ "$sched_err" -lt 1 ] || [ "$cause_cls" -lt 1 ] || [ "$latest" != "15" ]; then ok=1; fi ;;
    esac
  fi
  record "$name" "$exp_txt" "生存=$([ "$alive" -eq 0 ] && echo yes || echo no) Discord受信${total}件(うち【異常】${fail}) schedERROR=${sched_err} 500例外=${cause_cls} skip(info)=${skipped} 漏れ=${escaped} 最新値=${latest:-なし}" "$ok"
}

run_scenario() { # name last prior_peak expect(zero|some)
  local name="$1" last="$2" peak="$3" expect="$4"
  gen_csv "$last" "$peak"
  reset_run
  launch_app "$name" || return

  sleep "$RUN_SECONDS"
  local errs reqs latest total valid cause race_hits other_errs
  errs="$(grep -ac ' ERROR ' "$APP_LOG")"
  reqs="$(grep -ac 'citycode=27123' "$POLLEN_LOG")"
  latest="$(test_psql "select pollen_count from pollen_measurements order by measured_at desc limit 1")"
  stop_app
  read -r total valid _ < <(python -I "$SCRIPT_DIR/fake_servers.py" summarize --discord-log "$DISCORD_LOG" | tr -d '\r')
  cp "$APP_LOG" "$WORK/_app_${name//[^A-Za-z0-9]/_}.log" 2>/dev/null
  cp "$DISCORD_LOG" "$WORK/_discord_${name//[^A-Za-z0-9]/_}.jsonl" 2>/dev/null
  cause="$(grep -a -m1 'Caused by:' "$APP_LOG" | sed -E 's/^.*Caused by: //' | cut -c1-110)"

  local want_latest="$last"
  if [ "$last" = "no-data" ]; then want_latest=""; fi
  local ok=0 exp_txt
  # 数値として読めない値は「確認できていない」ので失敗にする(誤ってPASSさせない)
  local n
  for n in "$errs" "$reqs" "$total" "$valid"; do
    if ! [[ "$n" =~ ^[0-9]+$ ]]; then ok=1; fi
  done
  # 起動時 IngestRunner と Scheduler の同時取り込みによる unique 制約違反は、通知の合否とは分けて警告として報告する
  # ERROR を「ログ1イベント(タイムスタンプ行 + スタックトレース)」単位に分け、
  # duplicate key 由来でない ERROR だけを errs として残す(無関係な ERROR を巻き込んで無効化しない)
  race_hits="$(grep -ac 'duplicate key value violates unique constraint' "$APP_LOG")"
  other_errs="$(count_non_race_errors "$APP_LOG")"
  if [[ "$race_hits" =~ ^[0-9]+$ ]] && [ "$race_hits" -gt 0 ]; then
    WARNS+=("$name: 起動時の取り込み衝突(unique制約違反) ログ${race_hits}行 [IngestRunner と Scheduler の同時実行。衝突した回の Scheduler は判定・通知まで進まない]")
  fi
  errs="$other_errs"
  if [ "$ok" -eq 0 ]; then
    if [ "$errs" -ne 0 ]; then ok=1; fi
    if [ "$reqs" -lt 1 ]; then ok=1; fi
    if [ "$latest" != "$want_latest" ]; then ok=1; fi
    if [ "$expect" = "zero" ]; then
      if [ "$total" -ne 0 ]; then ok=1; fi
    else
      if [ "$total" -lt 1 ] || [ "$valid" -ne "$total" ]; then ok=1; fi
    fi
  fi
  if [ "$expect" = "zero" ]; then exp_txt="通知0件"; else exp_txt="通知1件以上(JSON/content非空)"; fi
  record "$name" "$exp_txt" "通知${total}件(valid ${valid}) 最新値=${latest:-なし} ERROR=${errs} 花粉API要求=${reqs}${cause:+ cause=[${cause}]}" "$ok"
}

# ------------------------------------------------------------------ 準備
log "作業コピー: $WORK"
mkdir -p "$WORK" "$SRC"
BEFORE_SRC="$(src_fingerprint)"
BEFORE_DEV="$(dev_db_fingerprint)"

(cd "$REPO" && tar --exclude=./build --exclude=./.gradle --exclude=./.git --exclude=./.idea \
  --exclude=./.env --exclude=./docs --exclude=./scripts -cf - .) | tar -xf - -C "$SRC"

# cron だけを数秒おきに差し替える(コピー側のみ)
SCHED="$SRC/src/main/java/com/fuku/pollen_notify/service/PollenNotificationScheduler.java"
python -I "$SCRIPT_DIR/patch_cron.py" "$SCHED" || { log "cron の差し替えに失敗"; exit 2; }

log "ビルド中(コピー側)..."
(cd "$SRC" && ./gradlew bootJar -x test -q > "$BUILD_LOG" 2>&1)
JAR="$(ls "$SRC"/build/libs/*.jar 2>/dev/null | grep -v plain | head -1)"
if [ -z "$JAR" ]; then
  log "ビルド失敗。$BUILD_LOG を確認"
  tail -20 "$BUILD_LOG"
  exit 2
fi

log "検証用DBを起動(port $DB_PORT)"
docker rm -f "$DB_CONTAINER" >/dev/null 2>&1
docker run -d --name "$DB_CONTAINER" -p "$DB_PORT:5432" \
  -e POSTGRES_DB=e2e -e POSTGRES_USER=e2e -e POSTGRES_PASSWORD=e2e postgres:16-alpine >/dev/null \
  || { log "DB起動失敗"; exit 2; }
for _ in $(seq 1 40); do
  if docker exec "$DB_CONTAINER" pg_isready -U e2e -d e2e >/dev/null 2>&1; then break; fi
  sleep 1
done

log "ダミーDiscord(:$DISCORD_PORT)・ダミー花粉API(:$POLLEN_PORT)を起動"
gen_csv 0 -
python -I "$SCRIPT_DIR/fake_servers.py" serve \
  --discord-port "$DISCORD_PORT" --pollen-port "$POLLEN_PORT" \
  --csv-file "$CSV_FILE" --discord-log "$DISCORD_LOG" --pollen-log "$POLLEN_LOG" \
  --discord-status-file "$DISCORD_STATUS_FILE" --pollen-status-file "$POLLEN_STATUS_FILE" > "$WORK/_fake.log" 2>&1 &
FAKE_PID=$!
for _ in $(seq 1 20); do
  if curl -s -o /dev/null "http://127.0.0.1:$POLLEN_PORT/"; then break; fi
  sleep 1
done

# 隔離の確認: コピー側に実Discordの記述が無いこと
REAL_REFS="$(grep -rIn 'discord.com' "$SRC" --exclude-dir=build --exclude-dir=.gradle 2>/dev/null | wc -l | tr -d ' ')"

# ------------------------------------------------------------------ シナリオ
#            名前                    最新値   過去の高値  期待
run_scenario "below-threshold(0)"     0        -          zero
run_scenario "below-threshold(9)"     9        -          zero
run_scenario "past-high-latest-low"   0        15         zero
run_scenario "at-threshold(10)"       10       -          some
run_scenario "over-threshold(15)"     15       -          some
run_scenario "no-data(header only)"   no-data  -          zero

# 失敗系(課題J)        名前                          花粉API  Discord  種別
run_failure_scenario "pollen-api-404(out-of-season)" 404      204      not-found
run_failure_scenario "pollen-api-500(ingest-fail)"   500      204      ingest-fail
run_failure_scenario "discord-500(send-fail)"        200      500      send-fail

# ------------------------------------------------------------------ 隔離の事後確認
AFTER_SRC="$(src_fingerprint)"
AFTER_DEV="$(dev_db_fingerprint)"

ok=1
if [ "$BEFORE_SRC" = "$AFTER_SRC" ]; then ok=0; fi
record "source-untouched" "src/scripts が実行前後で不変" "${BEFORE_SRC:0:8} -> ${AFTER_SRC:0:8}" "$ok"

ok=1
if [ "$BEFORE_DEV" != "unavailable" ] && [ "$BEFORE_DEV" = "$AFTER_DEV" ]; then ok=0; fi
record "dev-db-untouched" "開発DBの件数/最新created_at不変" "$BEFORE_DEV -> $AFTER_DEV" "$ok"

ok=1
if [ "$REAL_REFS" = "0" ]; then ok=0; fi
record "no-real-discord-in-copy" "コピー内の discord.com 記述0件" "${REAL_REFS}件" "$ok"

echo
printf '%-30s | %-30s | %s | %s\n' "シナリオ" "期待" "実測" "判定"
printf -- '-%.0s' $(seq 1 120)
echo
for r in "${RESULTS[@]}"; do echo "$r"; done
echo
if [ "${#WARNS[@]}" -gt 0 ]; then
  echo "[警告(通知の合否とは別に報告)]"
  for w in "${WARNS[@]}"; do echo "  - $w"; done
  echo
fi
if [ "$FAILS" -eq 0 ]; then
  log "全項目 PASS"
  exit 0
else
  log "FAIL: ${FAILS} 件"
  exit 1
fi
