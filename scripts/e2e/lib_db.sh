# shellcheck shell=bash
# e2e の DB まわり(検証用 DB の起動・SQL・片付け、開発 DB の指紋)。run.sh と run_cron_time.sh が source する。
#
#   Docker が使える PC では、今までどおり Docker で検証用 DB を作る(DB_MODE=docker)。
#   Docker が無い PC では、setup.cmd が用意した持ち運び用 PostgreSQL を、作業フォルダの中に作って使う(DB_MODE=local)。
#   どちらでも、開発用 DB(port 5432)には読むだけで、書き込まない。
#
#   前提の変数: REPO WORK DB_PORT DB_CONTAINER DEV_CONTAINER

. "$(cd "$(dirname "${BASH_SOURCE[0]}")/../lib" && pwd)/tools.sh"

DB_MODE="$(pn_db_mode)"
E2E_PGDATA=""
DEV_DB_PORT=5432
DEV_SQL="select count(*) || '|' || coalesce(max(created_at)::text,'') from pollen_measurements"

# 使える DB の用意の仕方が無ければ、理由を出して 1 を返す
e2e_db_check() {
  case "$DB_MODE" in
    docker) return 0 ;;
    local) pn_find_pg ;;
    *) echo "DB を用意できません: Docker が動いておらず、持ち運び用の PostgreSQL もありません。リポジトリ直下の setup.cmd を実行してください" >&2
       return 1 ;;
  esac
}

# 検証用 DB(DB e2e / ユーザー e2e / パスワード e2e)を port DB_PORT で起動する
e2e_db_start() {
  if [ "$DB_MODE" = docker ]; then
    docker rm -f "$DB_CONTAINER" >/dev/null 2>&1
    docker run -d --name "$DB_CONTAINER" -p "$DB_PORT:5432" \
      -e POSTGRES_DB=e2e -e POSTGRES_USER=e2e -e POSTGRES_PASSWORD=e2e postgres:16-alpine >/dev/null || return 1
    for _ in $(seq 1 40); do
      if docker exec "$DB_CONTAINER" pg_isready -U e2e -d e2e >/dev/null 2>&1; then return 0; fi
      sleep 1
    done
    return 1
  fi
  E2E_PGDATA="$WORK/_pgdata"
  printf 'e2e' > "$WORK/_pgpw"
  "$PN_PG_BIN/initdb.exe" -D "$(pn_winpath "$E2E_PGDATA")" -U e2e --pwfile="$(pn_winpath "$WORK/_pgpw")" \
    -A scram-sha-256 -E UTF8 --no-locale > "$WORK/_initdb.log" 2>&1 || return 1
  "$PN_PG_BIN/pg_ctl.exe" -D "$(pn_winpath "$E2E_PGDATA")" -l "$(pn_winpath "$WORK/_pg.log")" \
    -o "-p $DB_PORT" -w -t 60 start > /dev/null 2>&1 || return 1
  PGPASSWORD=e2e "$PN_PG_BIN/createdb.exe" -h localhost -p "$DB_PORT" -U e2e e2e || return 1
}

# 検証用 DB に SQL を1つ流し、結果を「区切り | ・見出し無し」で出す
test_psql() {
  if [ "$DB_MODE" = docker ]; then
    docker exec "$DB_CONTAINER" psql -U e2e -d e2e -At -c "$1" 2>/dev/null
  else
    PGPASSWORD=e2e "$PN_PG_BIN/psql.exe" -h localhost -p "$DB_PORT" -U e2e -d e2e -At -c "$1" 2>/dev/null | tr -d '\r'
  fi
}

e2e_db_stop() {
  if [ "$DB_MODE" = docker ]; then
    docker rm -f "$DB_CONTAINER" >/dev/null 2>&1
  elif [ -n "$E2E_PGDATA" ] && [ -d "$E2E_PGDATA" ]; then
    "$PN_PG_BIN/pg_ctl.exe" -D "$(pn_winpath "$E2E_PGDATA")" stop -m immediate >/dev/null 2>&1
  fi
}

# 開発 DB の「件数|最新の created_at」。動いていなければ not-running(動いていない DB には触れようがない)
dev_db_fingerprint() {
  local u d p out=""
  u="$(grep -E '^POSTGRES_USER=' "$REPO/.env" 2>/dev/null | cut -d= -f2 | tr -d '\r ')"
  d="$(grep -E '^POSTGRES_DB=' "$REPO/.env" 2>/dev/null | cut -d= -f2 | tr -d '\r ')"
  p="$(grep -E '^POSTGRES_PASSWORD=' "$REPO/.env" 2>/dev/null | cut -d= -f2- | tr -d '\r')"
  if [ "$DB_MODE" = docker ]; then
    out="$(docker exec "$DEV_CONTAINER" psql -U "$u" -d "$d" -At -c "$DEV_SQL" 2>/dev/null)"
  elif [ -n "$PN_PG_BIN" ]; then
    out="$(PGPASSWORD="$p" "$PN_PG_BIN/psql.exe" -h localhost -p "$DEV_DB_PORT" -U "$u" -d "$d" -At -c "$DEV_SQL" 2>/dev/null | tr -d '\r')"
  fi
  echo "${out:-not-running}"
}

# dev-db-untouched の判定(0=PASS): 前後が同じなら PASS。動いていなかった(前後とも not-running)ときも PASS
dev_db_untouched_ok() { [ "$1" = "$2" ]; }
