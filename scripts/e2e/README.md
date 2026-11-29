# scripts/e2e — 隔離e2e検証

作業ツリーを **別の場所へコピー** し、ダミーの Discord・花粉API と検証用DBだけに繋いで、
通知判定（課題H/I）のシナリオを自動実行します。

```
bash scripts/e2e/run.sh
```

## 触れないもの（実行のたびに不変を確認する）

| 対象 | 方法 |
|---|---|
| 元のソース（`src/` `scripts/`） | 実行前後のハッシュを比較 |
| 開発用DB（`localhost:5432`） | 実行前後の件数と最新 `created_at` を比較 |
| 実Discord | `WEBHOOK_URL` をダミー（`127.0.0.1:18080`）へ向け、コピー内に `discord.com` が無いことを確認 |

## シナリオ

| 名前 | 最新値 | 期待 |
|---|---|---|
| below-threshold(0) / (9) | 0 / 9 | 通知0件 |
| past-high-latest-low | 過去に15、最新0 | 通知0件（最新で判定する） |
| at-threshold(10) / over-threshold(15) | 10 / 15 | 通知1件以上、本文はJSONで `content` が非空 |
| no-data(header only) | ヘッダ行のみ | 例外なし・通知0件 |
| pollen-api-404(out-of-season) | 花粉APIが404 | 通知0件・Schedulerのerrorログ0・infoで「skip」ログ・DBは空 |
| pollen-api-500(ingest-fail) | 花粉APIが500 | 失敗通知(`【異常】`)のみ1件以上・errorログあり・DBは空(花粉判定に進まない) |
| discord-500(send-fail) | 取り込みは成功(最新値15)、Discordが500 | アプリ生存・送信を試行・errorログあり・例外が `run()` の外へ漏れない |

失敗系3つ(課題J)は、ダミーサーバーが返すHTTPステータスを `_pollen_status` / `_discord_status` ファイルで切り替えて作っています。
ログ文言(日本語)は端末の文字コードに依存するため、ASCII の印(`citycode=…`・例外クラス名・ロガー名・`Unexpected error occurred in scheduled task`)で判定しています。

## 前提と限界

- コピー側の cron だけを **3秒間隔** に差し替えています（本番の毎朝7時ではない）。
- 重複通知を防ぐ仕組みが無いので、10秒間に **複数件** 通知されます（件数は実行ごとに揺れる）。
- 実Discordが本文を受理するか／実花粉APIの応答／本番cronの発火／メッセージ文面は **検証対象外** です。
- 起動時に `IngestRunner` と `Scheduler` が同時に取り込み、unique制約違反が起きることがあります。
  通知の合否とは分けて「警告」に出します（`duplicate key` 由来以外の ERROR は FAIL になります）。

## 環境変数

| 名前 | 意味 |
|---|---|
| `E2E_WORKDIR` | コピー先。指定するとログ（`_app_*.log` `_discord_*.jsonl`）が残る |
| `E2E_KEEP=1` | コピー先を削除しない |
| `E2E_RUN_SECONDS` | 各シナリオの待ち秒数（既定 10） |

使うポート: 55432（検証DB）/ 18080（ダミーDiscord）/ 18081（ダミー花粉API）/ 18082（アプリ）
