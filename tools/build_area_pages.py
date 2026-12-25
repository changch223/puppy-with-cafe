#!/usr/bin/env python3
"""エリア別の紹介ページ（areas/*.html）と sitemap.xml を data/cafes.json から作る。

使い方: python3 tools/build_area_pages.py [--check]
- エリアの分け方はアプリと同じ `Core/BroadArea.swift` の対応表を読む
- 載せるのは表示中の「犬OK／条件付き」だけ。文はデータの値をそのまま出し、推測を足さない（憲章 原則I）
- --check は、出力が今のデータと一致しているかだけを確かめる（書き込まない）
"""
import html
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE = "https://changch223.github.io/puppy-with-cafe/"
APP = "https://apps.apple.com/jp/app/id6834169250"
SLUGS = {
    "渋谷": "shibuya", "品川": "shinagawa", "蒲田": "kamata", "新宿": "shinjuku", "池袋": "ikebukuro",
    "銀座": "ginza", "浅草": "asakusa", "江戸川": "edogawa", "北千住": "kitasenju", "赤羽": "akabane",
    "石神井": "shakujii", "中野": "nakano", "三軒茶屋": "sangenjaya", "二子玉川": "futakotamagawa",
    "自由が丘": "jiyugaoka", "吉祥寺": "kichijoji", "調布": "chofu", "立川": "tachikawa",
    "東村山": "higashimurayama", "八王子": "hachioji", "高尾": "takao", "町田": "machida", "青梅": "ome",
}
CSS = """body{font-family:-apple-system,"Hiragino Sans",sans-serif;max-width:720px;margin:0 auto;padding:24px;line-height:1.7;color:#333}
h1{font-size:1.4em;border-bottom:3px solid #E8792B;padding-bottom:8px}h2{font-size:1.15em;color:#B4530F;margin-top:2em}
h3{font-size:1.02em;margin:0}.shop{border-top:1px solid #ddd;padding:12px 0}.shop p{margin:2px 0}.ans{font-weight:700;color:#23745A}
.sub{font-size:.88em;color:#666}.app{background:#23745A;color:#fff;display:inline-block;padding:10px 18px;border-radius:999px;text-decoration:none;font-weight:700}
footer{margin-top:3em;font-size:.85em;color:#777}
@media(prefers-color-scheme:dark){body{background:#1c1c1e;color:#eee}.shop{border-color:#444}.ans{color:#6fd0ae}.sub,footer{color:#aaa}a{color:#6cb4ff}h2{color:#f0a060}}"""
e = html.escape


def groups():
    src = (ROOT / "DokoWanCafe/DokoWanCafe/Core/BroadArea.swift").read_text()
    rows = re.findall(r'^\s*\("([^"]+)", "([^"]+)", \[(.+)\]\),$', src, re.M)
    return [(name, short, re.findall(r'"([^"]+)"', subs)) for name, short, subs in rows]


def seat(cafe):
    """席の答え。値が無いものは「条件を確認」にとどめる"""
    amenities = cafe.get("dog_amenities") or {}
    notes = []
    if amenities.get("indoor") is True:
        answer = "店内OK" + ("・テラスOK" if amenities.get("terrace") is True else "")
    elif amenities.get("terrace") is True:
        answer = "テラスOK"
        if amenities.get("indoor") is False:
            notes.append("店内は不可")
    else:
        return "条件を確認"
    if cafe["dog_policy_status"] == "conditional" or size_notes(cafe):
        notes.append("条件あり")
    return answer + (f"（{'・'.join(notes)}）" if notes else "")


SIZES = {"small": "小型犬まで", "medium": "中型犬まで"}


def size_notes(cafe):
    """犬の大きさの制限。データにあるものは必ず出す"""
    amenities = cafe.get("dog_amenities") or {}
    notes = [cafe["dog_size_limit"]] if cafe.get("dog_size_limit") else []
    for key, seat_name in (("size_max_indoor", "店内"), ("size_max_terrace", "テラス")):
        # 店の記載に同じことが書いてあれば繰り返さない
        if amenities.get(key) in SIZES and SIZES[amenities[key]] not in "／".join(notes):
            notes.append(f"{seat_name}は{SIZES[amenities[key]]}")
    if amenities.get("large_dogs") is False:
        notes.append("大型犬は不可")
    return notes


def page(title, description, path, body):
    return f"""<!DOCTYPE html>
<html lang="ja">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(title)}</title>
<meta name="description" content="{e(description)}">
<link rel="canonical" href="{BASE}{path}">
<meta name="apple-itunes-app" content="app-id=6834169250">
<meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(description)}">
<meta property="og:url" content="{BASE}{path}">
<meta property="og:image" content="{BASE}docs/screenshots/app_icon.png">
<style>{CSS}</style>
</head>
<body>
{body}
<footer><p>掲載情報は確認日の時点のものです。同伴の条件や営業時間は変わることがあります。来店前にお店の公式情報をご確認ください。</p>
<p><a href="{BASE}">Puppy With Cafe について</a> ／ <a href="{BASE}docs/support.html">誤りのご連絡・お問い合わせ</a> ／ <a href="{BASE}docs/privacy.html">プライバシーポリシー</a></p></footer>
</body>
</html>
"""


def shop(cafe):
    lines = [f'<div class="shop"><h3>{e(cafe["name"])}</h3>', f'<p class="ans">{seat(cafe)}</p>']
    if cafe.get("dog_policy_condition"):
        lines.append(f'<p>{e(cafe["dog_policy_condition"])}</p>')
    if size_notes(cafe):
        lines.append(f'<p>犬の条件: {e("／".join(size_notes(cafe)))}</p>')
    if cafe.get("address"):
        lines.append(f'<p class="sub">{e(cafe["address"])}</p>')
    if cafe.get("hours_text"):
        lines.append(f'<p class="sub">営業時間: {e(cafe["hours_text"])}</p>')
    source = next((s for s in cafe["sources"] if s["id"] == cafe.get("representative_source_id")), None)
    evidence = []
    if source and str(source.get("reference", "")).startswith("http"):
        evidence.append(f'<a href="{e(source["reference"])}" rel="nofollow noopener">確認した出典</a>')
    if cafe.get("last_verified"):
        evidence.append(f'確認日 {cafe["last_verified"]}')
    if cafe.get("has_conflict"):
        evidence.append("出典に食い違いあり")
    lines.append(f'<p class="sub">{" ／ ".join(evidence)}</p></div>')
    return "\n".join(lines)


def build():
    data = json.loads((ROOT / "data/cafes.json").read_text())
    shown = [c for c in data["cafes"] if not c["is_closed"] and c["dog_policy_status"] in ("allowed", "conditional")]
    table = groups()
    known = {s for _, _, subs in table for s in subs}
    missing = {c.get("sub_area") for c in shown} - known
    if len(table) != len(SLUGS) or missing:
        sys.exit(f"エリアの対応表を確認してください: {len(table)}件 / 表にない: {missing}")
    out, index, day = {}, [], data["generated_at"][:10]
    for name, short, subs in table:
        cafes = [c for c in shown if c.get("sub_area") in subs]
        if not cafes:
            continue
        path = f"areas/{SLUGS[short]}.html"
        indoor = sum((c.get("dog_amenities") or {}).get("indoor") is True for c in cafes)
        title = f"{name}で犬と入れるカフェ {len(cafes)}件 | Puppy With Cafe"
        description = f"{name}で犬の同伴を確認できたカフェ{len(cafes)}件（うち店内OK {indoor}件）。席と条件を、出典と確認日つきで掲載。"
        body = [f"<h1>{e(name)}で犬と入れるカフェ {len(cafes)}件</h1>",
                f"<p>うち、店内OKと確認できたお店は{indoor}件です。データの更新日: {day}</p>",
                f'<p><a class="app" href="{APP}">地図で探す（iPhone アプリ・無料）</a></p>']
        for sub in subs:
            rows = sorted((c for c in cafes if c["sub_area"] == sub),
                          key=lambda c: ((c.get("dog_amenities") or {}).get("indoor") is not True, c["name"]))
            if rows:
                body += [f"<h2>{e(sub)}（{len(rows)}件）</h2>", *map(shop, rows)]
        body.append(f'<p><a href="{BASE}areas/">ほかのエリアを見る</a></p>')
        out[path] = page(title, description, path, "\n".join(body))
        index.append(f'<li><a href="{SLUGS[short]}.html">{e(name)}</a>（{len(cafes)}件）</li>')
    out["areas/index.html"] = page(
        f"東京で犬と入れるカフェ {len(shown)}件をエリアから探す | Puppy With Cafe",
        f"東京都内で犬の同伴を確認できたカフェ{len(shown)}件をエリア別に。出典と確認日つき。", "areas/",
        f'<h1>東京で犬と入れるカフェをエリアから探す</h1>\n<p>{len(shown)}件を掲載しています。データの更新日: {day}</p>\n'
        f'<p><a class="app" href="{APP}">地図で探す（iPhone アプリ・無料）</a></p>\n<ul>\n' + "\n".join(index) + "\n</ul>")
    urls = ["", "areas/", *sorted(p for p in out if p != "areas/index.html"), "docs/support.html", "docs/privacy.html"]
    out["sitemap.xml"] = ('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
                          + "".join(f"<url><loc>{BASE}{u}</loc></url>\n" for u in urls) + "</urlset>\n")
    return out


def main():
    out = build()
    if "--check" in sys.argv:
        old = [p for p, text in out.items() if not (ROOT / p).exists() or (ROOT / p).read_text() != text]
        if old:
            sys.exit(f"古いページがあります（tools/build_area_pages.py を実行してください）: {old}")
        print(f"OK: {len(out)}ファイル")
        return
    (ROOT / "areas").mkdir(exist_ok=True)
    for path, text in out.items():
        (ROOT / path).write_text(text)
    print(f"{len(out)}ファイルを書きました")


if __name__ == "__main__":
    main()
