# 動作確認の決まり

## コードを変えたら、隔離 e2e を Claude が実行して、表で報告する(2026-10-15 指示)
- ユーザーの手で起動させて、Discord やログを見させない(「このようなテストを私の手で行うのはタイムロス」)。
- `bash scripts/e2e/run.sh` を実行し、「シナリオ / 期待 / 実測」の表で報告する。
- e2e は、作業ツリーのコピー・ダミーの Discord・ダミーの花粉 API・検証用 DB(port 55432)だけを使う。**実 Discord・開発用 DB(5432)・元のソースには触れない**(3つとも、毎回の表に「不変」を確かめる行がある)。
- 終わったら、55432 / 18080 / 18081 / 18082 のポートが残っていないことを確かめる。
- 確かめていない範囲(実 Discord が受け取るか、実際の花粉 API、本番の時刻、メッセージの文面)は、毎回書く。
- 検証の判定は「真にならなければ FAIL」の向きで書く(`lessons.md`)。

## 単体テスト
- `./gradlew test --tests 'com.fuku.pollen_notify.service.*'` で動かす。引数なしの `./gradlew test` は、`@SpringBootTest` のテストも動いて DB が要る。

## 道具が入っていない PC
- Docker・Python・JDK が無い PC でも動くようにしてある。リポジトリ直下の `setup.cmd` が、管理者権限なしで持ち運び用を用意する(置き場所 `%LOCALAPPDATA%\pollen-notify\tools`)。
- Python は `bash scripts/python.sh <スクリプト>` で動かす(Microsoft Store の偽 python を避け、無ければ持ち運び用を使う)。
- 開発用 DB は `db-start.cmd` / `db-stop.cmd`(Docker があれば docker compose、無ければ持ち運び用 PostgreSQL)。
- e2e は、Docker が無ければ持ち運び用 PostgreSQL で検証用 DB を作る(`scripts/e2e/lib_db.sh`)。
- 「道具が見つからない」と出たら、まず `setup.cmd` を案内する。手順は `docs/guides/2026-12-19_別のPCで始める.html`。

## 画面の確認
- HTML を作ったら、ブラウザ(Playwright など)で表示を確かめる。
- その道具が使えない環境では、タグの閉じ忘れやリンク先の有無を機械的に確かめ、「表示は確かめていない」と報告する。
