#!/usr/bin/env bash
# pollen-notify 隔離e2e: 「指定した時刻に1回だけ動く」ことの確認 (課題I 4項目目)
#   作業ツリーをコピーし、コピー側の cron を「今から約1〜2分後の時刻」に差し替えて起動する。
#   時刻の前は通知0件、時刻に通知1件、時刻の後は増えないことを、待機して確かめる。
#   元のソース・開発用DB・実Discordには触れない。
#
# 使い方: bash scripts/e2e/run_cron_time.sh
# 限界: 本番の「毎朝7時」という文字列そのものではなく、同じ形式(秒 分 時 日 月 曜日)の別時刻で確かめる。

set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/../.." && pwd)"
WORK="$(mktemp -d)"
SRC="$WORK/src-copy"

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

FAKE_PID=""
APP_PID=""
FAILS=0
RESULTS=()

log() { printf '[e2e-cron] %s\n' "$*"; }
record() { # name expected actual ok(0=成功)
  local mark="PASS"
  if [ "$4" -ne 0 ]; then mark="FAIL"; FAILS=$((FAILS + 1)); fi
  RESULTS+=("$(printf '%-26s | %-34s | %s | %s' "$1" "$2" "$3" "$mark")")
}
listen_winpid() { netstat -ano 2>/dev/null | grep -E "[:.]$1[[:space:]].*LISTENING" | awk '{print $NF}' | head -1; }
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
  rm -rf "$WORK"
}
trap cleanup EXIT

src_fingerprint() { (cd "$REPO" && find src scripts -type f -print0 | sort -z | xargs -0 sha1sum | sha1sum | cut -d' ' -f1); }
dev_db_fingerprint() {
  local u d
  u="$(grep -E '^POSTGRES_USER=' "$REPO/.env" 2>/dev/null | cut -d= -f2 | tr -d '\r ')"
  d="$(grep -E '^POSTGRES_DB=' "$REPO/.env" 2>/dev/null | cut -d= -f2 | tr -d '\r ')"
  docker exec "$DEV_CONTAINER" psql -U "$u" -d "$d" -At \
    -c "select count(*) || '|' || coalesce(max(created_at)::text,'') from pollen_measurements" 2>/dev/null \
    || echo "unavailable"
}
discord_count() { if [ -f "$DISCORD_LOG" ]; then wc -l < "$DISCORD_LOG" | tr -d ' \r'; else echo 0; fi; }

# ------------------------------------------------------------------ 準備
mkdir -p "$SRC"
BEFORE_SRC="$(src_fingerprint)"
BEFORE_DEV="$(dev_db_fingerprint)"

(cd "$REPO" && tar --exclude=./build --exclude=./.gradle --exclude=./.git --exclude=./.idea \
  --exclude=./.env --exclude=./docs --exclude=./scripts -cf - .) | tar -xf - -C "$SRC"

# 本番cronの書式のまま「時刻」だけ差し替える: 起動に30秒前後かかるため、最低75秒先の次の分の0秒にする
NOW_EPOCH="$(date +%s)"
TARGET_EPOCH=$(( (NOW_EPOCH + 75) / 60 * 60 + 60 ))
if [ $(( TARGET_EPOCH - NOW_EPOCH )) -gt 150 ]; then TARGET_EPOCH=$(( TARGET_EPOCH - 60 )); fi
T_MIN="$(date -d "@$TARGET_EPOCH" +%-M)"
T_HOUR="$(date -d "@$TARGET_EPOCH" +%-H)"
CRON="0 $T_MIN $T_HOUR * * *"
TARGET_TXT="$(date -d "@$TARGET_EPOCH" +%H:%M:%S)"

SCHED="$SRC/src/main/java/com/fuku/pollen_notify/service/PollenNotificationScheduler.java"
python -I "$SCRIPT_DIR/patch_cron.py" "$SCHED" "$CRON" || { log "cron の差し替えに失敗"; exit 2; }

log "ビルド中(コピー側)..."
(cd "$SRC" && ./gradlew bootJar -x test -q > "$BUILD_LOG" 2>&1)
JAR="$(ls "$SRC"/build/libs/*.jar 2>/dev/null | grep -v plain | head -1)"
if [ -z "$JAR" ]; then log "ビルド失敗"; tail -20 "$BUILD_LOG"; exit 2; fi

# ビルドに時間がかかって目標時刻が近すぎる/過ぎた場合は撮り直す
if [ $(( TARGET_EPOCH - $(date +%s) )) -lt 50 ]; then
  log "ビルドに時間がかかり目標時刻が近すぎます。もう一度実行してください"; exit 2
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

# しきい値(10)を超える値(15)を返すダミー花粉API。通知が出るかどうかが「時刻」だけで決まる状態にする
echo "citycode,date,pollen" > "$CSV_FILE"
for h in $(seq 0 23); do
  v=0; if [ "$h" -eq 23 ]; then v=15; fi
  printf '27123,2026-03-01T%02d:00:00+09:00,%s\n' "$h" "$v" >> "$CSV_FILE"
done
: > "$DISCORD_LOG"; : > "$POLLEN_LOG"
python -I "$SCRIPT_DIR/fake_servers.py" serve \
  --discord-port "$DISCORD_PORT" --pollen-port "$POLLEN_PORT" \
  --csv-file "$CSV_FILE" --discord-log "$DISCORD_LOG" --pollen-log "$POLLEN_LOG" > "$WORK/_fake.log" 2>&1 &
FAKE_PID=$!
for _ in $(seq 1 20); do
  if curl -s -o /dev/null "http://127.0.0.1:$POLLEN_PORT/"; then break; fi
  sleep 1
done
REAL_REFS="$(grep -rIn 'discord.com' "$SRC" --exclude-dir=build --exclude-dir=.gradle 2>/dev/null | wc -l | tr -d ' ')"

# ------------------------------------------------------------------ 起動して待機
(cd "$SRC" && exec env \
  SPRING_DATASOURCE_URL="jdbc:postgresql://localhost:$DB_PORT/e2e" \
  POSTGRES_DB=e2e POSTGRES_USER=e2e POSTGRES_PASSWORD=e2e \
  WEBHOOK_URL="http://127.0.0.1:$DISCORD_PORT/webhook" \
  POLLEN_API_BASE_URL="http://127.0.0.1:$POLLEN_PORT/pollen" \
  SERVER_PORT="$APP_PORT" \
  LOGGING_LEVEL_ORG_HIBERNATE_SQL=WARN LOGGING_LEVEL_ORG_HIBERNATE_ORM_JDBC_BIND=WARN SPRING_JPA_SHOW_SQL=false \
  java -jar "$JAR" > "$APP_LOG" 2>&1) &
APP_PID=$!

STARTED_EPOCH=0
for _ in $(seq 1 60); do
  if grep -aq "Started PollenNotifyApplication" "$APP_LOG"; then STARTED_EPOCH="$(date +%s)"; break; fi
  if ! kill -0 "$APP_PID" 2>/dev/null; then break; fi
  sleep 1
done
if [ "$STARTED_EPOCH" -eq 0 ]; then
  record "起動" "起動する" "起動失敗" 1
elif [ "$STARTED_EPOCH" -ge "$TARGET_EPOCH" ]; then
  record "起動" "目標時刻より前に起動完了" "起動が遅れ目標時刻を過ぎた。再実行してください" 1
else
  log "cron = \"$CRON\" (目標 $TARGET_TXT)。起動完了 $(( TARGET_EPOCH - STARTED_EPOCH )) 秒前。待機します"
  # 目標時刻の1秒前までの通知数 = 時刻前の通知
  while [ "$(date +%s)" -lt $(( TARGET_EPOCH - 1 )) ]; do sleep 1; done
  BEFORE_CNT="$(discord_count)"
  # 目標時刻の後、最大30秒まで通知の到着を待つ
  FIRST_EPOCH=0
  while [ "$(date +%s)" -lt $(( TARGET_EPOCH + 30 )) ]; do
    if [ "$(discord_count)" -ge 1 ] && [ "$FIRST_EPOCH" -eq 0 ]; then FIRST_EPOCH="$(date +%s)"; fi
    sleep 1
  done
  AFTER_CNT="$(discord_count)"
  # さらに70秒待ち、次の分になっても増えない(=1日1回で毎分は動かない)ことを見る
  sleep 70
  LATER_CNT="$(discord_count)"
  stop_app

  record "時刻前は通知しない" "目標 $TARGET_TXT の直前まで0件" "${BEFORE_CNT}件" "$([ "$BEFORE_CNT" = "0" ] && echo 0 || echo 1)"
  LAG=$(( FIRST_EPOCH - TARGET_EPOCH ))
  if [ "$FIRST_EPOCH" -gt 0 ] && [ "$LAG" -ge -1 ] && [ "$LAG" -le 10 ]; then ok=0; else ok=1; fi
  if [ "$FIRST_EPOCH" -gt 0 ]; then LAG_TXT="目標${LAG}秒"; else LAG_TXT="到着なし"; fi
  record "時刻に通知する" "目標+0〜10秒以内に初回到着" "初回到着 ${LAG_TXT} 30秒後の累計=${AFTER_CNT}件" "$ok"
  record "1回だけ動く" "時刻後30秒時点=1件 → +70秒後も1件" "${AFTER_CNT}件 → ${LATER_CNT}件" "$([ "$AFTER_CNT" = "1" ] && [ "$LATER_CNT" = "1" ] && echo 0 || echo 1)"
fi

AFTER_SRC="$(src_fingerprint)"; AFTER_DEV="$(dev_db_fingerprint)"
record "source-untouched" "src/scripts が実行前後で不変" "${BEFORE_SRC:0:8} -> ${AFTER_SRC:0:8}" "$([ "$BEFORE_SRC" = "$AFTER_SRC" ] && echo 0 || echo 1)"
record "dev-db-untouched" "開発DBの件数/最新created_at不変" "$BEFORE_DEV -> $AFTER_DEV" "$([ "$BEFORE_DEV" != "unavailable" ] && [ "$BEFORE_DEV" = "$AFTER_DEV" ] && echo 0 || echo 1)"
record "no-real-discord-in-copy" "コピー内の discord.com 記述0件" "${REAL_REFS}件" "$([ "$REAL_REFS" = "0" ] && echo 0 || echo 1)"

echo
printf '%-26s | %-34s | %s | %s\n' "シナリオ" "期待" "実測" "判定"
printf -- '-%.0s' $(seq 1 120); echo
for r in "${RESULTS[@]}"; do echo "$r"; done
echo
if [ "$FAILS" -eq 0 ]; then log "全項目 PASS"; exit 0; else log "FAIL: ${FAILS} 件"; exit 1; fi
