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
