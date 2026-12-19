"""docs/index.html のダッシュボードを、docs/roadmap.md と docs/ 配下の資料から作り直す。

使い方(リポジトリのルートで):  bash scripts/python.sh scripts/docs/update_dashboard.py
  --check を付けると、index.html を書き換えずに、最新かどうかだけを確かめる(古ければ終了コード1)。

読むもの:
  - docs/roadmap.md … 課題(Phase ごとの表)、Claude 作業のチェックリスト、繰り越しの表
  - docs/{guides,references,design-decisions,plans}/*.html … 資料の一覧(日付はファイル名の先頭、題名は <title>)
書き換えるもの:
  - docs/index.html の <!-- DASHBOARD:START --> と <!-- DASHBOARD:END --> の間だけ(印が無ければ、冒頭の説明の直後に作る)
"""
import datetime
import html
import io
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DOCS = os.path.join(ROOT, "docs")
START, END = "<!-- DASHBOARD:START -->", "<!-- DASHBOARD:END -->"
CATEGORIES = [
    ("guides", "Guides", "実装手順", "guide"),
    ("references", "References", "リファレンス", "ref"),
    ("design-decisions", "Design Decisions", "設計判断", "design"),
    ("plans", "Plans", "プラン", "plan"),
]
STATUS_ORDER = ("完了", "進行中", "未着手")


def esc(text):
    return html.escape(text, quote=True)


def inline(text):
    """roadmap.md の `コード` を <code> にする(それ以外は文字としてそのまま出す)。"""
    return re.sub(r"`([^`]+)`", lambda m: "<code>" + m.group(1) + "</code>", esc(text))


def read(path):
    return io.open(path, encoding="utf-8", newline="").read()


# ------------------------------------------------------------------ roadmap.md
def split_row(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]


def expand_ids(cell):
    """「F〜I」は F,G,H,I の4課題として数える。それ以外は1課題。"""
    m = re.fullmatch(r"([A-Z])〜([A-Z])", cell)
    if m:
        return [chr(c) for c in range(ord(m.group(1)), ord(m.group(2)) + 1)]
    return [cell]


def parse_roadmap(text):
    phases, claude_todo, carry = [], [], []
    phase = None
    section = None
    for line in text.splitlines():
        h2 = re.match(r"##\s+(Phase\s*\d+)\s*[:：]\s*(.+)$", line)
        if h2:
            title, _, state = h2.group(2).partition("─")
            phase = {"name": h2.group(1).replace(" ", ""), "title": title.strip(), "state": state.strip(), "tasks": [], "rows": []}
            phases.append(phase)
            section = "tasks"
            continue
        h3 = re.match(r"###\s+(.+)$", line)
        if h3:
            section = "claude" if h3.group(1).startswith("Claude") else "carry" if h3.group(1).startswith("繰り越し") else None
            continue
        if line.startswith("## "):
            phase, section = None, None
            continue
        if phase and section == "tasks" and line.startswith("|") and not re.match(r"\|\s*-", line) and "課題" not in line.split("|")[1]:
            cells = split_row(line)
            if len(cells) < 4:
                continue
            ids, content, status, guide = cells[0], cells[1], cells[2], cells[3].strip("`")
            key = next((s for s in STATUS_ORDER if status.startswith(s)), "未着手")
            row = {"label": ids, "content": content, "status": key, "note": status[len(key):].strip(),
                   "guide": guide if guide.endswith(".html") else ""}
            phase["rows"].append(row)
            for tid in expand_ids(ids):  # 「F〜I」は4課題として数える
                phase["tasks"].append(dict(row, id=tid))
        elif section == "claude":
            m = re.match(r"-\s*\[( |x)\]\s*(.+)$", line)
            if m and m.group(1) == " ":
                claude_todo.append(m.group(2).strip())
        elif section == "carry" and line.startswith("|") and not re.match(r"\|\s*-", line):
            cells = split_row(line)
            if len(cells) >= 2 and cells[0] != "指摘":
                carry.append((cells[0], cells[1]))
    for p in phases:
        if not p["state"]:
            states = {t["status"] for t in p["tasks"]}
            p["state"] = "進行中" if "進行中" in states else ("完了" if states == {"完了"} else "未着手")
    return phases, claude_todo, carry


# ------------------------------------------------------------------ 資料の一覧
def scan_docs():
    docs = []
    for folder, label, _, badge in CATEGORIES:
        d = os.path.join(DOCS, folder)
        if not os.path.isdir(d):
            continue
        for name in sorted(os.listdir(d)):
            if not name.endswith(".html"):
                continue
            m = re.match(r"(\d{4}-\d{2}-\d{2})_", name)
            t = re.search(r"<title>(.*?)</title>", read(os.path.join(d, name)), re.S)
            docs.append({
                "folder": folder, "label": label, "badge": badge, "file": name,
                "date": m.group(1) if m else "",
                "title": html.unescape(t.group(1).strip()) if t else name,
            })
    return docs


# ------------------------------------------------------------------ HTML
CHIP = {"完了": "chip-done", "進行中": "chip-doing", "未着手": "chip-todo"}


def chip(status):
    return '<span class="chip %s">%s</span>' % (CHIP[status], esc(status))


def build(phases, claude_todo, carry, docs, today):
    tasks = [(p, t) for p in phases for t in p["tasks"]]
    n = {s: sum(1 for _, t in tasks if t["status"] == s) for s in STATUS_ORDER}
    total = len(tasks)
    pct = round(100 * n["完了"] / total) if total else 0

    current = next(((p, t) for p, t in tasks if t["status"] == "進行中"), None) or \
        next(((p, t) for p, t in tasks if t["status"] == "未着手"), None)
    out = ['<section id="dashboard" class="dash">', '<h2>📊 ダッシュボード <span class="dash-updated">更新 %s</span></h2>' % today,
           '<p class="dash-note">この表示は <code>docs/roadmap.md</code> と各フォルダの資料から自動で作っています'
           '（<code>bash scripts/python.sh scripts/docs/update_dashboard.py</code>）。</p>', '<div class="dash-grid">']

    # いまやること
    out.append('<div class="dash-card dash-now"><h3>いまやること</h3>')
    if current:
        p, t = current
        out.append('<p class="dash-big">%s 課題%s %s</p><p>%s</p>' % (esc(p["name"].replace("Phase", "Phase ")), esc(t["id"]), chip(t["status"]), inline(t["content"])))
        if t["guide"]:
            out.append('<p><a class="dash-link" href="%s">ガイドを開く →</a></p>' % esc(t["guide"]))
        else:
            out.append('<p class="dash-sub">ガイドは、前の課題の完了後に作ります。</p>')
    else:
        out.append('<p class="dash-big">すべての課題が完了しています</p>')
    out.append("</div>")

    # 課題の進捗
    out.append('<div class="dash-card"><h3>課題の進捗</h3>')
    out.append('<p class="dash-big">%d / %d 完了 <span class="dash-sub">(%d%%)</span></p>' % (n["完了"], total, pct))
    out.append('<div class="bar" role="progressbar" aria-valuemin="0" aria-valuemax="%d" aria-valuenow="%d" aria-label="課題の進捗">' % (total, n["完了"]))
    for s, cls in (("完了", "seg-done"), ("進行中", "seg-doing")):
        if total and n[s]:
            out.append('<span class="%s" style="width:%.1f%%"></span>' % (cls, 100 * n[s] / total))
    out.append("</div>")
    out.append('<p class="dash-sub">%s</p>' % " ／ ".join("%s %d" % (s, n[s]) for s in STATUS_ORDER))
    out.append("</div>")

    # ドキュメント
    out.append('<div class="dash-card"><h3>ドキュメント</h3><p class="dash-big">%d 件</p><ul class="docbars">' % len(docs))
    biggest = max([sum(1 for d in docs if d["folder"] == c[0]) for c in CATEGORIES] + [1])
    for folder, label, _, badge in CATEGORIES:
        k = sum(1 for d in docs if d["folder"] == folder)
        out.append('<li><span class="docbars-name">%s</span><span class="docbars-bar"><span class="badge-%s" style="width:%.1f%%"></span></span><span class="docbars-n">%d</span></li>'
                   % (esc(label), badge, 100 * k / biggest, k))
    out.append("</ul></div>")
    out.append("</div>")  # grid

    # フェーズ別
    out.append('<div class="dash-card"><h3>フェーズ別の課題</h3><div class="table-wrap"><table class="dash-table"><thead><tr><th class="col-phase">Phase</th><th class="col-id">課題</th><th>内容</th><th class="col-state">状態</th></tr></thead><tbody>')
    for p in phases:
        first = True
        for t in p["rows"]:
            head = ""
            if first:
                head = '<td rowspan="%d"><strong>%s</strong><br><span class="dash-sub">%s</span><br>%s</td>' % (
                    len(p["rows"]), esc(p["name"].replace("Phase", "Phase ")), esc(p["title"]), chip(p["state"]))
                first = False
            label = esc(t["label"])
            if t["guide"]:
                label = '<a href="%s">%s</a>' % (esc(t["guide"]), label)
            note = ' <span class="dash-sub">%s</span>' % esc(t["note"]) if t["note"] else ""
            out.append("<tr>%s<td>%s</td><td>%s</td><td>%s%s</td></tr>" % (head, label, inline(t["content"]), chip(t["status"]), note))
    out.append("</tbody></table></div></div>")

    # 最近の更新 / Claude 作業 と 繰り越し
    recent = sorted(docs, key=lambda d: (d["date"], d["file"]), reverse=True)[:6]
    out.append('<div class="dash-grid dash-grid2"><div class="dash-card"><h3>最近の資料</h3><ul class="recent">')
    for d in recent:
        out.append('<li><span class="doc-meta">%s</span> <span class="badge badge-%s">%s</span> <a href="%s/%s">%s</a></li>'
                   % (esc(d["date"]), d["badge"], esc(d["label"]), esc(d["folder"]), esc(d["file"]), esc(d["title"])))
    out.append("</ul></div>")
    out.append('<div class="dash-card"><h3>残っている作業</h3>')
    out.append('<p class="dash-sub">Claude の作業（<code>roadmap.md</code> の未チェック）</p>')
    out.append("<ul>%s</ul>" % "".join("<li>%s</li>" % inline(x) for x in claude_todo) if claude_todo else '<p class="dash-sub">なし</p>')
    out.append('<p class="dash-sub">繰り越し（該当する課題で扱う）：%d 件</p>' % len(carry))
    if carry:
        out.append("<ul>%s</ul>" % "".join("<li>%s <span class=\"dash-sub\">→ 課題%s</span></li>" % (inline(a), esc(b)) for a, b in carry))
    out.append("</div></div>")
    out.append("</section>")
    return "\n".join(out)


# ------------------------------------------------------------------ index.html への反映
def apply(index_text, block):
    nl = "\r\n" if "\r\n" in index_text else "\n"
    block = block.replace("\n", nl)
    if START in index_text and END in index_text:
        a, b = index_text.index(START), index_text.index(END) + len(END)
        return index_text[:a] + START + nl + block + nl + END + index_text[b:]
    marker = index_text.index('class="intro"')
    close = index_text.index("</div>", marker) + len("</div>")
    return index_text[:close] + nl + nl + START + nl + block + nl + END + index_text[close:]


def main():
    check = "--check" in sys.argv
    phases, claude_todo, carry = parse_roadmap(read(os.path.join(DOCS, "roadmap.md")))
    docs = scan_docs()
    index_path = os.path.join(DOCS, "index.html")
    old = read(index_path)
    today = datetime.date.today().isoformat()
    m = re.search(r'dash-updated">更新 (\d{4}-\d{2}-\d{2})', old)
    # 内容が変わらない限り、日付だけの差分で index.html を変えない
    for stamp in ([m.group(1)] if m else []) + [today]:
        new = apply(old, build(phases, claude_todo, carry, docs, stamp))
        if stamp == today or new == old:
            break
    if check:
        print("最新です" if new == old else "古いので、更新が必要です")
        sys.exit(0 if new == old else 1)
    if new != old:
        io.open(index_path, "w", encoding="utf-8", newline="").write(new)
    tasks = [t for p in phases for t in p["tasks"]]
    print("課題 %d 件(完了 %d / 進行中 %d / 未着手 %d)、資料 %d 件。%s" % (
        len(tasks), *(sum(1 for t in tasks if t["status"] == s) for s in STATUS_ORDER), len(docs),
        "index.html を更新しました" if new != old else "index.html は最新です"))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
