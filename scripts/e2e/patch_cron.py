"""e2e 検証用: コピー側の @Scheduled の cron だけを数秒おきに差し替える。

元のソースには使わない（run.sh がコピーに対してだけ呼ぶ）。
指定箇所が見つからなければ非0で終了し、検証を止める（黙って未差し替えのまま進めない）。
"""
import io
import re
import sys

NEW_CRON = "0/3 * * * * *"


def main():
    path = sys.argv[1]
    new_cron = sys.argv[2] if len(sys.argv) > 2 else NEW_CRON  # 省略時は3秒間隔
    src = io.open(path, encoding="utf-8", newline="").read()
    patched, n = re.subn(
        r'(@Scheduled\(\s*cron\s*=\s*)(?:"[^"]*"|[A-Za-z_][\w.]*)',  # 文字列でも定数名でもよい
        lambda m: m.group(1) + '"' + new_cron + '"',
        src,
        count=1,
    )
    if n != 1:
        sys.exit("cron の指定箇所(@Scheduled(cron = \"...\"))が見つかりません")
    io.open(path, "w", encoding="utf-8", newline="").write(patched)
    print("cron を差し替え:", re.search(r"@Scheduled\([^)]*\)", patched).group(0))


if __name__ == "__main__":
    main()
