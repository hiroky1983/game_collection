#!/bin/bash
# aso-daily.py の検証（#2231・#2238）。
#
# API は呼ばない（--no-fetch）。手書きの TSV を食わせて、日次の集計・重複排除（同じ日付が複数の
# インスタンスに入るので processingDate の新しい方だけを使う）・再実行で行が増えないこと・
# スプレッドシートに出す各タブの中身（--sheets-dump で TSV に出す）・GA4 の応答 JSON からの保存と取り直しの上書き・
# 取得失敗を週次まとめの先頭に出すこと・ASO（日次）の欠けの警告（3〜10 日前だけ）・ASC は GET 以外を使わないこと・
# キーワード順位（#2533。順位・圏外・取得失敗の 3 通り、語の間の待ち、「順位（日次）」タブと週次の 1 行）を確かめる。
#
# 使い方: bash Scripts/tests/test-aso-daily.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$SCRIPT_DIR/../aso-daily.py"
PY="${PYTHON:-python3}"
PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); echo "  ok   - $1"; }
ng() { FAIL=$((FAIL + 1)); echo "  NG   - $1"; }
expect_eq() { if [ "$2" = "$3" ]; then ok "$1"; else ng "$1 (期待: '$3' / 実際: '$2')"; fi; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
OUT="$TMP/out"
mkdir -p "$TMP/in/eng" "$TMP/in/dl"
# 既定では AdMob の画面取得 CSV を読まない（この Mac の本物の ~/asobiba-kpi/admob/history_ui_export.csv を
# 誤って拾ってテストが環境依存にならないよう、存在しないパスを既定にする。個別のテストで上書きする）
NOADMOB="$TMP/no-admob.csv"

T=$'\t'
EH="Date${T}App Name${T}App Apple Identifier${T}Event${T}Page Type${T}Source Type${T}Engagement Type${T}Device${T}Platform Version${T}Territory${T}Counts${T}Unique Counts"
DH="Date${T}App Name${T}App Apple Identifier${T}Download Type${T}App Version${T}Device${T}Platform Version${T}Source Type${T}Page Type${T}Pre-Order${T}Territory${T}Counts"
e() { echo "$1${T}あそびば${T}6781719499${T}$2${T}$3${T}$4${T}${T}iPhone${T}iOS 27.2${T}$5${T}$6${T}$7"; }
d() { echo "$1${T}あそびば${T}6781719499${T}$2${T}1.1.11${T}iPhone${T}iOS 27.2${T}$3${T}No page${T}${T}$4${T}$5"; }

# engagement: 2026-10-06 版に 10/04・10/05、2026-10-07 版に 10/05（数字が増えている）・10/06
{
  echo "$EH"
  e 2026-10-04 Impression "No page" "App Store search" JP 100 80
  e 2026-10-04 "Page view" "Product page" "App Store search" JP 10 8
  e 2026-10-05 Impression "No page" "App Store search" JP 999 999
  e 2026-10-05 "Page view" "Product page" "App Store search" JP 99 99
} >"$TMP/in/eng/2026-10-06.tsv"
{
  echo "$EH"
  e 2026-10-05 Impression "No page" "App Store search" JP 200 150
  e 2026-10-05 Impression "No page" "App Store browse" US 50 40
  e 2026-10-05 "Page view" "Product page" "App Store search" JP 20 15
  e 2026-10-05 "Page view" "Developer page" "App Store search" JP 7 7
  e 2026-10-05 Tap "Product page" "App Store search" JP 30 30
  e 2026-10-06 Impression "No page" "Web referrer" JP 300 250
  e 2026-10-06 "Page view" "Product page" "Web referrer" JP 30 25
} >"$TMP/in/eng/2026-10-07.tsv"
# downloads: 2026-10-06 版に 10/05 の一部、2026-10-07 版に 10/05（確定値）・10/06
{
  echo "$DH"
  d 2026-10-05 "First-time download" "App Store search" JP 1
} >"$TMP/in/dl/2026-10-06.tsv"
{
  echo "$DH"
  d 2026-10-05 "First-time download" "App Store search" JP 5
  d 2026-10-05 "First-time download" "App referrer" US 1
  d 2026-10-05 Redownload "App Store browse" JP 2
  d 2026-10-05 Auto-update "App Store search" JP 40
  d 2026-10-06 "First-time download" "Web referrer" JP 6
} >"$TMP/in/dl/2026-10-07.tsv"

# 既存の daily.csv に raw/ に無い日付（10/01）を置いておく。作り直しで消えないこと
mkdir -p "$OUT"
printf 'date,impr_total,pv_total,dl_first_total\n2026-10-01,1000,40,10\n' >"$OUT/daily.csv"

run() { "$PY" "$TARGET" --out-dir "$OUT" --admob-history "$NOADMOB" "$@"; }
# 列名で値を引く: col <date> <column>
col() {
  "$PY" - "$OUT/daily.csv" "$1" "$2" <<'PY'
import csv, sys
for r in csv.DictReader(open(sys.argv[1], encoding="utf-8")):
    if r["date"] == sys.argv[2]:
        print(r.get(sys.argv[3], "<no column>"))
PY
}

echo "== 1. 取り込みと日次の集計 =="
run --no-fetch --no-sheets --import-engagement-tsv "$TMP"/in/eng/*.tsv --import-downloads-tsv "$TMP"/in/dl/*.tsv >/dev/null 2>"$TMP/err" \
  && ok "取り込みが成功する" || { ng "取り込みが失敗した"; cat "$TMP/err"; }
expect_eq "raw/ に保存される（engagement 2 本）" "$(ls "$OUT/raw/engagement" | wc -l | tr -d ' ')" "2"
expect_eq "raw/ に保存される（downloads 2 本）" "$(ls "$OUT/raw/downloads" | wc -l | tr -d ' ')" "2"
expect_eq "行は日付ごとに 1 行（10/01・10/04・10/05・10/06）" "$(tail -n +2 "$OUT/daily.csv" | cut -d, -f1 | tr '\n' ' ')" "2026-10-01 2026-10-04 2026-10-05 2026-10-06 "
expect_eq "10/04 のインプレッション" "$(col 2026-10-04 impr_total)" "100"
expect_eq "10/05 は新しい版を使う（インプレッション合計 200+50）" "$(col 2026-10-05 impr_total)" "250"
expect_eq "10/05 ユニーク" "$(col 2026-10-05 impr_unique)" "190"
expect_eq "10/05 日本" "$(col 2026-10-05 impr_total_jp)" "200"
expect_eq "10/05 日本以外" "$(col 2026-10-05 impr_total_other)" "50"
expect_eq "10/05 流入元: 検索" "$(col 2026-10-05 impr_search)" "200"
expect_eq "10/05 流入元: ブラウズ" "$(col 2026-10-05 impr_browse)" "50"
expect_eq "10/05 閲覧はプロダクトページだけ" "$(col 2026-10-05 pv_total)" "20"
expect_eq "10/05 初回 DL は新しい版（5+1）" "$(col 2026-10-05 dl_first_total)" "6"
expect_eq "10/05 初回 DL 日本以外" "$(col 2026-10-05 dl_first_other)" "1"
expect_eq "10/05 初回 DL アプリ参照" "$(col 2026-10-05 dl_first_app)" "1"
expect_eq "10/05 再 DL（アップデートは数えない）" "$(col 2026-10-05 dl_redownload_total)" "2"
expect_eq "10/05 押される割合 20/250" "$(col 2026-10-05 press_rate_pct)" "8.0"
expect_eq "10/05 入れる割合 6/20" "$(col 2026-10-05 install_rate_pct)" "30.0"
expect_eq "10/05 使った版の記録" "$(col 2026-10-05 engagement_processing_date)/$(col 2026-10-05 downloads_processing_date)" "2026-10-07/2026-10-07"
expect_eq "10/06 流入元: Web 参照" "$(col 2026-10-06 impr_web)" "300"
expect_eq "10/04 は DL が無いので入れる割合は空" "$(col 2026-10-04 install_rate_pct)" ""
expect_eq "raw/ に無い既存の行（10/01）は残る" "$(col 2026-10-01 impr_total)" "1000"

echo "== 2. 再実行しても重複しない =="
cp "$OUT/daily.csv" "$TMP/before.csv"
run --no-fetch --no-sheets --import-engagement-tsv "$TMP"/in/eng/*.tsv >/dev/null 2>&1
run --no-fetch --no-sheets >/dev/null 2>&1
if cmp -s "$TMP/before.csv" "$OUT/daily.csv"; then ok "daily.csv が変わらない"; else ng "再実行で daily.csv が変わった"; diff "$TMP/before.csv" "$OUT/daily.csv"; fi

echo "== 3. スプレッドシートの中身（ASO・API は呼ばず TSV に出す） =="
DUMP="$TMP/dump"
run --no-fetch --today 2026-10-12 --sheets-dump "$DUMP" >/dev/null 2>"$TMP/err" && ok "タブの書き出しが成功する" || { ng "タブの書き出しが失敗した"; cat "$TMP/err"; }
for t in 週次まとめ "ASO（日次）" "GA4（日次）" "ゲーム別（日次）" "広告（日次）"; do
  [ -f "$DUMP/${t}.tsv" ] && ok "タブ「${t}」がある" || ng "タブ「${t}」が無い"
done
expect_eq "ASO（日次）は daily.csv の全行（見出し + 4 日）" "$(wc -l <"$DUMP/ASO（日次）.tsv" | tr -d ' ')" "5"
expect_eq "ASO（日次）の見出しは日本語" "$(head -1 "$DUMP/ASO（日次）.tsv" | cut -f1-2)" "日付${T}インプレッション"
expect_eq "ASO（日次）の 10/05 の行" "$(grep '^2026-10-05' "$DUMP/ASO（日次）.tsv" | cut -f1-2)" "2026-10-05${T}250"
W="$DUMP/週次まとめ.tsv"
# この入力は 10/2・10/3・10/7〜10/9 が欠けているので、行末には欠けの警告が続く（12 で確かめる）
grep -q '^最終更新: .*（ASC・GA4 とも取得成功）' "$W" && ok "先頭に最終更新" || { ng "先頭の行が違う"; head -2 "$W"; }
# 表は 47 行目から。月曜（10/12）の実行では 10/5〜10/11 が最新の週（終わった週）
expect_eq "表の見出し" "$(sed -n 47p "$W" | cut -f1-6)" "指標${T}基準（10/3〜10/11）${T}目安（会長）${T}10/5〜10/11${T}前週比${T}基準比"
# 10/5 週のインプレッション 1 日平均 (250+300)/2 = 275、前週 (1000+100)/2 = 550 → -50.0%、基準 (100+250+300)/3 = 216.67 → +26.9%
expect_eq "インプレッションの 1 日平均・前週比・基準比・目安" "$(grep '^インプレッション（合計）' "$W" | cut -f2-6)" "216.67${T}4000${T}275.0${T}-50.0%${T}+26.9%"
# 割合は期間合計の比で、比較は差（ポイント）: 10/5 週 (20+30)/(250+300) = 9.09%、前週 (40+10)/(1000+100) = 4.55%
expect_eq "押される割合は期間合計の比・差はポイント" "$(grep '^押される割合' "$W" | cut -f4-5)" "9.09${T}+4.5pt"
expect_eq "データのある日数（ASO）" "$(grep '^データのある日数（ASO）' "$W" | cut -f4)" "2"
run --no-fetch --today 2026-10-14 --sheets-dump "$DUMP" >/dev/null 2>&1
expect_eq "月曜以外は途中の週も出す" "$(sed -n 47p "$DUMP/週次まとめ.tsv" | cut -f4)" "10/12〜10/18（途中）"

echo "== 4. 週次コメントは投稿しない =="
if grep -nE "issue comment|gh_cmd|ASO_GH" "$TARGET"; then ng "Issue へのコメント投稿が残っている"; else ok "Issue へのコメント投稿が無い"; fi

echo "== 5. ASC は GET だけ =="
# ASC の API を呼ぶ部分（class Asc〜fetch）だけを見る。GA4・Sheets は POST/PUT を使う
ASC_SRC="$(awk '/^class Asc:/{f=1} /^# -+ GA4/{f=0} f' "$TARGET")"
[ -n "$ASC_SRC" ] && ok "ASC の部分を切り出せる" || ng "ASC の部分を切り出せない"
if grep -nE "method *=|\"(POST|PATCH|PUT|DELETE)\"" <<<"$ASC_SRC"; then ng "ASC で GET 以外のリクエストを組み立てている"; else ok "ASC は GET 以外のメソッド指定が無い"; fi
if grep -nE "print\(.*(url|token|_auth|make_jwt)" "$TARGET"; then ng "URL・トークンを出力している疑い"; else ok "URL・トークンを print しない"; fi

echo "== 6. GA4（#2238。runReport の応答 JSON を食わせる・API は呼ばない） =="
G1="$TMP/ga4-1" G2="$TMP/ga4-2" GBAD="$TMP/ga4-bad"
mkdir -p "$G1" "$G2" "$GBAD"
"$PY" - "$G1" "$G2" <<'PY'
import json, os, sys
def rep(dims, mets, rows):
    return {"dimensionHeaders": [{"name": d} for d in dims], "metricHeaders": [{"name": m} for m in mets],
            "rows": [{"dimensionValues": [{"value": v} for v in r[:len(dims)]],
                      "metricValues": [{"value": str(v)} for v in r[len(dims):]]} for r in rows],
            "rowCount": len(rows)}
EV = ["date", "eventName"]; EG = EV + ["customEvent:game_id"]; EM = ["eventCount", "totalUsers"]
AD = ["totalAdRevenue", "publisherAdImpressions", "publisherAdClicks"]
g1 = {
    # 前々週 10/5〜10/11 は 80 人、前週 10/12〜10/18 は 100〜106 人
    "active": rep(["date"], ["activeUsers"], [["202610%02d" % d, 80] for d in range(5, 12)]
                  + [["202610%02d" % d, 88 + d] for d in range(12, 19)]),
    "first_open": rep(["date"], ["eventCount"], [["20261012", 10]]),
    "events": rep(EV, EM, [["20261012", "game_start", 51, 20], ["20261012", "reward_ad", 4, 3],
                           ["20261012", "reward_request", 8, 5], ["20261012", "first_open", 9, 9]]),
    "events_by_game": rep(EG, EM, [["20261012", "game_start", "poker", 30, 10], ["20261012", "game_start", "anzan", 20, 8],
                                   ["20261012", "game_start", "(not set)", 5, 1], ["20261012", "game_start", "shogi", 1, 1],
                                   ["20261005", "game_start", "poker", 15, 5], ["20261012", "reward_ad", "poker", 4, 3]]),
    # 10/11 は AdMob リンク前で 0（データなし扱い）
    "ads": rep(["date"], AD, [["20261011", 0, 0, 0], ["20261012", 1.5, 1000, 3], ["20261013", "0.5", 500, 1]]),
    "ads_by_unit": rep(["date", "adFormat", "adUnitName"], AD, [["20261012", "Rewarded", "rescue", 1.5, 1000, 3]]),
}
# 2 回目: 10/12 の分だけが返り、数字が変わっている（anzan 20→25、shogi は消える、アクティブ 100→111）
def only_1012(r):
    return dict(r, rows=[x for x in r["rows"] if x["dimensionValues"][0]["value"] == "20261012"])
g2 = {k: only_1012(v) for k, v in g1.items()}
g2["active"] = rep(["date"], ["activeUsers"], [["20261012", 111]])
g2["events_by_game"] = only_1012(rep(EG, EM, [["20261012", "game_start", "poker", 30, 10],
                                              ["20261012", "game_start", "anzan", 25, 9],
                                              ["20261012", "reward_ad", "poker", 4, 3]]))
for d, g in ((sys.argv[1], g1), (sys.argv[2], g2)):
    for k, v in g.items():
        json.dump(v, open(os.path.join(d, k + ".json"), "w"))
PY
echo '{not json' >"$GBAD/active.json"
GOUT="$TMP/ga4out"
grun() { "$PY" "$TARGET" --out-dir "$OUT" --ga4-out-dir "$GOUT" --no-fetch --admob-history "$NOADMOB" "$@"; }
gcol() {  # gcol <date> <metric> [game_id] [ad_unit]
  "$PY" - "$GOUT/daily.csv" "$1" "$2" "${3:-}" "${4:-}" <<'PY'
import csv, sys
v = [r["value"] for r in csv.DictReader(open(sys.argv[1], encoding="utf-8"))
     if (r["date"], r["metric"], r["game_id"], r["ad_unit"]) == tuple(sys.argv[2:6])]
print(",".join(v) if v else "<none>")
PY
}
grun --no-sheets --ga4-from-json "$G1" >/dev/null 2>"$TMP/gerr" && ok "GA4 の取り込みが成功する" || { ng "GA4 の取り込みが失敗した"; cat "$TMP/gerr"; }
expect_eq "CSV の列" "$(head -1 "$GOUT/daily.csv" | tr -d '\r')" "date,metric,game_id,ad_unit,value"
expect_eq "アクティブユーザー（10/12）" "$(gcol 2026-10-12 active_users)" "100"
expect_eq "新規（first_open）" "$(gcol 2026-10-12 new_users)" "10"
expect_eq "game_start 全体の回数・人数" "$(gcol 2026-10-12 game_start_count)/$(gcol 2026-10-12 game_start_users)" "51/20"
expect_eq "game_start ゲーム別（anzan）" "$(gcol 2026-10-12 game_start_count anzan)/$(gcol 2026-10-12 game_start_users anzan)" "20/8"
expect_eq "game_id が (not set) の行はゲーム別に入れない" "$(grep -c 'not set' "$GOUT/daily.csv")" "0"
expect_eq "対象外のイベント（first_open）は events から拾わない" "$(gcol 2026-10-12 first_open_count)" "<none>"
expect_eq "reward_request・reward_ad（全体）" "$(gcol 2026-10-12 reward_request_count)/$(gcol 2026-10-12 reward_ad_count)" "8/4"
expect_eq "reward_ad（ゲーム別）" "$(gcol 2026-10-12 reward_ad_count poker)" "4"
expect_eq "広告収益（小数のまま）" "$(gcol 2026-10-12 ad_revenue)/$(gcol 2026-10-13 ad_revenue)" "1.5/0.5"
expect_eq "広告の表示回数・クリック" "$(gcol 2026-10-12 ad_impressions)/$(gcol 2026-10-12 ad_clicks)" "1000/3"
expect_eq "広告フォーマット/ユニット別" "$(gcol 2026-10-12 ad_revenue '' Rewarded/rescue)" "1.5"

grun --no-sheets --ga4-from-json "$G2" >/dev/null 2>&1
expect_eq "取り直した日は上書き（アクティブ 100→111）" "$(gcol 2026-10-12 active_users)" "111"
expect_eq "取り直した日は上書き（anzan 20→25）" "$(gcol 2026-10-12 game_start_count anzan)" "25"
expect_eq "取り直しで返らなくなった行は消える（shogi）" "$(gcol 2026-10-12 game_start_count shogi)" "<none>"
expect_eq "取り直していない日は残る（10/13）" "$(gcol 2026-10-13 active_users)" "101"
cp "$GOUT/daily.csv" "$TMP/ga4-before.csv"
grun --no-sheets --ga4-from-json "$G2" >/dev/null 2>&1
grun --no-sheets >/dev/null 2>&1
if cmp -s "$TMP/ga4-before.csv" "$GOUT/daily.csv"; then ok "再実行で GA4 の CSV が変わらない（重複しない）"; else ng "再実行で GA4 の CSV が変わった"; fi
expect_eq "(date, metric, game_id, ad_unit) が一意" "$(tail -n +2 "$GOUT/daily.csv" | cut -d, -f1-4 | sort | uniq -d | wc -l | tr -d ' ')" "0"

echo "== 7. スプレッドシートの中身（GA4） =="
GD="$TMP/gdump"
"$PY" "$TARGET" --out-dir "$OUT" --ga4-out-dir "$GOUT" --no-fetch --admob-history "$NOADMOB" --today 2026-10-19 --sheets-dump "$GD" >/dev/null 2>"$TMP/gerr" \
  && ok "GA4 込みのタブの書き出しが成功する" || { ng "GA4 込みのタブの書き出しが失敗した"; cat "$TMP/gerr"; }
row() { grep "^$2" "$GD/$1.tsv"; }
expect_eq "GA4（日次）10/12: アクティブ（App Store 版）" "$(row 'GA4（日次）' 2026-10-12 | cut -f2)" "111"
# 末尾に AdMob の画面取得（円）の列が 1 本付く（この区間は --admob-history を渡していないので空）
expect_eq "GA4（日次）10/12: 広告収益・表示回数・クリック" "$(row 'GA4（日次）' 2026-10-12 | awk -F'\t' '{print $(NF-3)"/"$(NF-2)"/"$(NF-1)}')" "1.5/1000/3"
expect_eq "GA4（日次）10/12: AdMob 画面の列は空（CSV を渡していない）" "$(row 'GA4（日次）' 2026-10-12 | awk -F'\t' '{print $NF}')" ""
expect_eq "ゲーム別（日次）: anzan の 10/12（ID・名前・開いた・人数・プレイ開始・人数）" "$(row 'ゲーム別（日次）' "2026-10-12${T}'anzan" | cut -f2-7)" "'anzan${T}ぱっと暗算${T}0${T}0${T}25${T}9"
# 広告（日次）は 取得元 列が増えた（日付・取得元・ユニット・推定収益円・収益USD・表示回数・クリック・eCPM円・1,000回あたりUSD・リクエスト・マッチ率・表示率）
expect_eq "広告（日次）: 10/12 GA4 全体（収益・表示・クリック・1,000 回あたり）" "$(row '広告（日次）' "2026-10-12${T}GA4${T}全体" | cut -f5-7,9)" "1.5${T}1000${T}3${T}1.5"
expect_eq "広告（日次）: GA4 ユニット別" "$(row '広告（日次）' "2026-10-12${T}GA4${T}Rewarded/rescue" | cut -f5)" "1.5"
expect_eq "広告（日次）: リンク前の 0 の日（10/11）は 1,000 回あたりを空に" "$(row '広告（日次）' "2026-10-11${T}GA4${T}全体" | cut -f9)" ""
GWS="$GD/週次まとめ.tsv"
expect_eq "表の最新の週は 10/12〜10/18" "$(sed -n 47p "$GWS" | cut -f4)" "10/12〜10/18"
# 前週 (111+101+102+103+104+105+106)/7 = 104.57、前々週 80 → +30.7%
expect_eq "アクティブユーザーの 1 日平均と前週比" "$(grep '^アクティブユーザー（App Store 版）' "$GWS" | cut -f4-5)" "104.57${T}+30.7%"
# 広告は表示回数 0 の日（10/11）を除く。10/12・10/13 の 2 日: 収益 (1.5+0.5)/2、表示 750、1,000 回あたり 2.0/1500*1000
expect_eq "広告収益の 1 日平均（0 の日を除く）" "$(grep '^広告収益 USD' "$GWS" | cut -f4)" "1.0"
expect_eq "広告の表示回数の 1 日平均" "$(grep '^広告の表示回数' "$GWS" | cut -f4)" "750.0"
expect_eq "1,000 回あたりの収益" "$(grep '^1,000 回あたりの収益' "$GWS" | cut -f4)" "1.33"
expect_eq "前々週は広告のデータなし（0 の日だけ）→ 空" "$(grep '^広告収益 USD' "$GWS" | cut -f7)" ""
expect_eq "新ゲームの推移（ぱっと暗算のプレイ開始）" "$(grep '^プレイ開始 ぱっと暗算' "$GWS" | cut -f4)" "25.0"

echo "== 8. 取得の失敗を黙らない =="
cp "$GOUT/daily.csv" "$TMP/ga4-keep.csv"
"$PY" "$TARGET" --out-dir "$OUT" --ga4-out-dir "$GOUT" --no-fetch --admob-history "$NOADMOB" --ga4-from-json "$GBAD" --today 2026-10-19 --sheets-dump "$GD" >"$TMP/glog" 2>&1
expect_eq "GA4 が失敗したら終了コード 1" "$?" "1"
grep -q 'エラー: GA4' "$TMP/glog" && ok "ログに GA4 のエラーが出る" || { ng "ログに GA4 のエラーが無い"; cat "$TMP/glog"; }
grep -q '^取得失敗: .* JST・GA4 — ' "$GWS" && ok "週次まとめの先頭に「取得失敗: 日時・どの取得か」" || { ng "取得失敗の行が無い"; head -3 "$GWS"; }
expect_eq "取得失敗は 1 行目" "$(head -1 "$GWS" | cut -c1-5)" "取得失敗:"
expect_eq "失敗しても保存済みの数字でタブを作る" "$(grep '^アクティブユーザー（App Store 版）' "$GWS" | cut -f4)" "104.57"
expect_eq "GA4 が失敗しても ASO のタブは作る" "$(wc -l <"$GD/ASO（日次）.tsv" | tr -d ' ')" "5"
if cmp -s "$TMP/ga4-keep.csv" "$GOUT/daily.csv"; then ok "失敗しても GA4 の CSV を消さない"; else ng "失敗で GA4 の CSV が変わった"; fi
if grep -nE "print\(.*(private_key|access_token|assertion|tok\b)|log\(.*(private_key|access_token|assertion|tok\b)" "$TARGET"; then ng "鍵・トークンを出力している疑い"; else ok "鍵・トークンを出力しない"; fi

echo "== 9. AdMob の画面取得（過去分）の組み込み（会長指示・#2238 追補） =="
# 10/11・10/12 は GA4 にもデータがある日。10/11 は GA4 側が表示回数 0（AdMob リンク前のダミー）なので、
# AdMob 画面の行が無いと「データなし」扱いだった → AdMob 画面があれば優先して使われることを確かめる。
# 2026-08-27 は GA4 側に無い日（AdMob 画面だけの日）で、GA4（日次）に行として出ること（日付の和集合）も見る。
ADMOB_CSV="$TMP/admob-history.csv"
{
  echo "date,est_revenue_jpy,ecpm_jpy,requests,match_rate_pct,matched_requests,show_rate_pct,impressions,clicks"
  echo "2026-08-27,2,92,25,100.00,25,96.00,24,0"
  echo "2026-10-11,20,60,600,85.00,510,91.00,5000,8"
  echo "2026-10-12,30,70,700,86.00,600,92.00,6000,9"
} >"$ADMOB_CSV"
AD="$TMP/admobdump"
"$PY" "$TARGET" --out-dir "$OUT" --ga4-out-dir "$GOUT" --no-fetch --admob-history "$ADMOB_CSV" --today 2026-10-19 --sheets-dump "$AD" >/dev/null 2>"$TMP/aerr" \
  && ok "AdMob 込みのタブの書き出しが成功する" || { ng "AdMob 込みのタブの書き出しが失敗した"; cat "$TMP/aerr"; }
arow() { grep "^$2" "$AD/$1.tsv"; }
expect_eq "広告（日次）: AdMob 画面の行（10/12・推定収益・表示・クリック・eCPM・リクエスト・マッチ率・表示率）" \
  "$(arow '広告（日次）' "2026-10-12${T}AdMob 画面${T}合計" | cut -f4,6-8,10-12)" "30${T}6000${T}9${T}70${T}700${T}86${T}92"
expect_eq "広告（日次）: 同じ日の GA4 の行は消えずに残る（10/12・取得元=GA4）" \
  "$(arow '広告（日次）' "2026-10-12${T}GA4${T}全体" | cut -f6)" "1000"
expect_eq "GA4（日次）: 末尾の AdMob 推定収益（円）列（10/12）" "$(arow 'GA4（日次）' 2026-10-12 | awk -F'\t' '{print $NF}')" "30"
expect_eq "GA4（日次）: GA4 に無い日も AdMob の日付で出る（8/27）" "$(grep -c '^2026-08-27' "$AD/GA4（日次）.tsv")" "1"
AWS="$AD/週次まとめ.tsv"
# 表示回数: 現週(10/12-10/18) は 10/12 が AdMob 画面(6000)優先・10/13 は GA4(500)のみ → (6000+500)/2 = 3250.0
expect_eq "広告の表示回数（AdMob 画面優先・現週）" "$(grep '^広告の表示回数' "$AWS" | cut -f4)" "3250.0"
# 基準(10/3-10/11): AdMob 画面が 10/11 にあるので、GA4 の 0 の日として除外されていた 10/11 が 5000 として入る
expect_eq "広告の表示回数（AdMob 画面優先・基準。GA4 の 0 の日を上書き）" "$(grep '^広告の表示回数' "$AWS" | cut -f2)" "5000.0"
expect_eq "AdMob 推定収益 円（過去分・現週。10/12 のみ）" "$(grep '^AdMob 推定収益 円' "$AWS" | cut -f4)" "30.0"
expect_eq "AdMob eCPM 円（過去分・基準。10/11 のみ）" "$(grep '^AdMob eCPM 円' "$AWS" | cut -f2)" "60.0"
# 広告収益 USD（GA4）行は AdMob の有無に関係なく GA4 のみの集計のまま（通貨が違うため混ぜない）
expect_eq "広告収益 USD（GA4）は AdMob と混ぜない（現週は変わらず 1.0）" "$(grep '^広告収益 USD' "$AWS" | cut -f4)" "1.0"

echo "== 10. 並べ替え・絞り込みができる表（addTable/updateTable の組み立て。API は呼ばない） =="
"$PY" - "$TARGET" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
ok, ng = 0, 0


def check(label, cond):
    global ok, ng
    if cond:
        ok += 1
        print("  ok   - %s" % label)
    else:
        ng += 1
        print("  NG   - %s" % label)


header = ["日付", "取得元", "広告フォーマット/ユニット", "収益 USD"]
spec_ads = {"date_idx": 0, "text_idxs": {1, 2}}
m.TABLE_COL_SPECS[m.TAB_ADS] = spec_ads

# 新規（表がまだ無い）: addTable で、日付は DATE・取得元とユニットは TEXT・それ以外は DOUBLE
req = m.table_requests(m.TAB_ADS, 999, header, 5, [])
check("表が無ければ addTable を返す", "addTable" in req)
t = req["addTable"]["table"]
check("tableId は固定（二重に作らないための鍵）", t["tableId"] == m.TABLE_IDS[m.TAB_ADS])
check("範囲は渡した行数（見出し込み）に従う", t["range"]["endRowIndex"] == 5 and t["range"]["startRowIndex"] == 0)
cols = {c["columnIndex"]: c["columnType"] for c in t["columnProperties"]}
check("日付列は DATE", cols[0] == "DATE")
check("取得元列は TEXT（数値型にしない）", cols[1] == "TEXT")
check("ユニット列は TEXT", cols[2] == "TEXT")
check("収益列は DOUBLE（数値型）", cols[3] == "DOUBLE")

# 既存（表が既にある）: updateTable で範囲だけ。列の型・見出しは触らない（ヘッダ文字列を壊さないため）
req2 = m.table_requests(m.TAB_ADS, 999, header, 5, [{"tableId": m.TABLE_IDS[m.TAB_ADS]}])
check("表が既にあれば updateTable を返す（addTable で二重に作らない）", "updateTable" in req2)
check("updateTable は range だけ書き換える", req2["updateTable"]["fields"] == "range")
check("updateTable に columnProperties を含めない（見出し文字列を上書きしない）",
      "columnProperties" not in req2["updateTable"]["table"])

# 行が増えた日（毎日の書き込み）: 範囲が追従して広がる
req3 = m.table_requests(m.TAB_ADS, 999, header, 12, [{"tableId": m.TABLE_IDS[m.TAB_ADS]}])
check("行が増えると範囲が広がる（5→12 行）", req3["updateTable"]["table"]["range"]["endRowIndex"] == 12)
# 行が減った日（CSV を作り直して行数が減る想定）: 範囲も追従して縮む
req4 = m.table_requests(m.TAB_ADS, 999, header, 3, [{"tableId": m.TABLE_IDS[m.TAB_ADS]}])
check("行が減ると範囲も縮む（12→3 行）", req4["updateTable"]["table"]["range"]["endRowIndex"] == 3)

check("並べ替え・絞り込みの対象は日次 7 タブと別ページ（週次）（週次まとめ・メモは対象外）",
      set(m.TABLE_IDS) == {m.TAB_ASO, m.TAB_GA4, m.TAB_GAMES, m.TAB_ADS, m.TAB_RANK, m.TAB_RANK_US, m.TAB_RETENTION,
                           m.TAB_CPP})
check("tableId はタブごとに別々（取り違えて二重に作らない）", len(set(m.TABLE_IDS.values())) == len(m.TABLE_IDS))

print("小計: %d 件成功 / %d 件失敗" % (ok, ng))
sys.exit(1 if ng else 0)
PY
if [ "$?" -eq 0 ]; then ok "table_requests のリクエスト組み立て（上の小計すべて成功）"; else ng "table_requests のリクエスト組み立てで失敗あり"; fi

echo "== 11. GA4 の広告収益の円換算と「その日の合計（円）」（会長要望 2026-10-16。レート API は file:// に差し替え） =="
# GA4 の広告: 10/12 全体 1.5 USD・1000 回（内訳 Rewarded/rescue 1.5 USD）、10/13 全体 0.5 USD・500 回、10/11 は 0（リンク前）
FX="$TMP/fx" FX2="$TMP/fx2" FXNONE="$TMP/fx-none"
mkdir -p "$FX" "$FX2" "$FXNONE"
echo '{"amount":1.0,"base":"USD","date":"2026-10-12","rates":{"JPY":150}}' >"$FX/2026-10-12.json"
FD="$TMP/fxdump"
frun() { "$PY" "$TARGET" --out-dir "$OUT" --ga4-out-dir "$GOUT" --no-fetch --today "${TODAY:-2026-10-19}" --sheets-dump "$FD" "$@"; }
frow() { grep "^$1" "$FD/広告（日次）.tsv"; }
fxcsv() { grep "^$1," "$GOUT/fx_usdjpy.csv" | tr -d '\r'; }

# a. 10/13 のレートが取れない（ファイルが無い = 接続失敗と同じ扱い）
frun --admob-history "$NOADMOB" --fx-api "file://$FX/{date}.json" >"$TMP/flog" 2>&1
expect_eq "レートが取れない日があっても終了コード 0（警告だけ）" "$?" "0"
grep -q '警告: USD/JPY レート（2026-10-13）を取得できませんでした' "$TMP/flog" && ok "取れなかった日をログに警告する" || { ng "警告が無い"; cat "$TMP/flog"; }
expect_eq "見出しの末尾に合計とレートの列（既存の列はずらさない）" "$(head -1 "$FD/広告（日次）.tsv" | cut -f4,13-14)" "推定収益（円）${T}その日の合計（円）${T}USD/JPY"
# 1.5 USD × 150 = 225 円、eCPM 円 = 225 / 1000 × 1000
expect_eq "10/12 GA4 全体: 推定収益（円）・eCPM（円）・合計・レート" "$(frow "2026-10-12${T}GA4${T}全体" | cut -f4,8,13,14)" "225.0${T}225.0${T}225.0${T}150.0"
expect_eq "10/12 GA4 内訳: 円は入るが合計は空欄" "$(frow "2026-10-12${T}GA4${T}Rewarded/rescue" | cut -f4,13,14)" "225.0${T}${T}150.0"
expect_eq "10/13 はレートが無い → 円・eCPM 円・合計・レートとも空欄（推測値を入れない）" "$(frow "2026-10-13${T}GA4${T}全体" | cut -f4,8,13,14)" "${T}${T}${T}"
expect_eq "10/11（表示回数 0・リンク前）は合計を入れない" "$(frow "2026-10-11${T}GA4${T}全体" | cut -f13)" ""
expect_eq "週合計（円）: レートが無い日を含む週は空欄（少なく見せない）" "$(grep '^広告収益 円の週合計' "$FD/週次まとめ.tsv" | cut -f4)" ""
expect_eq "取れたレートを保存する（日付・レート・基準日）" "$(fxcsv 2026-10-12)" "2026-10-12,150,2026-10-12"

# b. 10/13 は休日扱い（直近営業日 10/12 の値が返る）。今日から 3 日より前なのでそのまま確定
echo '{"amount":1.0,"base":"USD","date":"2026-10-12","rates":{"JPY":151}}' >"$FX/2026-10-13.json"
frun --admob-history "$NOADMOB" --fx-api "file://$FX/{date}.json" >"$TMP/flog" 2>&1
expect_eq "10/13 GA4 全体: 0.5 USD × 151（直近営業日の値）" "$(frow "2026-10-13${T}GA4${T}全体" | cut -f4,13,14)" "75.5${T}75.5${T}151.0"
expect_eq "週合計（円）: 225 + 75.5" "$(grep '^広告収益 円の週合計' "$FD/週次まとめ.tsv" | cut -f4)" "300.5"
expect_eq "前週はデータなし → 前週比は空" "$(grep '^広告収益 円の週合計' "$FD/週次まとめ.tsv" | cut -f5)" ""
grep -q '警告: USD/JPY' "$TMP/flog" && ng "取れたのに警告が出ている" || ok "全部取れたら警告を出さない"

# c. 保存済みのレートは取り直さない（取得先が全部失敗しても円は埋まる・警告も出ない）。--fx-api 無しの --no-fetch も保存分を使う
frun --admob-history "$NOADMOB" --fx-api "file://$FXNONE/{date}.json" >"$TMP/flog" 2>&1
expect_eq "保存済みのレートで埋まる（取得先が全滅でも）" "$(frow "2026-10-13${T}GA4${T}全体" | cut -f4)" "75.5"
grep -q '警告: USD/JPY' "$TMP/flog" && ng "保存済みなのに取りに行った" || ok "保存済みの日は取りに行かない"
frun --admob-history "$NOADMOB" >/dev/null 2>&1
expect_eq "--no-fetch（--fx-api 無し）でも保存済みのレートを使う" "$(frow "2026-10-12${T}GA4${T}全体" | cut -f4)" "225.0"

# d. 直近（3 日以内）で基準日が違う（= その日の値がまだ出ていなかった）レートは毎回取り直す
echo '{"amount":1.0,"base":"USD","date":"2026-10-13","rates":{"JPY":152}}' >"$FX2/2026-10-13.json"
cp "$FX/2026-10-12.json" "$FX2/"
TODAY=2026-10-14 frun --admob-history "$NOADMOB" --fx-api "file://$FX2/{date}.json" >/dev/null 2>&1
expect_eq "直近の仮のレートは取り直して置き換える" "$(fxcsv 2026-10-13)" "2026-10-13,152,2026-10-13"

# e. 同じ日に AdMob 画面と GA4 の両方がある日（10/12）は AdMob 画面を優先し、二重計上しない
frun --admob-history "$ADMOB_CSV" >/dev/null 2>&1
expect_eq "10/12 AdMob 画面の合計行に合計（円）" "$(frow "2026-10-12${T}AdMob 画面${T}合計" | cut -f4,13,14)" "30${T}30.0${T}"
expect_eq "10/12 GA4 全体は円は出すが合計は空欄（二重計上しない）" "$(frow "2026-10-12${T}GA4${T}全体" | cut -f4,13)" "225.0${T}"
expect_eq "AdMob 画面だけの日（8/27）も合計が入る" "$(frow "2026-08-27${T}AdMob 画面${T}合計" | cut -f13)" "2.0"
# 現週 = 10/12 AdMob 画面 30 + 10/13 GA4 0.5 × 152 = 76 → 106
expect_eq "週合計（円）は AdMob 画面優先で 1 日 1 回だけ数える" "$(grep '^広告収益 円の週合計' "$FD/週次まとめ.tsv" | cut -f4)" "106.0"
# 基準（10/3〜10/11 の 9 日）は 10/11 の AdMob 画面 20 円だけ → 1 日平均 × 7 = 140
expect_eq "週合計（円）の基準は 7 日換算" "$(grep '^広告収益 円の週合計' "$FD/週次まとめ.tsv" | cut -f2)" "140.0"

# f. 既存の表に列を足した日は、足した列にも型が付くよう列の定義を一緒に送る（それ以外の日は範囲だけ）
"$PY" - "$TARGET" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
h = m.ADS_HEADERS
old = [{"tableId": m.TABLE_IDS[m.TAB_ADS], "range": {"startColumnIndex": 0, "endColumnIndex": 12}}]
same = [{"tableId": m.TABLE_IDS[m.TAB_ADS], "range": {"startColumnIndex": 0, "endColumnIndex": len(h)}}]
r1 = m.table_requests(m.TAB_ADS, 1, h, 10, old)["updateTable"]
r2 = m.table_requests(m.TAB_ADS, 1, h, 10, same)["updateTable"]
cols = {c["columnIndex"]: (c["columnName"], c["columnType"]) for c in r1["table"].get("columnProperties", [])}
bad = []
if r1["fields"] != "range,columnProperties": bad.append("列が増えた日に列の定義を送らない")
if cols.get(12) != ("その日の合計（円）", "DOUBLE") or cols.get(13) != ("USD/JPY", "DOUBLE"): bad.append("足した列が DOUBLE でない")
if cols.get(1) != ("取得元", "TEXT") or cols.get(0) != ("日付", "DATE"): bad.append("既存の列の型が変わる")
if r2["fields"] != "range" or "columnProperties" in r2["table"]: bad.append("列が同じ日も列の定義を送っている")
print("; ".join(bad))
sys.exit(1 if bad else 0)
PY
if [ "$?" -eq 0 ]; then ok "列を足した日だけ updateTable に列の定義を付ける"; else ng "列を足した日の updateTable が違う"; fi

echo "== 12. ASO（日次）の欠けの警告（会長要望 2026-10-16。3〜10 日前の欠けだけ） =="
GAP="$TMP/gap" GAPD="$TMP/gapdump"
mkdir -p "$GAP"
# gap_csv <最初の日> <最後の日> [抜く日 ...] [<日>:e（DL 系だけ空）]
gap_csv() {
  "$PY" - "$GAP/daily.csv" "$@" <<'PY'
import datetime, sys
path, first, last, *skip = sys.argv[1:]
d, end = datetime.date.fromisoformat(first), datetime.date.fromisoformat(last)
with open(path, "w", encoding="utf-8") as f:
    f.write("date,impr_total,pv_total,dl_first_total\n")
    while d <= end:
        s = d.isoformat()
        if s + ":e" in skip:
            f.write("%s,100,5,\n" % s)
        elif s not in skip:
            f.write("%s,100,5,2\n" % s)
        d += datetime.timedelta(days=1)
PY
}
gap_run() { "$PY" "$TARGET" --out-dir "$GAP" --no-fetch --no-ga4 --admob-history "$NOADMOB" --today 2026-10-16 --sheets-dump "$GAPD" >"$TMP/gaplog" 2>&1; }
gap_top() { head -1 "$GAPD/週次まとめ.tsv"; }

gap_csv 2026-10-01 2026-10-15
gap_run
expect_eq "欠けが無ければ終了コード 0" "$?" "0"
grep -q '警告: ASO' "$TMP/gaplog" && ng "欠けが無いのに警告が出た" || ok "欠けが無ければ警告しない"
expect_eq "欠けが無ければ最終更新の行は従来どおり" "$(gap_top | sed 's/ [0-9: -]*JST/ <時刻>/')" "最終更新: <時刻>（ASC・GA4 とも取得成功）"

# 1・2 日前（10/15・10/14）が無いのはふつうの到着遅れ → 警告しない
gap_csv 2026-10-01 2026-10-13
gap_run
grep -q '警告: ASO' "$TMP/gaplog" && ng "2 日以内の欠けで警告が出た" || ok "2 日以内の欠け（到着遅れ）は警告しない"
gap_top | grep -q '警告' && ng "2 日以内の欠けで最終更新の行に警告が出た" || ok "2 日以内の欠けは最終更新の行にも出さない"

# 3 日前（10/13）が無い → 警告。行数は増やさず最終更新の行の末尾に足す・終了コードは 0 のまま
gap_csv 2026-10-01 2026-10-15 2026-10-13
gap_run
expect_eq "欠けがあっても終了コード 0（警告だけ）" "$?" "0"
grep -q '警告: ASO（日次）に欠けた日 2026-10-13。' "$TMP/gaplog" && ok "3 日前の欠けをログに警告する" || { ng "3 日前の欠けの警告がログに無い"; cat "$TMP/gaplog"; }
gap_top | grep -q '^最終更新: .*（ASC・GA4 とも取得成功）／警告: ASO（日次）に欠けた日 2026-10-13。' \
  && ok "最終更新の行に欠けの警告が出る" || { ng "最終更新の行に警告が無い"; gap_top; }
expect_eq "警告で週次まとめの表の位置（47 行目）は動かない" "$(sed -n 47p "$GAPD/週次まとめ.tsv" | cut -f1)" "指標"

# 10 日前（10/6）は対象・11 日前（10/5）は対象外（API に残っていないので補完も警告もしない）
gap_csv 2026-10-01 2026-10-15 2026-10-05 2026-10-06
gap_run
grep -q '欠けた日 2026-10-06。' "$TMP/gaplog" && ok "10 日前の欠けは警告する" || { ng "10 日前の欠けの警告が無い"; cat "$TMP/gaplog"; }
grep -q '2026-10-05' "$TMP/gaplog" && ng "11 日前の欠けまで警告している" || ok "10 日より前の欠けは対象外"
gap_csv 2026-10-01 2026-10-15 2026-10-05
gap_run
grep -q '警告: ASO' "$TMP/gaplog" && ng "11 日前だけの欠けで警告が出た" || ok "11 日前だけの欠けなら警告しない"

# 最新日が古い（10/12 で止まっている）→ 10/13 は 3 日前なので欠け。片方だけ空の日は種類を添える
gap_csv 2026-10-01 2026-10-12 2026-10-12:e
gap_run
grep -q '欠けた日 2026-10-12（DL 系のみ）・2026-10-13。' "$TMP/gaplog" && ok "最新日以降の欠け・片方だけの欠けも出す" || { ng "最新日以降・片方だけの欠けの警告が違う"; cat "$TMP/gaplog"; }

# daily.csv の最初の日より前（取得を始める前）は欠けと数えない
gap_csv 2026-10-10 2026-10-15
gap_run
grep -q '警告: ASO' "$TMP/gaplog" && ng "取得開始前の日を欠けと数えた" || ok "最初の日より前は欠けと数えない"

echo "== 13. キーワード順位（#2533。偽の Search API 応答で 順位・圏外・失敗 の 3 通り） =="
RK="$TMP/rank" RKAPI="$TMP/rankapi" RKD="$TMP/rankdump"
mkdir -p "$RKAPI"
printf '%s\n' '# コメントと空行は無視する' '' '麻雀' '囲碁' '将棋' '麻雀' >"$TMP/keywords.txt"
# 麻雀: 3 番目に 6781719499 → 3 位 / 囲碁: 出てこない → 圏外 / 将棋: 応答ファイルが無い → 取得失敗
echo '{"resultCount":3,"results":[{"trackId":1},{"trackId":2},{"trackId":6781719499}]}' >"$RKAPI/麻雀.json"
echo '{"resultCount":2,"results":[{"trackId":1},{"trackId":2}]}' >"$RKAPI/囲碁.json"
# rkrun <out-dir> [api-dir]（TODAY で日付を変える）
rkrun() {
  "$PY" "$TARGET" --out-dir "$1" --no-fetch --no-ga4 --admob-history "$NOADMOB" --keywords-file "$TMP/keywords.txt" \
    --rank-api "file://${2:-$RKAPI}/{term}.json" --rank-interval 0 --today "${TODAY:-2026-10-20}" --sheets-dump "$RKD" >"$TMP/rklog" 2>&1
}
rkrun "$RK"
expect_eq "1 語だけ失敗しても他の語は取れて終了コード 0" "$?" "0"
expect_eq "rank/daily.csv の見出し" "$(head -1 "$RK/rank/daily.csv" | tr -d '\r')" "date,term,rank,count"
expect_eq "順位は 1 始まり（3 番目 = 3 位）・結果件数も残す" "$(grep ',麻雀,' "$RK/rank/daily.csv" | tr -d '\r')" "2026-10-20,麻雀,3,3"
expect_eq "検索結果に無ければ圏外" "$(grep ',囲碁,' "$RK/rank/daily.csv" | tr -d '\r')" "2026-10-20,囲碁,圏外,2"
expect_eq "取得に失敗した語はその語だけ空欄" "$(grep ',将棋,' "$RK/rank/daily.csv" | tr -d '\r')" "2026-10-20,将棋,,"
expect_eq "一覧の重複は 1 語に畳む（3 語 + 見出し）" "$(wc -l <"$RK/rank/daily.csv" | tr -d ' ')" "4"
grep -q '警告: キーワード順位「将棋」を取得できませんでした' "$TMP/rklog" && ok "失敗した語をログに書く" || { ng "失敗した語がログに無い"; cat "$TMP/rklog"; }
grep -q 'エラー: キーワード順位' "$TMP/rklog" && ng "1 語の失敗を取得失敗として扱った" || ok "1 語の失敗では取得失敗にしない"

# 順位（日次）タブ: 行 = 日付、列 = 語。順位・圏外・空欄
expect_eq "順位（日次）の見出し" "$(head -1 "$RKD/順位（日次）.tsv")" "日付${T}麻雀${T}囲碁${T}将棋"
expect_eq "順位（日次）の行" "$(sed -n 2p "$RKD/順位（日次）.tsv")" "2026-10-20${T}3${T}圏外${T}"
expect_eq "週次まとめの 2 行目に 10 位以内・30 位以内の語の数" "$(sed -n 2p "$RKD/週次まとめ.tsv")" \
  "キーワード順位（2026-10-20・Search API の近似値）: 10 位以内 1 語／30 位以内 1 語（全 3 語・圏外 1 語・取得失敗 1 語）"
expect_eq "週次まとめの表の位置（47 行目）は動かない" "$(sed -n 47p "$RKD/週次まとめ.tsv" | cut -f1)" "指標"

# 翌日: 追記される。同じ日の再実行は行を増やさず、失敗で前の値を消さない
echo '{"resultCount":1,"results":[{"trackId":6781719499}]}' >"$RKAPI/囲碁.json"
TODAY=2026-10-21 rkrun "$RK"
expect_eq "翌日は追記される（6 行 + 見出し）" "$(wc -l <"$RK/rank/daily.csv" | tr -d ' ')" "7"
expect_eq "翌日の順位" "$(grep '2026-10-21,囲碁' "$RK/rank/daily.csv" | tr -d '\r')" "2026-10-21,囲碁,1,1"
mv "$RKAPI/麻雀.json" "$RKAPI/麻雀.json.bak"
TODAY=2026-10-21 rkrun "$RK"
expect_eq "同じ日の再実行で行は増えない" "$(wc -l <"$RK/rank/daily.csv" | tr -d ' ')" "7"
expect_eq "同じ日の再実行で失敗しても前に取れた値を消さない" "$(grep '2026-10-21,麻雀' "$RK/rank/daily.csv" | tr -d '\r')" "2026-10-21,麻雀,3,3"

# 一覧から外した語の過去の順位は右端の列に残る
printf '%s\n' '囲碁' >"$TMP/keywords.txt"
TODAY=2026-10-22 rkrun "$RK"
expect_eq "外した語は右端に残る" "$(head -1 "$RKD/順位（日次）.tsv")" "日付${T}囲碁${T}麻雀${T}将棋"

# 全語が失敗したら取得失敗として週次まとめの先頭に出す（終了コード 1）
printf '%s\n' '麻雀' '囲碁' >"$TMP/keywords.txt"
mkdir -p "$TMP/rankapi-empty"
rkrun "$TMP/rank-allfail" "$TMP/rankapi-empty"
expect_eq "全語が失敗したら終了コード 1" "$?" "1"
expect_eq "全語が失敗したら週次まとめの先頭に取得失敗を出す" "$(head -1 "$RKD/週次まとめ.tsv" | sed 's/: [0-9: -]*JST/: <時刻>/')" \
  "取得失敗: <時刻>・キーワード順位 — 全 2 語の取得に失敗しました"
# 語の一覧が読めない
"$PY" "$TARGET" --out-dir "$TMP/rank-nokw" --no-fetch --no-ga4 --admob-history "$NOADMOB" --keywords-file "$TMP/nothing.txt" \
  --rank-api "file://$RKAPI/{term}.json" --rank-interval 0 --today 2026-10-20 --sheets-dump "$RKD" >"$TMP/rklog" 2>&1
expect_eq "語の一覧が読めなければ終了コード 1" "$?" "1"

# --no-fetch だけなら API も origin/main も触らず、保存済みの数字から作り直す
"$PY" "$TARGET" --out-dir "$TMP/rank-nofetch" --no-fetch --no-ga4 --admob-history "$NOADMOB" --sheets-dump "$RKD" >"$TMP/rklog" 2>&1
expect_eq "--no-fetch では順位を取らない（rank/daily.csv を作らない）" "$([ -e "$TMP/rank-nofetch/rank/daily.csv" ] && echo あり || echo なし)" "なし"
expect_eq "順位が無ければ週次まとめに順位の行を出さない" "$(sed -n 2p "$RKD/週次まとめ.tsv" | grep -c '^1 日平均（')" "1"

# 語の間は 3 秒あける（既定）・URL は term / country=jp / entity=software / limit=200
"$PY" - "$TARGET" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
bad = []
if m.RANK_INTERVAL_SEC < 3: bad.append("既定の間隔が 3 秒未満")
for want in ("term={term}", "country=jp", "entity=software", "limit=200"):
    if want not in m.RANK_API: bad.append("URL に %s が無い" % want)
if m.APP_TRACK_ID != 6781719499: bad.append("trackId が違う")
sleeps = []
m.fetch_keyword_rank = lambda term, api=None: (1, 1)
m.fetch_keyword_ranks(["a", "b", "c"], "2026-10-20", sleep=sleeps.append)
if sleeps != [3, 3]: bad.append("語の間の待ちが違う: %r" % sleeps)
print("; ".join(bad))
sys.exit(1 if bad else 0)
PY
if [ "$?" -eq 0 ]; then ok "語の間を 3 秒あける・URL の条件が仕様どおり"; else ng "語の間隔または URL が仕様と違う"; fi

# 順位（日次）は表にする（語の列は TEXT。日付は DATE）
"$PY" - "$TARGET" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
r = m.table_requests(m.TAB_RANK, 7, ["日付", "麻雀", "囲碁"], 3, [])["addTable"]["table"]
types = [c["columnType"] for c in r["columnProperties"]]
sys.exit(0 if types == ["DATE", "TEXT", "TEXT"] and r["tableId"] == "tbl_rank_daily" else 1)
PY
if [ "$?" -eq 0 ]; then ok "順位（日次）を表にする（日付 DATE・語 TEXT）"; else ng "順位（日次）の表の定義が違う"; fi

echo "== 14. キーワード順位・US（#3249。日本と別のファイル・タブ。--rank-us-api だけなら日本の順位は取らない） =="
RU="$TMP/rank-us" RUAPI="$TMP/rankapi-us" RUD="$TMP/rankdump-us"
mkdir -p "$RUAPI"
printf '%s\n' '# US の語' 'solitaire' 'hearts' 'gomoku' >"$TMP/keywords-us.txt"
echo '{"resultCount":2,"results":[{"trackId":1},{"trackId":6781719499}]}' >"$RUAPI/solitaire.json"
echo '{"resultCount":1,"results":[{"trackId":1}]}' >"$RUAPI/hearts.json"
"$PY" "$TARGET" --out-dir "$RU" --no-fetch --no-ga4 --admob-history "$NOADMOB" --keywords-us-file "$TMP/keywords-us.txt" \
  --rank-us-api "file://$RUAPI/{term}.json" --rank-interval 0 --today 2026-11-03 --sheets-dump "$RUD" >"$TMP/rulog" 2>&1
expect_eq "US: 1 語だけ失敗しても終了コード 0" "$?" "0"
expect_eq "US: rank/daily_us.csv の見出しは日本と同じ" "$(head -1 "$RU/rank/daily_us.csv" | tr -d '\r')" "date,term,rank,count"
expect_eq "US: 順位" "$(grep ',solitaire,' "$RU/rank/daily_us.csv" | tr -d '\r')" "2026-11-03,solitaire,2,2"
expect_eq "US: 圏外" "$(grep ',hearts,' "$RU/rank/daily_us.csv" | tr -d '\r')" "2026-11-03,hearts,圏外,1"
expect_eq "US: 失敗は空欄" "$(grep ',gomoku,' "$RU/rank/daily_us.csv" | tr -d '\r')" "2026-11-03,gomoku,,"
expect_eq "US だけのときは日本の rank/daily.csv を作らない" "$([ -e "$RU/rank/daily.csv" ] && echo あり || echo なし)" "なし"
expect_eq "順位（日次・US）の見出し" "$(head -1 "$RUD/順位（日次・US）.tsv")" "日付${T}solitaire${T}hearts${T}gomoku"
expect_eq "順位（日次・US）の行" "$(sed -n 2p "$RUD/順位（日次・US）.tsv")" "2026-11-03${T}2${T}圏外${T}"
expect_eq "日本の順位（日次）は US の語を含まない" "$(head -1 "$RUD/順位（日次）.tsv")" "日付"
grep -q '警告: キーワード順位（US）「gomoku」' "$TMP/rulog" && ok "US の失敗した語をログに書く" || { ng "US の失敗した語がログに無い"; cat "$TMP/rulog"; }

# 日本の取得（rkrun と同じ --rank-api だけ）では US の順位を取らない
rkrun "$TMP/rank-jp-only"
expect_eq "日本だけのときは rank/daily_us.csv を作らない" "$([ -e "$TMP/rank-jp-only/rank/daily_us.csv" ] && echo あり || echo なし)" "なし"

# US の URL は country=us、429 は待って取り直す（日本は取り直さない）
"$PY" - "$TARGET" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
bad = []
for want in ("term={term}", "country=us", "entity=software", "limit=200"):
    if want not in m.RANK_API_US: bad.append("US の URL に %s が無い" % want)
if "country=jp" not in m.RANK_API: bad.append("日本の URL が変わった")
calls = {"n": 0}
def flaky(term, api=None):
    calls["n"] += 1
    if calls["n"] <= 2:
        raise m.RankError("HTTP 429", 429)
    return (5, 10)
m.fetch_keyword_rank = flaky
sleeps = []
r = m.fetch_keyword_ranks(["a"], "2026-11-03", sleep=sleeps.append, retry_429=3, retry_wait=60)
if r[0]["rank"] != 5 or sleeps != [60, 60]: bad.append("US の 429 の取り直しが違う: %r %r" % (r, sleeps))
calls["n"] = 0
sleeps = []
r = m.fetch_keyword_ranks(["a"], "2026-11-03", sleep=sleeps.append)
if r[0]["rank"] != "" or sleeps: bad.append("日本（既定）で 429 を取り直した: %r %r" % (r, sleeps))
m.fetch_keyword_rank = lambda term, api=None: (_ for _ in ()).throw(m.RankError("HTTP 429", 429))
sleeps = []
r = m.fetch_keyword_ranks(["a", "b"], "2026-11-03", sleep=sleeps.append, retry_429=2, retry_wait=60)
if [x["rank"] for x in r] != ["", ""] or sleeps != [60, 60, 3, 60, 60]: bad.append("429 が続いたときの扱いが違う: %r" % sleeps)
t = m.table_requests(m.TAB_RANK_US, 8, ["日付", "solitaire"], 2, [])["addTable"]["table"]
if t["tableId"] != "tbl_rank_daily_us" or [c["columnType"] for c in t["columnProperties"]] != ["DATE", "TEXT"]:
    bad.append("順位（日次・US）の表の定義が違う")
print("; ".join(bad))
sys.exit(1 if bad else 0)
PY
if [ "$?" -eq 0 ]; then ok "US: country=us・429 は待って取り直す（日本は取り直さない）・表の定義"; else ng "US の URL・429・表の定義が仕様と違う"; fi

echo "== 15. 戻る人（GA4 cohort。応答 JSON を食わせる・API は呼ばない） =="
RT="$TMP/ret" RTJ="$TMP/ret-json" RTJ2="$TMP/ret-json2" RTBAD="$TMP/ret-bad" RTD="$TMP/retdump"
mkdir -p "$RT/aso" "$RT/ga4" "$RTJ" "$RTJ2" "$RTBAD"
# 週の列を作るため GA4 の行を 1 つだけ置く（10/12 週から）
printf 'date,metric,game_id,ad_unit,value\n2026-10-12,active_users,,,1\n' >"$RT/ga4/daily.csv"
# 今日 = 11/11 → データのある最後の日 = 11/10。応答は 2 つに分かれ（cohort の分割取得）、行の順はばらばら。
# 戻った人が 0 の N は行が返らない（11/02 の N=7・11/08 の N=1）
"$PY" - "$RTJ/retention.json" "$RTJ2/retention.json" <<'PY'
import json, sys
def rep(rows):
    return {"dimensionHeaders": [{"name": "cohort"}, {"name": "cohortNthDay"}],
            "metricHeaders": [{"name": "cohortActiveUsers"}, {"name": "cohortTotalUsers"}],
            "rows": [{"dimensionValues": [{"value": c}, {"value": "%04d" % n}],
                      "metricValues": [{"value": str(a)}, {"value": str(t)}]} for c, n, a, t in rows],
            "rowCount": len(rows)}
a = rep([("2026-10-20", 1, 8, 20), ("2026-10-18", 0, 10, 10), ("2026-10-18", 1, 5, 10), ("2026-10-18", 7, 2, 10),
         ("2026-10-20", 0, 20, 20), ("2026-10-20", 7, 4, 20), ("2026-10-20", 3, 6, 20)])
b = rep([("2026-11-05", 1, 4, 10), ("2026-11-02", 0, 10, 10), ("2026-11-02", 1, 3, 10), ("2026-11-05", 0, 10, 10),
         ("2026-11-08", 0, 4, 4), ("2026-11-10", 0, 5, 5)])
json.dump([a, b], open(sys.argv[1], "w"))
# 2 回目（11/12）: 11/10 だけ取り直し（1 つの応答でも読める）。11/10 の翌日が来た
json.dump(rep([("2026-11-10", 0, 5, 5), ("2026-11-10", 1, 2, 5)]), open(sys.argv[2], "w"))
PY
echo '{not json' >"$RTBAD/retention.json"
rtrun() { "$PY" "$TARGET" --out-dir "$RT/aso" --ga4-out-dir "$RT/ga4" --no-fetch --admob-history "$NOADMOB" "$@"; }
rtrun --ga4-from-json "$RTJ" --today 2026-11-11 --sheets-dump "$RTD" >/dev/null 2>"$TMP/rterr" \
  && ok "戻る人の取り込みが成功する" || { ng "戻る人の取り込みが失敗した"; cat "$TMP/rterr"; }
expect_eq "retention.csv の列" "$(head -1 "$RT/ga4/retention.csv" | tr -d '\r')" "date,new_users,d1_users,d7_users"
expect_eq "retention.csv: 7 日後まで来た日" "$(grep '^2026-10-18,' "$RT/ga4/retention.csv" | tr -d '\r')" "2026-10-18,10,5,2"
expect_eq "retention.csv: 行が無い N は 0（11/02 の 7 日後 = 11/09 は来ている）" "$(grep '^2026-11-02,' "$RT/ga4/retention.csv" | tr -d '\r')" "2026-11-02,10,3,0"
expect_eq "retention.csv: 7 日後が来ていない日は空欄" "$(grep '^2026-11-05,' "$RT/ga4/retention.csv" | tr -d '\r')" "2026-11-05,10,4,"
expect_eq "retention.csv: 翌日が来ていて行が無い日は 0" "$(grep '^2026-11-08,' "$RT/ga4/retention.csv" | tr -d '\r')" "2026-11-08,4,0,"
expect_eq "retention.csv: 昨日入れた日は翌日も空欄" "$(grep '^2026-11-10,' "$RT/ga4/retention.csv" | tr -d '\r')" "2026-11-10,5,,"
RTT="$RTD/戻る人（日次）.tsv"
expect_eq "戻る人（日次）の見出し" "$(head -1 "$RTT")" "入れた日${T}新規数${T}翌日に戻った人数${T}翌日の割合（%）${T}7日後に戻った人数${T}7日後の割合（%）"
expect_eq "戻る人（日次）: 両方確定（人数と割合）" "$(grep '^2026-10-18' "$RTT")" "2026-10-18${T}10${T}5${T}50.0${T}2${T}20.0"
expect_eq "戻る人（日次）: 7 日後 0 人は 0（空欄ではない）" "$(grep '^2026-11-02' "$RTT")" "2026-11-02${T}10${T}3${T}30.0${T}0${T}0.0"
expect_eq "戻る人（日次）: 7 日後が未確定は空欄" "$(grep '^2026-11-05' "$RTT")" "2026-11-05${T}10${T}4${T}40.0${T}${T}"
expect_eq "戻る人（日次）: 翌日も未確定は空欄" "$(grep '^2026-11-10' "$RTT")" "2026-11-10${T}5${T}${T}${T}${T}"
expect_eq "戻る人（日次）は日付順・入れた日ごとに 1 行" "$(cut -f1 "$RTT" | tail -n +2 | tr '\n' ' ')" "2026-10-18 2026-10-20 2026-11-02 2026-11-05 2026-11-08 2026-11-10 "
RTW="$RTD/週次まとめ.tsv"
# 11/9 週（途中）の列 = 10/19〜11/15 に入れた日（10/20・11/02・11/05・11/08・11/10）。
# 翌日: (8+3+4+0)/(20+10+10+4) = 15/44 = 34.1%（11/10 は未確定で外す）。7 日後: (4+0)/(20+10) = 13.3%（11/05・11/08・11/10 は外す）
expect_eq "週次: 直近 4 週の重み付き合算（最新の週）" "$(grep '^翌日・7日後に戻る割合（直近4週）' "$RTW" | cut -f4)" "翌日 34.1%（15/44 人）・7日後 13.3%（4/30 人）"
# 11/2 週の列 = 10/12〜11/08（10/18・10/20・11/02・11/05・11/08）。翌日 20/54 = 37.0%、7 日後 (2+4+0)/(10+20+10) = 15.0%
expect_eq "週次: 前の週の列は 1 週ずらした 4 週" "$(grep '^翌日・7日後に戻る割合（直近4週）' "$RTW" | cut -f7)" "翌日 37.0%（20/54 人）・7日後 15.0%（6/40 人）"
expect_eq "週次: 戻る人の行は表の最後に 1 行（既存の行の後ろ）" "$(tail -1 "$RTW" | cut -f1)" "翌日・7日後に戻る割合（直近4週）"
expect_eq "週次: 基準・目安・前週比は空" "$(grep '^翌日・7日後に戻る割合' "$RTW" | cut -f2,3,5,6)" "${T}${T}${T}"
expect_eq "週次: 既存の最後の行（プレイした人数）はそのまま 1 つ前" "$(tail -2 "$RTW" | head -1 | cut -f1)" "プレイした人数 柵越えおじさん"
# いちばん古い週（10/12〜10/18）の列 = 9/21〜10/18 に入れた日（10/18 だけ）
expect_eq "週次: いちばん古い週はその 4 週にある日だけ" "$(grep '^翌日・7日後に戻る割合' "$RTW" | awk -F'\t' '{print $(NF-2)}')" "翌日 50.0%（5/10 人）・7日後 20.0%（2/10 人）"
"$PY" - "$TARGET" <<'PY'
import datetime, importlib.util, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
rows = [{"date": "2026-11-10", "new_users": "5", "d1_users": "", "d7_users": ""}]
D = datetime.date
v1 = m.retention_weekly_value(rows, D(2026, 9, 1), D(2026, 9, 28))  # 入れた日が無い
v2 = m.retention_weekly_value(rows, D(2026, 10, 19), D(2026, 11, 15))  # 翌日・7 日後とも未確定
sys.exit(0 if (v1, v2) == ("", "") else 1)
PY
if [ "$?" -eq 0 ]; then ok "週次: 入れた日が無い・全部未確定の週は空"; else ng "週次: 入れた日が無い・全部未確定の週が空にならない"; fi

# 2 回目: 取り直した日（11/10）だけ置き換わり、他の日は残る
rtrun --ga4-from-json "$RTJ2" --today 2026-11-12 --no-sheets >/dev/null 2>&1
expect_eq "取り直した日は上書き（11/10 の翌日が来た）" "$(grep '^2026-11-10,' "$RT/ga4/retention.csv" | tr -d '\r')" "2026-11-10,5,2,"
expect_eq "取り直していない日は残る" "$(grep -c '^2026-' "$RT/ga4/retention.csv")" "6"

# 失敗: 週次まとめの先頭に「取得失敗」、CSV は消さず、保存済みの数字でタブを作る
cp "$RT/ga4/retention.csv" "$TMP/ret-keep.csv"
rtrun --ga4-from-json "$RTBAD" --today 2026-11-12 --sheets-dump "$RTD" >"$TMP/rtlog" 2>&1
expect_eq "戻る人の取得が失敗したら終了コード 1" "$?" "1"
expect_eq "取得失敗は 1 行目（どの取得か = GA4（戻る人））" "$(head -1 "$RTW" | grep -c '^取得失敗: .* JST・GA4（戻る人） — ')" "1"
if cmp -s "$TMP/ret-keep.csv" "$RT/ga4/retention.csv"; then ok "失敗しても retention.csv を消さない"; else ng "失敗で retention.csv が変わった"; fi
expect_eq "失敗しても保存済みの数字でタブを作る" "$(grep '^2026-11-10' "$RTT" | cut -f3)" "2"
# --no-ga4 では取らない（保存済みからタブだけ作る）
"$PY" "$TARGET" --out-dir "$RT/aso" --ga4-out-dir "$RT/ga4" --no-fetch --no-ga4 --ga4-from-json "$RTBAD" --admob-history "$NOADMOB" --today 2026-11-12 --sheets-dump "$RTD" >/dev/null 2>&1
expect_eq "--no-ga4 では戻る人も取らない（失敗にならない）" "$?" "0"

# リクエストの組み立て: 入れた日ごと（firstSessionDate・DAILY・N=0〜7）・App Store 版の絞り込み・cohort 数で分割
"$PY" - "$TARGET" <<'PY'
import datetime, importlib.util, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
bad = []
qs = m.retention_queries(datetime.date(2026, 10, 1), datetime.date(2026, 11, 25))  # 56 日
if [len(q["cohortSpec"]["cohorts"]) for q in qs] != [28, 28]: bad.append("56 日が 28 個ずつに分かれていない")
q = qs[0]
c = q["cohortSpec"]["cohorts"][0]
if c != {"name": "2026-10-01", "dimension": "firstSessionDate", "dateRange": {"startDate": "2026-10-01", "endDate": "2026-10-01"}}:
    bad.append("cohort の定義が違う: %r" % c)
if qs[1]["cohortSpec"]["cohorts"][-1]["name"] != "2026-11-25": bad.append("最後の cohort が違う")
if q["cohortSpec"]["cohortsRange"] != {"granularity": "DAILY", "startOffset": 0, "endOffset": 7}: bad.append("cohortsRange が違う")
if [d["name"] for d in q["dimensions"]] != ["cohort", "cohortNthDay"]: bad.append("次元が違う")
if [x["name"] for x in q["metrics"]] != ["cohortActiveUsers", "cohortTotalUsers"]: bad.append("指標が違う")
if any(x.get("dimensionFilter") != m.APPSTORE_FILTER for x in qs): bad.append("App Store 版の絞り込みが無い")
if m.RETENTION_DAYS != 56: bad.append("期間が 8 週でない")
t = m.table_requests(m.TAB_RETENTION, 9, m.tab_retention([])[0], 1, [])["addTable"]["table"]
if t["tableId"] != "tbl_retention_daily" or [x["columnType"] for x in t["columnProperties"]] != ["DATE"] + ["DOUBLE"] * 5:
    bad.append("戻る人（日次）の表の定義が違う")
if m.TABS[:7] != [m.TAB_WEEKLY, m.TAB_ASO, m.TAB_GA4, m.TAB_GAMES, m.TAB_ADS, m.TAB_RANK, m.TAB_RANK_US] or m.TABS[7] != "戻る人（日次）":
    bad.append("既存のタブの並びが変わった、または新しいタブが末尾に無い")
print("; ".join(bad))
sys.exit(1 if bad else 0)
PY
if [ "$?" -eq 0 ]; then ok "cohort のリクエスト（DAILY・N=0〜7・絞り込み・28 個ずつ）・表の定義・タブの並び"; else ng "cohort のリクエスト・表の定義・タブの並びが仕様と違う"; fi

echo "== 16. 別ページ（ASC Detailed の週次。TSV を食わせる・API は呼ばない） =="
CP="$TMP/cpp" CPI="$TMP/cpp-in" CPD="$TMP/cpp-dump"
mkdir -p "$CPI/eng" "$CPI/dl"
# 実物と同じ列（Page Title・Source Info・Campaign 付き）
CEH="Date${T}App Name${T}App Apple Identifier${T}Event${T}Page Type${T}Page Title${T}Source Type${T}Source Info${T}Campaign${T}Engagement Type${T}Device${T}Platform Version${T}Territory${T}Counts${T}Unique Counts"
CDH="Date${T}App Name${T}App Apple Identifier${T}Download Type${T}App Version${T}Device${T}Platform Version${T}Source Type${T}Source Info${T}Campaign${T}Page Type${T}Page Title${T}Pre-Order${T}Territory${T}Counts"
ce() { echo "$1${T}あそびば${T}6781719499${T}$2${T}$3${T}$4${T}App Store search${T}${T}${T}${T}iPhone${T}iOS 27.2${T}$5${T}$6${T}$6"; }
cd_() { echo "$1${T}あそびば${T}6781719499${T}$2${T}1.1.17${T}iPhone${T}iOS 27.2${T}App Store search${T}${T}${T}$3${T}$4${T}${T}$5${T}$6"; }
# engagement: 2026-12-04 版に 11/23 週（古い値）、2026-12-11 版に 11/23 週（確定値）と 11/30 週
{
  echo "$CEH"
  ce 2026-11-23 Impression "No page" "No page" JP 9999
} >"$CPI/eng/2026-12-04.tsv"
{
  echo "$CEH"
  ce 2026-11-23 Impression "No page" "No page" JP 100
  ce 2026-11-23 Impression "No page" "No page" US 20
  ce 2026-11-23 "Page view" "Product page" "Default product page" JP 10
  ce 2026-11-23 "Page view" "Store sheet" "Default product page" JP 7
  ce 2026-11-23 Tap "Product page" "Default product page" JP 8
  ce 2026-11-23 Impression "In-app event" "ねこさがし 今日のランキング" JP 50
  ce 2026-11-23 Impression "No page" "将棋" JP 40
  ce 2026-11-23 "Page view" "Product page" "将棋" JP 6
  ce 2026-11-30 Impression "No page" "No page" JP 80
  ce 2026-11-30 Impression "No page" "麻雀" JP 30
  ce 2026-11-30 Impression "No page" "麻雀" JP "<5"
} >"$CPI/eng/2026-12-11.tsv"
{
  echo "$CDH"
  cd_ 2026-11-23 "First-time download" "Product page" "Default product page" JP 5
  cd_ 2026-11-23 "First-time download" "Product page" "Default product page" US 6
  cd_ 2026-11-23 "First-time download" "No page" "No page" JP 7
  cd_ 2026-11-23 Auto-update "Product page" "将棋" JP 9
  cd_ 2026-11-23 Redownload "Product page" "将棋" JP 5
  cd_ 2026-11-30 "First-time download" "Product page" "麻雀" JP 5
} >"$CPI/dl/2026-12-11.tsv"
cprun() { "$PY" "$TARGET" --out-dir "$CP/aso" --ga4-out-dir "$CP/ga4" --no-fetch --no-ga4 --admob-history "$NOADMOB" "$@"; }
cprun --today 2026-12-18 --sheets-dump "$CPD" --import-cpp-engagement-tsv "$CPI"/eng/*.tsv --import-cpp-downloads-tsv "$CPI"/dl/*.tsv >/dev/null 2>"$TMP/cperr" \
  && ok "別ページの取り込みが成功する" || { ng "別ページの取り込みが失敗した"; cat "$TMP/cperr"; }
expect_eq "raw/ の新しいディレクトリに保存（engagement 2 本・downloads 1 本）" \
  "$(ls "$CP/aso/raw/engagement_detailed_weekly" | wc -l | tr -d ' ')/$(ls "$CP/aso/raw/downloads_detailed_weekly" | wc -l | tr -d ' ')" "2/1"
expect_eq "既存の raw/engagement・raw/downloads には入れない" "$(ls "$CP/aso/raw")" "$(printf 'downloads_detailed_weekly\nengagement_detailed_weekly')"
CPT="$CPD/別ページ（週次）.tsv"
[ -f "$CPT" ] && ok "タブ「別ページ（週次）」がある" || ng "タブ「別ページ（週次）」が無い"
expect_eq "見出し" "$(head -1 "$CPT")" "週（月曜）${T}ページ${T}表示${T}閲覧${T}初回DL${T}閲覧率（%）${T}DL率（%）${T}表示（日本）${T}閲覧（日本）${T}初回DL（日本）"
# 標準ページ 11/23 週: 表示 100+20（新しい版。アプリ内イベントは除く）、閲覧 10（Store sheet・Tap は除く）、初回 DL 5+6
expect_eq "標準ページ（新しい版・全体と日本・率）" "$(grep "^2026-11-23${T}標準ページ" "$CPT" | cut -f1-10)" \
  "2026-11-23${T}標準ページ${T}120${T}10${T}11${T}8.3${T}110.0${T}100${T}10${T}5"
# 将棋: DL は更新・再 DL しかない → 初回 DL は行が無いので空欄（0 ではない）、DL 率も空欄
expect_eq "別ページ（将棋）: 初回 DL の行が無ければ空欄" "$(grep "^2026-11-23${T}将棋" "$CPT" | cut -f1-10)" \
  "2026-11-23${T}将棋${T}40${T}6${T}${T}15.0${T}${T}40${T}6${T}"
expect_eq "ページを開かずに DL は別の行（表示・閲覧は空欄）" "$(grep "^2026-11-23${T}（ページを開かずに DL）" "$CPT" | cut -f1-10)" \
  "2026-11-23${T}（ページを開かずに DL）${T}${T}${T}7${T}${T}${T}${T}${T}7"
# 新しい別ページ（名前を決め打ちしない）。伏せ字の値は数えない
expect_eq "データに現れた新しいページ（麻雀）がそのまま入る" "$(grep "^2026-11-30${T}麻雀" "$CPT" | cut -f1-10)" \
  "2026-11-30${T}麻雀${T}30${T}${T}5${T}${T}${T}30${T}${T}5"
expect_eq "並びは古い週が上・同じ週は 標準 → 別ページ → ページを開かずに DL" "$(tail -n +2 "$CPT" | cut -f1,2 | grep -v "^${T}" | tr '\t\n' ': ')" \
  "2026-11-23:標準ページ 2026-11-23:将棋 2026-11-23:（ページを開かずに DL） 2026-11-30:標準ページ 2026-11-30:麻雀 "
expect_eq "アプリ内イベントの名前はページとして出ない" "$(grep -c 'ねこさがし' "$CPT")" "0"
expect_eq "注記は表の右（1 列あけた 12 列目）" "$(sed -n 2p "$CPT" | cut -f11-12 | grep -c "^${T}注記: ")" "1"
grep -q '5件未満は Apple が伏せるため空欄' "$CPT" && ok "注記に「5件未満は Apple が伏せるため空欄」" || ng "伏せ字の注記が無い"
grep -q '0 件と全部伏せられた場合の区別はつかない' "$CPT" && ok "注記に 0 と区別できないこと" || ng "0 と区別できない注記が無い"
# 再実行しても同じ（取り込み済みは上書きしない）
cp "$CPT" "$TMP/cpp-before.tsv"
cprun --today 2026-12-18 --sheets-dump "$CPD" --import-cpp-engagement-tsv "$CPI"/eng/*.tsv >/dev/null 2>&1
if cmp -s "$TMP/cpp-before.tsv" "$CPT"; then ok "再実行で別ページのタブが変わらない"; else ng "再実行で別ページのタブが変わった"; fi
# データが無くても注記は出て、タブ・既存のタブの並びは変わらない
"$PY" - "$TARGET" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
bad = []
t = m.tab_cpp([])
if len(t[0]) != 10 or not t[1][11].startswith("注記"): bad.append("データが無いときの注記")
if m.TABS[:8] != [m.TAB_WEEKLY, m.TAB_ASO, m.TAB_GA4, m.TAB_GAMES, m.TAB_ADS, m.TAB_RANK, m.TAB_RANK_US, m.TAB_RETENTION] \
        or m.TABS[8] != "別ページ（週次）":
    bad.append("既存のタブの並びが変わった、または別ページが末尾に無い")
tb = m.table_requests(m.TAB_CPP, 9, t[0], len(t), [])["addTable"]["table"]
if tb["tableId"] != "tbl_cpp_weekly" or tb["range"]["endColumnIndex"] != 10 \
        or [x["columnType"] for x in tb["columnProperties"]] != ["DATE", "TEXT"] + ["DOUBLE"] * 8:
    bad.append("表の定義が違う（注記の列が表に入っている等）")
print("; ".join(bad))
sys.exit(1 if bad else 0)
PY
if [ "$?" -eq 0 ]; then ok "注記・タブの並び・表の定義（注記の列は表に入らない）"; else ng "注記・タブの並び・表の定義が仕様と違う"; fi

# 取得（偽の ASC）: r15-/r4- + REQUEST_ID を WEEKLY で一覧し、未保存のものだけ保存。レポートが無ければ作らずにエラー
"$PY" - "$TARGET" "$TMP/cpp-fetch" <<'PY'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
raw = sys.argv[2]
bad, calls = [], []
NAMES = {"r15-" + m.REQUEST_ID: "App Store Discovery and Engagement Detailed", "r4-" + m.REQUEST_ID: "App Downloads Detailed"}
class FakeAsc:
    def __init__(self, missing=None): self.missing = missing
    def get(self, path, params=None):
        calls.append((path, params))
        rid = path.rsplit("/", 1)[-1]
        if rid == self.missing: raise m.AscError("ASC API が HTTP 404 を返しました")
        return {"data": {"id": rid, "attributes": {"name": NAMES[rid]}}}
    def get_all(self, path, params=None):
        calls.append((path, params))
        if path.endswith("/instances"):
            return [{"id": path.split("/")[3] + "-i1", "attributes": {"processingDate": "2026-12-11"}}]
        return [{"attributes": {"url": "https://example.invalid/seg"}}]
m.download_segment = lambda url: b"Date\tCounts\n2026-11-30\t5\n"
m.log = lambda msg: None
os.makedirs(os.path.join(raw, "engagement_detailed_weekly"))
with open(os.path.join(raw, "engagement_detailed_weekly", "2026-12-11.tsv"), "w") as f: f.write("keep")
n = m.fetch_cpp(raw, FakeAsc())
if n != 1: bad.append("保存件数 %r（未保存の downloads 1 件だけのはず）" % n)
if open(os.path.join(raw, "engagement_detailed_weekly", "2026-12-11.tsv")).read() != "keep": bad.append("保存済みを上書きした")
if not os.path.exists(os.path.join(raw, "downloads_detailed_weekly", "2026-12-11.tsv")): bad.append("downloads を保存していない")
inst = [p for p in calls if p[0].endswith("/instances")]
if [p[0] for p in inst] != ["/v1/analyticsReports/r15-%s/instances" % m.REQUEST_ID, "/v1/analyticsReports/r4-%s/instances" % m.REQUEST_ID]:
    bad.append("レポート ID が違う: %r" % inst)
if any(p[1].get("filter[granularity]") != "WEEKLY" for p in inst): bad.append("WEEKLY で一覧していない")
try:
    m.fetch_cpp(os.path.join(raw, "x"), FakeAsc(missing="r4-" + m.REQUEST_ID))
    bad.append("レポートが無いのにエラーにならない")
except m.AscError as e:
    if "自動では作りません" not in str(e): bad.append("エラーの文言: %s" % e)
print("; ".join(bad))
sys.exit(1 if bad else 0)
PY
if [ "$?" -eq 0 ]; then ok "取得: r15-/r4- を WEEKLY で一覧・未保存だけ保存・レポートが無ければ作らずにエラー"; else ng "別ページの取得が仕様と違う"; fi

# 取得の失敗: 他は続け、週次まとめの先頭に「取得失敗 … ASC（別ページ）」。保存済みの数字でタブを作る
"$PY" - "$TARGET" "$CP/aso" "$CPD" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("aso_daily", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
def ok_fetch(raw_dir): return 0
def bad_fetch(raw_dir, asc=None): raise m.AscError("テストの失敗")
m.fetch, m.fetch_cpp = ok_fetch, bad_fetch
m.fetch_keyword_ranks = lambda *a, **k: []
m.load_keywords = lambda *a, **k: []
m.update_fx = lambda *a, **k: None
rc = m.main(["--out-dir", sys.argv[2], "--no-ga4", "--admob-history", "/nonexistent", "--today", "2026-12-18",
             "--sheets-dump", sys.argv[3]])
sys.exit(0 if rc == 1 else 2)
PY
expect_eq "別ページの取得が失敗したら終了コード 1" "$?" "0"
expect_eq "取得失敗は週次まとめの 1 行目（ASC（別ページ））" "$(head -1 "$CPD/週次まとめ.tsv" | grep -c '^取得失敗: .* JST・ASC（別ページ） — テストの失敗')" "1"
expect_eq "失敗しても保存済みの数字でタブを作る" "$(grep "^2026-11-30${T}麻雀" "$CPT" | cut -f3)" "30"

echo
echo "結果: ${PASS} 件成功 / ${FAIL} 件失敗"
[ "$FAIL" -eq 0 ]
