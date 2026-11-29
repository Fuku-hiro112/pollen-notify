"""e2e 検証用のダミーサーバー群（標準ライブラリのみ）。

serve     : ダミーDiscord(POSTを記録し204を返す) と ダミー花粉API(CSVファイルを返す) を起動する
summarize : ダミーDiscordの記録を読み、件数と「JSONで content が空でない件数」を出す
"""
import argparse
import json
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def read_body(handler):
    """Content-Length 方式と Transfer-Encoding: chunked の両方を読む(実Discordも両方を受ける)。"""
    if "chunked" in handler.headers.get("Transfer-Encoding", "").lower():
        data = b""
        while True:
            size = int(handler.rfile.readline().strip().split(b";")[0] or b"0", 16)
            if size == 0:
                while handler.rfile.readline().strip():  # trailer を読み捨てる
                    pass
                return data
            data += handler.rfile.read(size)
            handler.rfile.read(2)  # チャンク末尾の CRLF
    length = int(handler.headers.get("Content-Length", 0))
    return handler.rfile.read(length)


def read_status(path, default):
    """ステータスコードをファイルから読む(リクエストごと)。無い/不正ならデフォルト。シナリオごとの切り替え用。"""
    if not path:
        return default
    try:
        with open(path, encoding="utf-8") as fh:
            return int(fh.read().strip())
    except (OSError, ValueError):
        return default


def make_discord_handler(log_path, status_file):
    class Handler(BaseHTTPRequestHandler):
        def do_POST(self):
            raw = read_body(self).decode("utf-8", errors="replace")
            record = {
                "path": self.path,
                "content_type": self.headers.get("Content-Type", ""),
                "body": raw,
            }
            with open(log_path, "a", encoding="utf-8") as fh:
                fh.write(json.dumps(record, ensure_ascii=False) + "\n")
            # 既定は実Discordの成功応答(204)。障害シナリオでは 500 などに切り替える
            self.send_response(read_status(status_file, 204))
            self.end_headers()

        def log_message(self, *args):
            pass

    return Handler


def make_pollen_handler(csv_path, log_path, status_file):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            with open(log_path, "a", encoding="utf-8") as fh:
                fh.write(self.path + "\n")
            status = read_status(status_file, 200)
            if status != 200:
                # 実APIの観測期間外(404)と同じ形のエラー本文。5xx 等でも本文は同じで足りる
                data = b'{"errors":[{"message":"data does not exist"}]}'
                self.send_response(status)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
                return
            with open(csv_path, "rb") as fh:
                data = fh.read()
            self.send_response(200)
            self.send_header("Content-Type", "text/csv; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, *args):
            pass

    return Handler


def serve(args):
    discord = ThreadingHTTPServer(
        ("127.0.0.1", args.discord_port), make_discord_handler(args.discord_log, args.discord_status_file))
    pollen = ThreadingHTTPServer(
        ("127.0.0.1", args.pollen_port), make_pollen_handler(args.csv_file, args.pollen_log, args.pollen_status_file))
    for srv in (discord, pollen):
        threading.Thread(target=srv.serve_forever, daemon=True).start()
    print("ready", flush=True)
    threading.Event().wait()


FAILURE_PREFIX = "【異常】"  # 失敗通知の先頭(PollenNotificationScheduler.FAILURE_MESSAGE)


def summarize(args):
    total = valid = failure = 0
    try:
        with open(args.discord_log, encoding="utf-8") as fh:
            for line in fh:
                if not line.strip():
                    continue
                total += 1
                rec = json.loads(line)
                try:
                    body = json.loads(rec["body"])
                except ValueError:
                    continue
                content = body.get("content") if isinstance(body, dict) else None
                if "json" in rec["content_type"] and isinstance(content, str) and content.strip():
                    valid += 1
                    if content.startswith(FAILURE_PREFIX):
                        failure += 1
    except FileNotFoundError:
        pass
    print(f"{total} {valid} {failure}")


def main():
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("serve")
    s.add_argument("--discord-port", type=int, required=True)
    s.add_argument("--pollen-port", type=int, required=True)
    s.add_argument("--csv-file", required=True)
    s.add_argument("--discord-log", required=True)
    s.add_argument("--pollen-log", required=True)
    s.add_argument("--discord-status-file", default="")  # 中身=返すステータス(既定204)
    s.add_argument("--pollen-status-file", default="")   # 中身=返すステータス(既定200)
    m = sub.add_parser("summarize")
    m.add_argument("--discord-log", required=True)
    args = p.parse_args()
    {"serve": serve, "summarize": summarize}[args.cmd](args)


if __name__ == "__main__":
    sys.exit(main())
