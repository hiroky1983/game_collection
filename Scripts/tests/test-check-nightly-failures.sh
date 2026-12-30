#!/bin/bash
# check-nightly-failures.sh（#3077）の検証: failure / success / 起票済み の 3 ケースを gh のスタブで確かめる。
# 使い方: bash Scripts/tests/test-check-nightly-failures.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$SCRIPT_DIR/../check-nightly-failures.sh"
PASS=0
FAIL=0
ok()   { PASS=$((PASS + 1)); echo "  ok   - $1"; }
ng()   { FAIL=$((FAIL + 1)); echo "  NG   - $1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else ng "$1 (期待: [$2] / 実際: [$3])"; fi; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/nightly-failures-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
CALLS="$TMP/calls"
# 環境変数: RUN_CONCLUSION（run list の conclusion）/ EXISTING（issue list の件数）
cat >"$TMP/bin/gh" <<'STUB'
#!/bin/bash
echo "$*" >>"$CALLS"
case "$1 $2" in
  "run list")  [ -n "$RUN_CONCLUSION" ] && echo "$RUN_CONCLUSION	777	https://example.test/runs/777" ;;
  "run view")
    if [[ "$*" == *"--json jobs"* ]]; then
      [ -n "$JOBS_FAIL" ] && { echo "HTTP 502" >&2; exit 1; }
      # 実物の gh と同じく --jq の式を job の JSON に当てる（最後の引数が式）
      jq -r "${@: -1}" <<<"${JOBS_JSON:-{\"jobs\":[]\}}"
    else
      printf 'FAILED test A\nline2\n'
    fi ;;
  "issue list") echo "${EXISTING:-0}" ;;
  "issue create") if [ -n "$CREATE_FAIL" ]; then echo "label not found" >&2; exit 1; fi; echo "https://example.test/issues/1" ;;
esac
exit 0
STUB
chmod +x "$TMP/bin/gh"
export CALLS PATH="$TMP/bin:$PATH" NIGHTLY_MILESTONE_CMD="echo v1.1.15"

run() { : >"$CALLS"; RUN_CONCLUSION="$1" EXISTING="${2:-0}" bash "$TARGET" 2>"$TMP/err"; }
creates() { grep -c '^issue create' "$CALLS" || true; }

echo "== failure: 夜間 2 本ぶん起票する =="
run failure
check "終了コード" "0" "$?"
check "2 本起票" "2" "$(creates)"
grep -q 'nightly-run-id: 777' "$CALLS" && ok "本文に run ID" || ng "本文に run ID が無い"
grep -q 'FAILED test A' "$CALLS" && ok "本文に落ちたログ" || ng "本文に落ちたログが無い"
grep -q -- '--milestone v1.1.15' "$CALLS" && ok "マイルストーンを付ける" || ng "マイルストーンが無い"

echo "== success: 何もしない =="
run success
check "起票 0" "0" "$(creates)"
run ""
check "run が無くても起票 0" "0" "$(creates)"

echo "== startup_failure / timed_out も起票し、cancelled / skipped は起票しない（#3349） =="
for c in startup_failure timed_out; do
  run "$c"
  check "$c は 2 本起票" "2" "$(creates)"
done
for c in cancelled skipped; do
  run "$c"
  check "$c は起票 0" "0" "$(creates)"
done

echo "== ランナー未確保の再試行で回復した run は起票しない（#3623） =="
jobs() { # 引数: name:conclusion ...（steps は空 = ランナー未確保の形）
  local out="" j
  for j in "$@"; do out="$out,{\"name\":\"${j%%:*}\",\"conclusion\":\"${j##*:}\",\"steps\":[]}"; done
  echo "{\"jobs\":[${out#,}]}"
}
JOBS_JSON=$(jobs selfplay:cancelled selfplay-retry:success) run failure
check "再試行が成功なら起票 0" "0" "$(creates)"
JOBS_JSON=$(jobs selfplay:cancelled selfplay-retry:failure) run failure
check "再試行が失敗なら起票する" "2" "$(creates)"
JOBS_JSON=$(jobs selfplay:cancelled selfplay-retry:cancelled) run failure
check "再試行も未確保なら起票する" "2" "$(creates)"
JOBS_JSON=$(jobs selfplay:failure selfplay-retry:skipped) run failure
check "テストの失敗は起票する" "2" "$(creates)"
JOBS_JSON=$(jobs full:cancelled full-retry:success other:failure) run failure
check "別の job が失敗していれば起票する" "2" "$(creates)"
JOBS_JSON='{"jobs":[{"name":"selfplay","conclusion":"cancelled","steps":[{"name":"test"}]},{"name":"selfplay-retry","conclusion":"success","steps":[]}]}' run failure
check "ステップが走った cancelled（timeout）は再試行が成功しても起票する" "2" "$(creates)"
JOBS_FAIL=1 run failure
check "job を読めなければ起票する" "2" "$(creates)"

echo "== 起票済み: 二重に起票しない =="
run failure 1
check "起票 0" "0" "$(creates)"

echo "== gh issue create の失敗は標準エラーに残し、終了コードは 0 =="
CREATE_FAIL=1 run failure
check "終了コード" "0" "$?"
grep -q '^check-nightly-failures: .*gh issue create.*label not found' "$TMP/err" && ok "起票失敗の理由が標準エラーに出る" || ng "起票失敗の理由が出ない: $(cat "$TMP/err")"
run failure
check "正常時は標準エラーが空" "" "$(cat "$TMP/err")"

echo "== WORKFLOWS が schedule: を持つワークフローと一致する =="
ROOT="$SCRIPT_DIR/../.."
expected=$(grep -lE '^[[:space:]]*schedule:' "$ROOT"/.github/workflows/*.yml | xargs -n1 basename | sort | tr '\n' ' ')
actual=$(sed -n 's/^WORKFLOWS=(\(.*\))$/\1/p' "$TARGET" | tr ' ' '\n' | sort | tr '\n' ' ')
check "監視対象の列挙" "$expected" "$actual"

echo "== ai-qa-duty.sh: 撮影に失敗したものは manifest に載せない（#3349） =="
QA="$SCRIPT_DIR/../ai-qa-duty.sh"
# 撮影行の直後に PNG の実在確認があり、manifest への追記がその分岐の内側にあること
awk '/screenshot --type png/{on=1} on&&/-s "\$SHOTS\/\$f"/{chk=1} on&&/>>"\$MANIFEST"/{ if(chk) print "guarded"; else print "unguarded"; exit }' "$QA" >"$TMP/qa-guard"
check "manifest 追記は PNG 実在の確認の後" "guarded" "$(cat "$TMP/qa-guard")"
bash -n "$QA" && ok "bash -n ai-qa-duty.sh" || ng "bash -n ai-qa-duty.sh"

echo
echo "結果: PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
