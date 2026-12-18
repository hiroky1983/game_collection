#!/bin/bash
# auto-ship.sh の事前確認（preflight）の検証（会長決裁 2026-12-17・自動出荷）。
#
# preflight は「無人で TestFlight へ上げて提出へ進んでよいか」の最後の確認なので、止まるべきとき
# （止めてある・却下が続いた・同じ版が走った・キーが無い）に止まることを固定する。
# 本体（run・submit）は App Store Connect を相手にするのでここでは呼ばない。
#
# 使い方: bash Scripts/tests/test-auto-ship.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$SCRIPT_DIR/../auto-ship.sh"
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); echo "  ok   - $1"; }
ng() { FAIL=$((FAIL + 1)); echo "  NG   - $1"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export AUTO_SHIP_HOME="$TMP/home"
export AUTO_SHIP_CONFIG="$TMP/auto-ship.json"
export ASOBIBA_ASC_AUTO_KEY_JSON="$TMP/key.json"
mkdir -p "$AUTO_SHIP_HOME"
SHA=0123456789abcdef0123456789abcdef01234567

config() { printf '{"enabled": %s, "confirm_before_submit": true, "max_consecutive_rejections": 2}\n' "$1" >"$AUTO_SHIP_CONFIG"; }
state() { printf '%s\n' "$1" >"$AUTO_SHIP_HOME/state.json"; }
reset() { config true; state '{}'; echo '{}' >"$ASOBIBA_ASC_AUTO_KEY_JSON"; rm -rf "$AUTO_SHIP_HOME/lock"; }

check() {  # check <説明> <期待する終了コード>
  local got
  bash "$TARGET" preflight 1.2.3 "$SHA" >/dev/null 2>&1
  got=$?
  if [ "$got" = "$2" ]; then ok "$1"; else ng "$1（終了コード ${got}・期待 $2）"; fi
}

reset; check "条件がそろえば 0" 0
reset; config false; check "設定で止めてあれば 3" 3
reset; state '{"disabled": "却下が2回続いた"}'; check "状態で止まっていれば 3" 3
reset; state '{"consecutive_rejections": 2}'; check "却下が上限まで続いていれば 3" 3
reset; state '{"consecutive_rejections": 1}'; check "却下が上限未満なら 0" 0
reset; state "{\"versions\": {\"1.2.3\": {\"sha\": \"$SHA\", \"status\": \"awaiting_confirm\"}}}"; check "同じ版・同じ中身が確認待ちなら 4" 4
reset; state "{\"versions\": {\"1.2.3\": {\"sha\": \"$SHA\", \"status\": \"submitted\"}}}"; check "同じ版・同じ中身を提出済みなら 4" 4
reset; state "{\"versions\": {\"1.2.3\": {\"sha\": \"$SHA\", \"status\": \"failed\"}}}"; check "失敗した版は（会長が直した後に）もう一度走れる" 0
reset; state '{"versions": {"1.2.3": {"sha": "ffff", "status": "awaiting_confirm"}}}'; check "中身が変わっていれば走れる" 0
reset; mkdir -p "$AUTO_SHIP_HOME/lock"; sleep 300 & SLEEPER=$!; echo "$SLEEPER" >"$AUTO_SHIP_HOME/lock/pid"; check "別の自動出荷が走っていれば 4" 4; kill "$SLEEPER" 2>/dev/null
reset; mkdir -p "$AUTO_SHIP_HOME/lock"; echo 999999 >"$AUTO_SHIP_HOME/lock/pid"; check "死んだプロセスのロックは無視する" 0
reset; rm -f "$ASOBIBA_ASC_AUTO_KEY_JSON"; check "自動提出用のキーが無ければ 5" 5
reset; rm -f "$AUTO_SHIP_CONFIG"; check "設定ファイルが無ければ 1" 1

# キーの探し方: 専用のキーが無ければ既存の asc-key.json を使う（会長決裁「キーを移動・コピーしない」）
keycheck() {  # keycheck <説明> <期待する終了コード> [置くファイル名...]
  local desc="$1" want="$2" got h="$TMP/fakehome"; shift 2
  rm -rf "$h"; mkdir -p "$h/.appstoreconnect"
  for f in "$@"; do echo '{}' >"$h/.appstoreconnect/$f"; done
  config true; state '{}'; rm -rf "$AUTO_SHIP_HOME/lock"
  env -u ASOBIBA_ASC_AUTO_KEY_JSON HOME="$h" AUTO_SHIP_HOME="$AUTO_SHIP_HOME" bash "$TARGET" preflight 1.2.3 "$SHA" >/dev/null 2>&1
  got=$?
  if [ "$got" = "$want" ]; then ok "$desc"; else ng "${desc}（終了コード ${got}・期待 ${want}）"; fi
}
keycheck "専用のキーが無くても既存の asc-key.json があれば走れる" 0 asc-key.json
keycheck "専用のキーだけでも走れる" 0 asc-key-auto.json
keycheck "どちらのキーも無ければ 5" 5

# 会長の「提出OK」で確認待ちの版の提出を起動する（confirm-pending）。gh は偽物に差し替え、起動はせず出力だけ見る
mkdir -p "$TMP/bin"
cat >"$TMP/bin/gh" <<'GH'
#!/bin/bash
# 会長（信頼する書き込み主）のコメント本文だけを返す偽物。--jq の絞り込みは済んだ形で出す
[ -n "${MOCK_GH_FAIL:-}" ] && exit 1
cat "$MOCK_GH_BODIES"
GH
chmod +x "$TMP/bin/gh"
export MOCK_GH_BODIES="$TMP/bodies.txt"
confirm() {  # confirm <説明> <期待する出力の有無 yes|no> <コメント本文>
  printf '%s\n' "$3" >"$MOCK_GH_BODIES"
  local out got
  out=$(PATH="$TMP/bin:$PATH" AUTO_SHIP_TEST_NO_SPAWN=1 bash "$TARGET" confirm-pending 2>/dev/null)
  case "$out" in *"SPAWN submit 1.2.3 42"*) got=yes ;; *) got=no ;; esac
  if [ "$got" = "$2" ]; then ok "$1"; else ng "${1}（起動: ${got}・期待: ${2}・出力: ${out}）"; fi
}
AWAIT="{\"versions\": {\"1.2.3\": {\"sha\": \"$SHA\", \"status\": \"awaiting_confirm\", \"issue\": 42}}}"
reset; state "$AWAIT"; confirm "計画の SHA と同じ提出OKがあれば提出を起動する" yes "提出OK: v1.2.3 @${SHA:0:7}"
reset; state "$AWAIT"; confirm "SHA が違う提出OKでは起動しない" no "提出OK: v1.2.3 @fffffff"
reset; state "$AWAIT"; confirm "別の版の提出OKでは起動しない" no "提出OK: v1.2.4 @${SHA:0:7}"
reset; state "$AWAIT"; confirm "行の途中の提出OK（計画コメントの案内文）では起動しない" no "この Issue に \`提出OK: v1.2.3 @${SHA:0:7}\` と書いてください"
reset; state "{\"versions\": {\"1.2.3\": {\"sha\": \"$SHA\", \"status\": \"submitted\", \"issue\": 42}}}"; confirm "提出済みの版では起動しない" no "提出OK: v1.2.3 @${SHA:0:7}"
reset; state "$AWAIT"; mkdir -p "$AUTO_SHIP_HOME/lock"; sleep 300 & SLEEPER=$!; echo "$SLEEPER" >"$AUTO_SHIP_HOME/lock/pid"
confirm "別の自動出荷が走っている間は起動しない" no "提出OK: v1.2.3 @${SHA:0:7}"; kill "$SLEEPER" 2>/dev/null
reset; state "$AWAIT"; MOCK_GH_FAIL=1 confirm "コメントを読めなければ起動しない" no "提出OK: v1.2.3 @${SHA:0:7}"

# 関所は main 側の release-gate.sh を使う（release/vX.Y.Z の枝には release-gate.sh が無いことがある）
if grep -nE '(^|[^/"])Scripts/release-gate\.sh' "$TARGET" | grep -v '^[0-9]*:#' | grep -q .; then
  ng "release-gate.sh を出荷する枝からではなく main 側から呼ぶ"
else
  ok "release-gate.sh を出荷する枝からではなく main 側から呼ぶ"
fi

# 版ごとの文言は、App Store が前の版から写した新機能欄より優先して入れる
FASTFILE="$(dirname "$TARGET")/auto-ship/fastlane/Fastfile"
if grep -q 'get_live_app_store_version' "$FASTFILE" \
  && [ "$(grep -n 'if version_notes$' "$FASTFILE" | head -1 | cut -d: -f1)" -lt "$(grep -n '入力済み' "$FASTFILE" | head -1 | cut -d: -f1)" ]; then
  ok "版ごとの文言は前の版から写された新機能欄を書き換える"
else
  ng "版ごとの文言は前の版から写された新機能欄を書き換える"
fi

# 実物の設定ファイルが読めること（壊れた JSON を出荷しない）
REAL_CFG="$SCRIPT_DIR/../auto-ship/config.json"
if jq -e '.enabled | type == "boolean"' "$REAL_CFG" >/dev/null 2>&1 \
  && jq -e '.confirm_before_submit | type == "boolean"' "$REAL_CFG" >/dev/null 2>&1; then
  ok "Scripts/auto-ship/config.json が読める"
else
  ng "Scripts/auto-ship/config.json が読める"
fi
NOTES="$SCRIPT_DIR/../auto-ship/release-notes.json"
if jq -e '(.ja | length > 0) and (."en-US" | length > 0)' "$NOTES" >/dev/null 2>&1; then
  ok "既定の新機能文言（ja・en-US）がある"
else
  ng "既定の新機能文言（ja・en-US）がある"
fi

if jq -e '(.versions // {}) | to_entries | all(.value.ja and .value."en-US")' "$NOTES" >/dev/null 2>&1; then
  ok "版ごとの新機能文言には ja・en-US がそろっている"
else
  ng "版ごとの新機能文言には ja・en-US がそろっている"
fi

echo "auto-ship: $PASS 件成功 / $FAIL 件失敗"
[ "$FAIL" = 0 ]
