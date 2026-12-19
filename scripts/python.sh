#!/usr/bin/env bash
# 使える Python 3 で、引数のスクリプトを実行する。
#   PC に Python が無くても、setup.cmd が用意した持ち運び用の Python を使う。
#   例: bash scripts/python.sh scripts/docs/update_dashboard.py
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/tools.sh"
pn_find_python || exit 127
export PYTHONUTF8=1   # 画面に出す日本語を UTF-8 にそろえる
exec "${PN_PY[@]}" "$@"
