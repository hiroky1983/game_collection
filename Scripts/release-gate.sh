#!/bin/bash
# 出荷の関所（会長決裁 2026-12-17「新ゲームが入った版だけ品質チェック、お金が発生するもの以外は自動」）。
#
# release ブランチの中身を、main との分岐点（= 前回公開した版の中身）と比べて、次の 2 種類を探す:
#   1. 新ゲーム: `App/AppGameServices.swift` の registry に**コメントアウトされずに**並ぶ `XxxModule()` が増えた
#      （読み方は Scripts/list-game-ids.sh と同じ。企画倉庫から公開へ移したものも「新ゲーム」に数える）
#   2. お金が発生しうる変更（サーバー導入・課金・広告・外部 SDK の追加など）:
#      - project.yml の最上位 `packages:` ブロック（外部 SDK の一覧）が変わった
#      - project.yml に GameKit 以外の `package:` の行が足された（既存 SDK の別製品を足す＝Firebase の別機能など）
#      - Packages/*/Package.swift に `.package(` の行（外部依存）が足された
#      - Config/Package.resolved（SDK の版）・App/AdConfig.swift（広告）・App/Info.plist（広告 ID 等）・
#        *.entitlements（課金などの権限）が変わった
#      - Swift に、課金（StoreKit の購入系）・通信（URLSession / URLRequest / http(s) の URL）の行が足された
#        （行頭が `//` のコメント行は数えない）
#
# どれにも当たらなければ自動で出荷してよい（GATE=auto）。当たれば会長の出番（GATE=chairman）。
# 新ゲームだけは、会長が品質チェック済みとしたモジュール名を `--checked ModuleA,ModuleB` で渡すと
# 止める理由から外れる（お金の理由は外れない。外せる経路を作らない）。
#
#   使い方: bash Scripts/release-gate.sh [--checked ModuleA,ModuleB] BASE_REF HEAD_REF
#           例: bash Scripts/release-gate.sh origin/main origin/release/v1.1.18
#   出力:   1 行目 `GATE=auto` か `GATE=chairman`、続けて理由を `REASON=<種類>:<詳細>` で 1 行ずつ
#   終了コード: 0 = auto / 10 = chairman / 1 = 判定できない（引数・git の失敗。出荷は止める側に倒す）
set -uo pipefail

CHECKED=""
if [ "${1:-}" = "--checked" ]; then
  CHECKED="${2:-}"
  shift 2 || { echo "使い方: release-gate.sh [--checked Mods] BASE_REF HEAD_REF" >&2; exit 1; }
fi
BASE="${1:-}"
HEAD="${2:-}"
[ -n "$BASE" ] && [ -n "$HEAD" ] || { echo "使い方: release-gate.sh [--checked Mods] BASE_REF HEAD_REF" >&2; exit 1; }

MB=$(git merge-base "$BASE" "$HEAD" 2>/dev/null) || { echo "分岐点を取れません: $BASE / $HEAD" >&2; exit 1; }
git rev-parse -q --verify "$HEAD^{commit}" >/dev/null || { echo "HEAD を読めません: $HEAD" >&2; exit 1; }

# registry の有効なモジュール名（list-game-ids.sh と同じ読み方）
modules_at() {
  git show "$1:App/AppGameServices.swift" 2>/dev/null \
    | awk '/static let registry = GameRegistry\(\[/{on=1; next} on && /^[[:space:]]*\]\)/{exit} on' \
    | grep -E '^[[:space:]]*[A-Za-z0-9]+Module\(\),' | sed -E 's/^[[:space:]]*([A-Za-z0-9]+Module)\(\),.*/\1/' | sort -u
}
# project.yml の最上位 packages: ブロック
packages_block() {
  git show "$1:project.yml" 2>/dev/null | awk '/^packages:/{on=1; print; next} on && /^[^[:space:]#]/{exit} on'
}

REASONS=()
BLOCK=0

HEAD_MODS=$(modules_at "$HEAD")
[ -n "$HEAD_MODS" ] || { echo "HEAD の registry を読めません" >&2; exit 1; }
BASE_MODS=$(modules_at "$MB")
for m in $(comm -13 <(printf '%s\n' "$BASE_MODS") <(printf '%s\n' "$HEAD_MODS")); do
  if [ -n "$CHECKED" ] && printf ',%s,' "$CHECKED" | grep -q ",$m,"; then
    REASONS+=("new_game_checked:$m")
  else
    REASONS+=("new_game:$m")
    BLOCK=1
  fi
done

money() { REASONS+=("money:$1"); BLOCK=1; }

CHANGED=$(git diff --name-only "$MB" "$HEAD") || { echo "差分を取れません" >&2; exit 1; }
if [ "$(packages_block "$MB")" != "$(packages_block "$HEAD")" ]; then
  money "project.yml の外部パッケージ一覧が変わった"
fi
while IFS= read -r line; do
  [ -n "$line" ] && money "project.yml に外部パッケージの製品を追加: $(printf '%s' "$line" | sed -E 's/^\+[[:space:]]*//')"
done < <(git diff -U0 "$MB" "$HEAD" -- project.yml | grep -E '^\+[[:space:]]*-?[[:space:]]*package:' | grep -vE 'package:[[:space:]]*GameKit[[:space:]]*$')
while IFS= read -r f; do
  [ -z "$f" ] && continue
  case "$f" in
    Config/Package.resolved|App/AdConfig.swift|App/Info.plist|*.entitlements) money "$f が変わった" ;;
  esac
done <<<"$CHANGED"
if git diff -U0 "$MB" "$HEAD" -- 'Packages/*/Package.swift' 'Package.swift' | grep -qE '^\+[^+].*\.package\('; then
  money "Package.swift に外部依存（.package）を追加"
fi
SWIFT_HITS=$(git diff -U0 "$MB" "$HEAD" -- '*.swift' | grep -E '^\+[^+]' | grep -vE '^\+[[:space:]]*//' \
  | grep -E 'import StoreKit|SKPayment|SKProduct|Product\.products|\.purchase\(|URLSession|URLRequest|https?://' | head -3)
if [ -n "$SWIFT_HITS" ]; then
  while IFS= read -r line; do
    money "課金・通信の可能性がある行を追加: $(printf '%s' "$line" | sed -E 's/^\+[[:space:]]*//' | cut -c1-80)"
  done <<<"$SWIFT_HITS"
fi

if [ "$BLOCK" = 1 ]; then echo "GATE=chairman"; else echo "GATE=auto"; fi
for r in "${REASONS[@]+"${REASONS[@]}"}"; do echo "REASON=$r"; done
[ "$BLOCK" = 1 ] && exit 10
exit 0
