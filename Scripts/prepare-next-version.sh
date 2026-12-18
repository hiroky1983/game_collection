#!/bin/bash
# App Store で公開した版の「次の版の準備」: 次のマイルストーンを作り、公開した版に残った Issue を移す
# （会長指示 2026-12-18「ローカルで回していたときと同じ運用を君ができるならやって欲しい」）。
#
# 経緯: v1.1.17 の公開（2026-11-22）のあと、マイルストーン v1.1.18 を作り、v1.1.17 に残っていたオープンな Issue を
# v1.1.18 へ付け替えてタイトルの `[v1.1.17]` を `[v1.1.18]` に書き換えていた。これはローカルのエージェントが手で
# やっていて、どの当番にも属していなかった。自動出荷（auto-ship.sh）で出した版でも同じ準備が要るので、当番
# （ai-duty.sh のスロット1）が毎周回このスクリプトを呼び、決定論的に行う。マイルストーンの新設・付け替えは
# 会長のハンコ事項（ai-duty-prompt.md）だが、ここで行う「公開済みの版の次の版」の新設と、その版への残りの
# 付け替えに限っては、上の会長指示で当番の仕事にした。
#
# 判定:
#   公開版 = App Store の公開バージョン（itunes lookup）。タグ `v<公開版>` が無いうちは何もしない
#           （main への取り込みとタグ打ちは仕事7 の担当。終わってから次の版の準備に入る）
#   次の版 = 公開版より大きいオープンなマイルストーンのうち最小のもの。1つも無ければ、公開版の 3 つ目の数を
#           1 増やした版（例: v1.1.17 → v1.1.18）のマイルストーンを作る（会長が v1.2.0 などを先に作っていれば作らない）
#   移す Issue = マイルストーン `v<公開版>` のオープンな Issue のうち `ops:chairman` の付いていないもの（PR は移さない）。
#           マイルストーンを次の版へ付け替え、タイトルの先頭の `[v<公開版>]` を `[v<次の版>]` に書き換える
#   何かしたら、公開版の `ops:chairman` Issue（閉じていてもよい）に結果を 1 回コメントする。何度呼んでも同じ結果になる。
#
# 使い方: Scripts/prepare-next-version.sh
# 終了コード: 0 = 済んだ・することが無い / 1 = 判定できない・途中で失敗した（推測で進めない）
# 環境変数: PREP_NEXT_REPO（既定 hiroky1983/game_collection）/ PREP_NEXT_APP_ID（既定 6781719499）
#           PREP_NEXT_STORE_VERSION（テスト用。App Store を見ずにこの版を公開版とする）
set -uo pipefail

REPO="${PREP_NEXT_REPO:-hiroky1983/game_collection}"
APP_ID="${PREP_NEXT_APP_ID:-6781719499}"

log() { echo "prepare-next-version: $*" >&2; }
fail() { log "$*"; exit 1; }
valid_version() { printf '%s' "$1" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$'; }

if [ -n "${PREP_NEXT_STORE_VERSION:-}" ]; then
  PUB="$PREP_NEXT_STORE_VERSION"
else
  # キャッシュバスタを付けないとエッジキャッシュの古い版が返る（ai-duty-prompt.md 3 と同じ）
  PUB=$(curl -sf --max-time 10 "https://itunes.apple.com/lookup?id=${APP_ID}&country=jp&t=$(date +%s)" 2>/dev/null \
    | jq -r '.results[0].version // empty' 2>/dev/null)
fi
valid_version "$PUB" || fail "App Store の公開バージョンを取れません（${PUB:-空}）"

if ! TAGS=$(gh api "repos/${REPO}/git/matching-refs/tags/v${PUB}" --jq '.[].ref' 2>/dev/null); then
  fail "タグを取得できません"
fi
if ! printf '%s\n' "$TAGS" | grep -Fqx "refs/tags/v${PUB}"; then
  log "v${PUB} はまだ main への取り込み・タグ打ちが済んでいない（仕事7 の後に準備する）"
  exit 0
fi

MS_JSON=$(gh api "repos/${REPO}/milestones?state=all&per_page=100" 2>/dev/null) || fail "マイルストーンを取得できません"
ms_number() {  # ms_number <title> → 番号（無ければ空）
  printf '%s' "$MS_JSON" | jq -r --arg t "$1" '[.[] | select(.title == $t)][0].number // empty'
}
PUB_MS=$(ms_number "v${PUB}")
[ -n "$PUB_MS" ] || { log "マイルストーン v${PUB} がありません（移すものが無い）"; exit 0; }

# 公開版より大きいオープンな版のうち最小のもの
next_open() {
  printf '%s' "$MS_JSON" | jq -r '.[] | select(.state == "open") | .title' \
    | sed -n 's/^v\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)$/\1/p' \
    | { cat; echo "$PUB"; } | sort -V -u | awk -v p="$PUB" 'found { print; exit } $0 == p { found = 1 }'
}
NEXT=$(next_open)
CREATED=""
if [ -z "$NEXT" ]; then
  NEXT=$(printf '%s' "$PUB" | awk -F. '{ printf "%d.%d.%d", $1, $2, $3 + 1 }')
  if [ -n "$(ms_number "v${NEXT}")" ]; then
    fail "マイルストーン v${NEXT} が閉じたまま残っています（会長の判断が要る）"
  fi
  gh api -X POST "repos/${REPO}/milestones" -f title="v${NEXT}" >/dev/null 2>&1 \
    || fail "マイルストーン v${NEXT} を作れません"
  CREATED=y
  log "マイルストーン v${NEXT} を作りました"
  MS_JSON=$(gh api "repos/${REPO}/milestones?state=all&per_page=100" 2>/dev/null) || fail "マイルストーンを取り直せません"
fi
NEXT_MS=$(ms_number "v${NEXT}")
[ -n "$NEXT_MS" ] || fail "マイルストーン v${NEXT} の番号を引けません"

# PR を除いたオープンな Issue（ops:chairman は公開の記録として残す）。番号とタイトルを 1 行ずつ（タブ区切り）
if ! ISSUES=$(gh api "repos/${REPO}/issues?milestone=${PUB_MS}&state=open&per_page=100" \
  --jq '.[] | select(.pull_request | not) | select([.labels[].name] | index("ops:chairman") | not) | "\(.number)\t\(.title)"' 2>/dev/null); then
  fail "v${PUB} のオープンな Issue を取得できません"
fi

MOVED=""
FAILED=""
while IFS=$'\t' read -r n title; do
  [ -n "$n" ] || continue
  new_title="$title"
  case "$title" in
    "[v${PUB}]"*) new_title="[v${NEXT}]${title#"[v${PUB}]"}" ;;
  esac
  if gh api -X PATCH "repos/${REPO}/issues/${n}" -F milestone="$NEXT_MS" -f title="$new_title" >/dev/null 2>&1; then
    MOVED="${MOVED} #${n}"
  else
    FAILED="${FAILED} #${n}"
  fi
done <<<"$ISSUES"

if [ -z "$CREATED" ] && [ -z "$MOVED" ] && [ -z "$FAILED" ]; then
  log "v${PUB} の次の版の準備は済んでいる（次の版 v${NEXT}）"
  exit 0
fi

COUNT=$(printf '%s' "$MOVED" | wc -w | tr -d ' ')
BODY="次の版の準備（Scripts/prepare-next-version.sh）: v${PUB} の公開を受けて"
[ -n "$CREATED" ] && BODY="${BODY}、マイルストーン v${NEXT} を作りました"
if [ -n "$MOVED" ]; then
  BODY="${BODY}。v${PUB} に残っていた Issue ${COUNT} 件を v${NEXT} へ移し、タイトルの版も書き換えました:${MOVED}"
else
  BODY="${BODY}。v${PUB} に残っていた Issue はありません"
fi
[ -n "$FAILED" ] && BODY="${BODY}。移せなかった Issue（次の周回でもう一度試します）:${FAILED}"
log "$BODY"

CHAIR=$(gh api "repos/${REPO}/issues?milestone=${PUB_MS}&state=all&labels=ops:chairman&per_page=10" \
  --jq '[.[] | select(.pull_request | not) | select(.title | test("審査提出"))][0].number // empty' 2>/dev/null)
if [ -n "$CHAIR" ]; then
  gh api -X POST "repos/${REPO}/issues/${CHAIR}/comments" -f body="$BODY" >/dev/null 2>&1 \
    || log "#${CHAIR} へのコメントに失敗しました"
fi

[ -z "$FAILED" ] || exit 1
exit 0
