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
#           コメントは送る前に状態ディレクトリへ控え、送れなかったら次の周回で先に送り直す（移動が済んでいても報告は残る）。
#           直前に送ったものと同じ中身（移せない Issue が続いているだけ）なら送らない。一覧はすべてのページを読む。
#
# 使い方: Scripts/prepare-next-version.sh
# 終了コード: 0 = 済んだ・することが無い / 1 = 判定できない・途中で失敗した（推測で進めない）
# 環境変数: PREP_NEXT_REPO（既定 hiroky1983/game_collection）/ PREP_NEXT_APP_ID（既定 6781719499）
#           PREP_NEXT_STORE_VERSION（テスト用。App Store を見ずにこの版を公開版とする）
#           PREP_NEXT_STATE_DIR（既定 ~/.asobiba-duty/next-version。送る前の報告と直前に送った報告を置く）
set -uo pipefail

REPO="${PREP_NEXT_REPO:-hiroky1983/game_collection}"
APP_ID="${PREP_NEXT_APP_ID:-6781719499}"
STATE_DIR="${PREP_NEXT_STATE_DIR:-$HOME/.asobiba-duty/next-version}"

log() { echo "prepare-next-version: $*" >&2; }
fail() { log "$*"; exit 1; }
valid_version() { printf '%s' "$1" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$'; }
# gh_all <パス（? 付き）> → すべてのページを 1 つの配列にした JSON。1 ページ 100 件に満たなければ最後のページ
gh_all() {
  local all='[]' p n page=1
  while :; do
    p=$(gh api "$1&per_page=100&page=${page}" 2>/dev/null) || return 1
    all=$(jq -n --argjson a "$all" --argjson b "$p" '$a + $b' 2>/dev/null) || return 1
    n=$(printf '%s' "$p" | jq 'length' 2>/dev/null) || return 1
    [ "$n" -ge 100 ] || break
    page=$((page + 1))
    [ "$page" -le 50 ] || return 1
  done
  printf '%s' "$all"
}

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

MS_JSON=$(gh_all "repos/${REPO}/milestones?state=all") || fail "マイルストーンを取得できません"
ms_number() {  # ms_number <title> → 番号（無ければ空）
  printf '%s' "$MS_JSON" | jq -r --arg t "$1" '[.[] | select(.title == $t)][0].number // empty'
}
PUB_MS=$(ms_number "v${PUB}")
[ -n "$PUB_MS" ] || { log "マイルストーン v${PUB} がありません（移すものが無い）"; exit 0; }

PENDING="${STATE_DIR}/v${PUB}.pending"   # 送る前の報告（送れたら .sent へ移す）
SENT="${STATE_DIR}/v${PUB}.sent"         # 直前に送った報告
# post_report: 控えた報告を公開版の会長操作依頼 Issue へ送る。送れなければ控えを残して 1
post_report() {
  local issues chair
  [ -f "$PENDING" ] || return 0
  issues=$(gh_all "repos/${REPO}/issues?milestone=${PUB_MS}&state=all&labels=ops:chairman") \
    || { log "会長操作依頼の Issue を探せません（次の周回で送り直す）"; return 1; }
  chair=$(printf '%s' "$issues" \
    | jq -r '[.[] | select(.pull_request | not) | select(.title | test("審査提出"))][0].number // empty')
  if [ -z "$chair" ]; then
    log "v${PUB} の会長操作依頼 Issue が無いため、報告はログだけに残す"
    mv -f "$PENDING" "$SENT"
    return 0
  fi
  if gh api -X POST "repos/${REPO}/issues/${chair}/comments" -F body=@"$PENDING" >/dev/null 2>&1; then
    mv -f "$PENDING" "$SENT"
    return 0
  fi
  log "#${chair} へのコメントに失敗しました（次の周回で送り直す）"
  return 1
}
# 前の周回で送れなかった報告を先に送る
post_report || exit 1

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
  MS_JSON=$(gh_all "repos/${REPO}/milestones?state=all") || fail "マイルストーンを取り直せません"
fi
NEXT_MS=$(ms_number "v${NEXT}")
[ -n "$NEXT_MS" ] || fail "マイルストーン v${NEXT} の番号を引けません"

# PR を除いたオープンな Issue（ops:chairman は公開の記録として残す）。番号とタイトルを 1 行ずつ（タブ区切り）
if ! OPEN_JSON=$(gh_all "repos/${REPO}/issues?milestone=${PUB_MS}&state=open"); then
  fail "v${PUB} のオープンな Issue を取得できません"
fi
ISSUES=$(printf '%s' "$OPEN_JSON" \
  | jq -r '.[] | select(.pull_request | not) | select([.labels[].name] | index("ops:chairman") | not) | "\(.number)\t\(.title)"')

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

if [ -f "$SENT" ] && [ "$(cat "$SENT")" = "$BODY" ]; then
  log "同じ報告を送り済みのため、コメントは送らない"
else
  mkdir -p "$STATE_DIR" 2>/dev/null
  if printf '%s' "$BODY" >"$PENDING" 2>/dev/null; then
    post_report || exit 1
  else
    log "報告を ${PENDING} に控えられません（コメントは送らない）"
    exit 1
  fi
fi

[ -z "$FAILED" ] || exit 1
exit 0
