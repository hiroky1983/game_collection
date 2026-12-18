#!/bin/bash
# prepare-next-version.sh の検証（会長指示 2026-12-18: ローカルで回していたときと同じ運用を当番が行う）。
#
# gh は PATH の先頭に置いた偽物に差し替える。偽物は fixture ディレクトリの JSON を返し、呼び出し側の --jq を
# 本物の jq で当てる。書き込み（POST・PATCH）は calls に記録し、マイルストーンの作成は fixture にも反映する。
#
# 使い方: bash Scripts/tests/test-prepare-next-version.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$SCRIPT_DIR/../prepare-next-version.sh"
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); echo "  ok   - $1"; }
ng() { FAIL=$((FAIL + 1)); echo "  NG   - $1"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
cat >"$TMP/bin/gh" <<'EOF'
#!/bin/bash
# 偽の gh（api だけ）。FIX（fixture ディレクトリ）から応答を選び、書き込みは $FIX/calls に 1 行ずつ残す
[ "$1" = api ] || exit 1
shift
method=GET; jqexpr="."; path=""; fields=""
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    --jq) jqexpr="$2"; shift 2 ;;
    -f|-F) v="$2"; case "$v" in *=@*) v="${v%%=@*}=$(cat "${v#*=@}")" ;; esac; fields="${fields} $v"; shift 2 ;;
    *) path="$1"; shift ;;
  esac
done
if [ "$method" != GET ]; then
  echo "$method $path$fields" >>"$FIX/calls"
  case "$path" in
    */milestones)
      [ -f "$FIX/create-fail" ] && exit 1
      t="${fields#* title=}"
      jq --arg t "$t" '. + [{number: 99, title: $t, state: "open"}]' "$FIX/milestones.json" >"$FIX/m.tmp" \
        && mv "$FIX/m.tmp" "$FIX/milestones.json" ;;
    */issues/*/comments) [ -f "$FIX/comment-fail" ] && exit 1 ;;
    */issues/*) n="${path##*/}"; [ -f "$FIX/patch-fail-$n" ] && exit 1 ;;
  esac
  echo '{}'
  exit 0
fi
case "$path" in
  */git/matching-refs/tags/*) f="$FIX/tags.json" ;;
  */milestones\?*) f="$FIX/milestones.json" ;;
  */issues\?milestone=*\&state=open*) m="${path#*milestone=}"; f="$FIX/open-${m%%&*}.json" ;;
  */issues\?milestone=*labels=ops:chairman*) m="${path#*milestone=}"; f="$FIX/chair-${m%%&*}.json" ;;
  *) exit 1 ;;
esac
[ -f "$f" ] || { echo "gh: not found" >&2; exit 1; }
# 1 ページ 100 件で切り出す（page が無ければ全部）
page=1
case "$path" in *page=*) page="${path##*page=}"; page="${page%%&*}" ;; esac
case "$path" in *per_page=*) jq -r --argjson p "$page" ".[((\$p - 1) * 100):(\$p * 100)] | $jqexpr" "$f" ;; *) jq -r "$jqexpr" "$f" ;; esac
EOF
chmod +x "$TMP/bin/gh"

# 既定: v1.1.17 を公開・タグ済み。マイルストーン v1.1.17（21・閉）と企画倉庫だけ。v1.1.17 に Issue が 3 件残っている
reset_fix() {
  FIX="$TMP/fix-$1"
  mkdir -p "$FIX"
  : >"$FIX/calls"
  echo '[{"ref":"refs/tags/v1.1.17"},{"ref":"refs/tags/v1.1.17-submitted"}]' >"$FIX/tags.json"
  echo '[{"number":21,"title":"v1.1.17","state":"closed"},{"number":5,"title":"企画倉庫","state":"open"}]' >"$FIX/milestones.json"
  cat >"$FIX/open-21.json" <<'JSON'
[{"number":1821,"title":"[v1.1.17] 柵越えおじさん: 効果音","labels":[{"name":"ai:hold"}]},
 {"number":3496,"title":"[v1.1.17] 神経衰弱: はみ出し","labels":[{"name":"bug"}]},
 {"number":3600,"title":"接頭辞なしの Issue","labels":[]},
 {"number":3456,"title":"[v1.1.17]【会長操作依頼】v1.1.17 の実機確認と審査提出","labels":[{"name":"ops:chairman"}]},
 {"number":3601,"title":"[v1.1.17] 開いている PR","labels":[],"pull_request":{"url":"x"}}]
JSON
  echo '[{"number":3456,"title":"[v1.1.17]【会長操作依頼】v1.1.17 の実機確認と審査提出"}]' >"$FIX/chair-21.json"
  export FIX
}

run() {  # run <公開版> → RC と calls
  PATH="$TMP/bin:$PATH" PREP_NEXT_STORE_VERSION="$1" PREP_NEXT_STATE_DIR="$FIX/state" bash "$TARGET" 2>"$TMP/err"
  RC=$?
}
has_call() { grep -Fq -- "$1" "$FIX/calls"; }
calls_count() { grep -c "$1" "$FIX/calls"; }

echo "prepare-next-version.sh"

reset_fix create; run 1.1.17
if [ "$RC" = 0 ] && has_call "POST repos/hiroky1983/game_collection/milestones title=v1.1.18"; then
  ok "次の版が無ければ v1.1.18 を作る"
else ng "次の版が無ければ v1.1.18 を作る（rc=$RC / $(cat "$FIX/calls") / $(cat "$TMP/err")）"; fi
if has_call "PATCH repos/hiroky1983/game_collection/issues/1821 milestone=99 title=[v1.1.18] 柵越えおじさん: 効果音" \
  && has_call "PATCH repos/hiroky1983/game_collection/issues/3496 milestone=99 title=[v1.1.18] 神経衰弱: はみ出し"; then
  ok "残った Issue を新しい版へ移し、タイトルの版を書き換える"
else ng "残った Issue を新しい版へ移し、タイトルの版を書き換える（$(cat "$FIX/calls")）"; fi
if has_call "PATCH repos/hiroky1983/game_collection/issues/3600 milestone=99 title=接頭辞なしの Issue"; then
  ok "接頭辞の無い Issue はタイトルを変えずに移す"
else ng "接頭辞の無い Issue はタイトルを変えずに移す（$(cat "$FIX/calls")）"; fi
if ! has_call "issues/3456 " && ! has_call "issues/3601 "; then
  ok "会長操作依頼の Issue と PR は移さない"
else ng "会長操作依頼の Issue と PR は移さない（$(cat "$FIX/calls")）"; fi
if [ "$(calls_count 'issues/3456/comments')" = 1 ] && grep -F 'issues/3456/comments' "$FIX/calls" | grep -Fq '3 件'; then
  ok "結果を公開版の会長操作依頼 Issue に 1 回コメントする"
else ng "結果を公開版の会長操作依頼 Issue に 1 回コメントする（$(cat "$FIX/calls")）"; fi

# 2 回目: 移した後（オープンな Issue が無い）は何もしない
echo '[]' >"$FIX/open-21.json"; : >"$FIX/calls"; run 1.1.17
if [ "$RC" = 0 ] && [ ! -s "$FIX/calls" ]; then
  ok "済んだ後にもう一度呼んでも何もしない"
else ng "済んだ後にもう一度呼んでも何もしない（rc=$RC / $(cat "$FIX/calls")）"; fi

reset_fix existing
echo '[{"number":21,"title":"v1.1.17","state":"closed"},{"number":30,"title":"v1.2.0","state":"open"},{"number":31,"title":"v1.1.16","state":"open"}]' >"$FIX/milestones.json"
run 1.1.17
if [ "$RC" = 0 ] && ! has_call "/milestones " && has_call "issues/3496 milestone=30 title=[v1.2.0] 神経衰弱: はみ出し"; then
  ok "公開版より大きいオープンな版（v1.2.0）があれば作らずにそこへ移す"
else ng "公開版より大きいオープンな版があれば作らずにそこへ移す（rc=$RC / $(cat "$FIX/calls") / $(cat "$TMP/err")）"; fi

reset_fix notag
echo '[{"ref":"refs/tags/v1.1.17-submitted"},{"ref":"refs/tags/v1.1.170"}]' >"$FIX/tags.json"
run 1.1.17
if [ "$RC" = 0 ] && [ ! -s "$FIX/calls" ]; then
  ok "公開版のタグがまだ無ければ（仕事7 の前）何もしない"
else ng "公開版のタグがまだ無ければ何もしない（rc=$RC / $(cat "$FIX/calls")）"; fi

reset_fix closednext
echo '[{"number":21,"title":"v1.1.17","state":"closed"},{"number":22,"title":"v1.1.18","state":"closed"}]' >"$FIX/milestones.json"
run 1.1.17
if [ "$RC" = 1 ] && [ ! -s "$FIX/calls" ]; then
  ok "次の版のマイルストーンが閉じて残っていれば推測で進めず 1"
else ng "次の版のマイルストーンが閉じて残っていれば 1（rc=$RC / $(cat "$FIX/calls")）"; fi

reset_fix createfail; touch "$FIX/create-fail"; run 1.1.17
if [ "$RC" = 1 ] && ! has_call "PATCH"; then
  ok "マイルストーンを作れなければ Issue を動かさず 1"
else ng "マイルストーンを作れなければ Issue を動かさず 1（rc=$RC / $(cat "$FIX/calls")）"; fi

reset_fix patchfail; touch "$FIX/patch-fail-3496"; run 1.1.17
if [ "$RC" = 1 ] && has_call "issues/1821 milestone=99" && grep -F 'issues/3456/comments' "$FIX/calls" | grep -Fq '#3496'; then
  ok "移せなかった Issue があれば残りは移し、記録して 1"
else ng "移せなかった Issue があれば残りは移し、記録して 1（rc=$RC / $(cat "$FIX/calls"))"; fi

reset_fix badver; run "1.1"
if [ "$RC" = 1 ] && [ ! -s "$FIX/calls" ]; then
  ok "公開バージョンが読めなければ 1"
else ng "公開バージョンが読めなければ 1（rc=${RC}）"; fi

reset_fix tagfail; rm -f "$FIX/tags.json"; run 1.1.17
if [ "$RC" = 1 ] && [ ! -s "$FIX/calls" ]; then
  ok "タグを取れなければ推測で進めず 1"
else ng "タグを取れなければ 1（rc=$RC / $(cat "$FIX/calls")）"; fi

# 報告の送り直し: 移した後にコメントが送れなくても、次の周回で先に送る
reset_fix commentfail; touch "$FIX/comment-fail"; run 1.1.17
if [ "$RC" = 1 ] && has_call "issues/1821 milestone=99" && [ -f "$FIX/state/v1.1.17.pending" ]; then
  ok "コメントを送れなければ報告を控えて 1"
else ng "コメントを送れなければ報告を控えて 1（rc=$RC / $(cat "$FIX/calls") / $(ls "$FIX/state" 2>&1)）"; fi
rm -f "$FIX/comment-fail"; echo '[]' >"$FIX/open-21.json"; : >"$FIX/calls"; run 1.1.17
if [ "$RC" = 0 ] && [ "$(calls_count 'issues/3456/comments')" = 1 ] && grep -F 'issues/3456/comments' "$FIX/calls" | grep -Fq '3 件' \
  && ! has_call "PATCH" && [ ! -f "$FIX/state/v1.1.17.pending" ]; then
  ok "次の周回で、移動が済んでいても控えた報告を送る"
else ng "次の周回で控えた報告を送る（rc=$RC / $(cat "$FIX/calls") / $(cat "$TMP/err")）"; fi

# 移せない Issue が続いても、同じ報告は 2 回送らない
reset_fix repeatfail
echo '[{"number":21,"title":"v1.1.17","state":"closed"},{"number":30,"title":"v1.1.18","state":"open"}]' >"$FIX/milestones.json"
echo '[{"number":3496,"title":"[v1.1.17] 神経衰弱: はみ出し","labels":[]}]' >"$FIX/open-21.json"
touch "$FIX/patch-fail-3496"; run 1.1.17; first=$(calls_count 'issues/3456/comments'); : >"$FIX/calls"; run 1.1.17
if [ "$RC" = 1 ] && [ "$first" = 1 ] && has_call "PATCH repos/hiroky1983/game_collection/issues/3496" \
  && [ "$(calls_count 'issues/3456/comments')" = 0 ]; then
  ok "移せない Issue は毎周回試すが、同じ報告は 2 回送らない"
else ng "同じ報告は 2 回送らない（rc=$RC / first=$first / $(cat "$FIX/calls")）"; fi

# 一覧が 100 件を超えても、2 ページ目以降の公開版・Issue を見落とさない
reset_fix paging
jq -n '[range(0; 150) | {number: (1000 + .), title: "古い版 \(.)", state: "closed"}]
  + [{number: 21, title: "v1.1.17", state: "closed"}]' >"$FIX/milestones.json"
jq -n '[range(0; 130) | {number: (5000 + .), title: "[v1.1.17] 残り \(.)", labels: []}]' >"$FIX/open-21.json"
run 1.1.17
if [ "$RC" = 0 ] && has_call "POST repos/hiroky1983/game_collection/milestones title=v1.1.18" \
  && [ "$(calls_count '^PATCH')" = 130 ] && has_call "issues/5129 milestone=99 title=[v1.1.18] 残り 129"; then
  ok "マイルストーンも Issue も 2 ページ目以降まで読む"
else ng "2 ページ目以降まで読む（rc=$RC / PATCH=$(calls_count '^PATCH') / $(cat "$TMP/err")）"; fi

echo
echo "結果: ${PASS} ok / ${FAIL} NG"
[ "$FAIL" = 0 ]
