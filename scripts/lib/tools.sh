# shellcheck shell=bash
# 道具(Python / Java / PostgreSQL)の場所を決める共通の関数。source して使う。
#
#   PC に道具があればそれを使い、無ければ setup.cmd が用意した持ち運び用を使う。
#   持ち運び用の置き場所: $POLLEN_TOOLS_ROOT(既定は %LOCALAPPDATA%\pollen-notify\tools)
#     python/python.exe … Python 3(embeddable)
#     jdk/bin/java.exe  … JDK 21
#     pgsql/bin/        … PostgreSQL 16(Docker が無い PC 用)

if [ -z "${POLLEN_TOOLS_ROOT:-}" ] && [ -n "${LOCALAPPDATA:-}" ]; then
  POLLEN_TOOLS_ROOT="$(cygpath -u "$LOCALAPPDATA" 2>/dev/null || printf '%s' "$LOCALAPPDATA")/pollen-notify/tools"
fi
POLLEN_TOOLS_ROOT="${POLLEN_TOOLS_ROOT:-}"

PN_PY=()      # Python 3 を動かすコマンド(配列)
PN_JAVA=""    # java の実行ファイル
PN_PG_BIN=""  # PostgreSQL の bin フォルダ(持ち運び用)

# Python 3 を探して PN_PY に入れる。見つからなければ 1 を返す。
# Microsoft Store の偽 python(WindowsApps)は、実行するとストアが開くことがあるので使わない。
pn_find_python() {
  local c
  if command -v py >/dev/null 2>&1 && py -3 -c 'print(1)' >/dev/null 2>&1; then PN_PY=(py -3); return 0; fi
  while IFS= read -r c; do
    case "$c" in *WindowsApps*) continue ;; esac
    if "$c" -c 'import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)' >/dev/null 2>&1; then PN_PY=("$c"); return 0; fi
  done < <(type -ap python python3 2>/dev/null)
  c="$POLLEN_TOOLS_ROOT/python/python.exe"
  if [ -n "$POLLEN_TOOLS_ROOT" ] && [ -x "$c" ]; then PN_PY=("$c"); return 0; fi
  echo "Python 3 が見つかりません。リポジトリ直下の setup.cmd を実行してください(持ち運び用の Python を用意します)" >&2
  return 1
}

# java を探して PN_JAVA に入れる(JAVA_HOME → PATH → 持ち運び用 の順)。
pn_find_java() {
  if [ -n "${JAVA_HOME:-}" ] && [ -x "$(cygpath -u "$JAVA_HOME" 2>/dev/null || printf '%s' "$JAVA_HOME")/bin/java" ]; then
    PN_JAVA="$(cygpath -u "$JAVA_HOME" 2>/dev/null || printf '%s' "$JAVA_HOME")/bin/java"; return 0
  fi
  if command -v java >/dev/null 2>&1; then PN_JAVA="java"; return 0; fi
  if [ -n "$POLLEN_TOOLS_ROOT" ] && [ -x "$POLLEN_TOOLS_ROOT/jdk/bin/java.exe" ]; then PN_JAVA="$POLLEN_TOOLS_ROOT/jdk/bin/java.exe"; return 0; fi
  echo "Java が見つかりません。リポジトリ直下の setup.cmd を実行してください(持ち運び用の JDK 21 を用意します)" >&2
  return 1
}

# DB をどう用意するかを echo する: docker / local / none
#   E2E_DB_MODE=docker|local で指定もできる(動作確認用)。
pn_db_mode() {
  if [ -n "${E2E_DB_MODE:-}" ]; then echo "$E2E_DB_MODE"; return; fi
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then echo docker; return; fi
  if [ -n "$POLLEN_TOOLS_ROOT" ] && [ -x "$POLLEN_TOOLS_ROOT/pgsql/bin/pg_ctl.exe" ]; then echo local; return; fi
  echo none
}

# 持ち運び用 PostgreSQL の bin を PN_PG_BIN に入れる。
pn_find_pg() {
  if [ -n "$POLLEN_TOOLS_ROOT" ] && [ -x "$POLLEN_TOOLS_ROOT/pgsql/bin/pg_ctl.exe" ]; then PN_PG_BIN="$POLLEN_TOOLS_ROOT/pgsql/bin"; return 0; fi
  echo "PostgreSQL が見つかりません。Docker を起動するか、setup.cmd を実行してください" >&2
  return 1
}

# Windows のプログラムに渡すパス(C:\... 形式)に変える
pn_winpath() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }
