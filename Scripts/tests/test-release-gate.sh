#!/bin/bash
# release-gate.sh（出荷の関所・会長決裁 2026-12-17）の検証。
#
# 関所は「自動で審査に出してよいか」を決めるので、見逃し（新ゲーム・お金の変更を auto と読む）が
# 一番の事故になる。会長が品質チェック済みとしたモジュールだけが外れること、お金の理由は外れないことも固定する。
#
# 使い方: bash Scripts/tests/test-release-gate.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$SCRIPT_DIR/../release-gate.sh"
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); echo "  ok   - $1"; }
ng() { FAIL=$((FAIL + 1)); echo "  NG   - $1"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
mkdir -p "$REPO/App" "$REPO/Config" "$REPO/Packages/GameKit/Sources/Core"
cd "$REPO" || exit 1
git init -q -b main
git config user.email t@example.invalid
git config user.name test

registry() {
  {
    echo "enum AppGameServices {"
    echo "    static let registry = GameRegistry(["
    for m in "$@"; do echo "        $m"; done
    echo "    ])"
    echo "}"
  } >App/AppGameServices.swift
}
cat >project.yml <<'EOF'
name: GameCollection
packages:
  GoogleMobileAds:
    url: https://example.invalid/ads
    from: 13.0.0
  GameKit:
    path: Packages/GameKit
targets:
  GameCollection:
    dependencies:
      - package: GameKit
        product: GameA
      - package: GoogleMobileAds
        product: GoogleMobileAds
    settings:
      base:
        MARKETING_VERSION: "1.0.0"
EOF
cat >Packages/GameKit/Package.swift <<'EOF'
let package = Package(
    name: "GameKit",
    targets: [
        .target(name: "GameA"),
    ]
)
EOF
echo "{}" >Config/Package.resolved
echo "let x = 1" >Packages/GameKit/Sources/Core/A.swift
registry "GameAModule()," "// GameZModule(),"
git add -A && git commit -qm base

# 引数: 説明 / 期待する終了コード / 出力に含まれるべき文字列（空なら見ない） / 変更コマンド / [--checked の値]
check() {
  local desc="$1" want="$2" needle="$3" change="$4" checked="${5:-}" out got
  git checkout -q main
  git checkout -q -B "case" main
  (eval "$change")
  git add -A && git commit -qm change --allow-empty
  if [ -n "$checked" ]; then
    out=$(bash "$TARGET" --checked "$checked" main case 2>&1); got=$?
  else
    out=$(bash "$TARGET" main case 2>&1); got=$?
  fi
  if [ "$got" = "$want" ] && { [ -z "$needle" ] || printf '%s' "$out" | grep -qF "$needle"; }; then
    ok "$desc"
  else
    ng "${desc}（終了コード ${got}・期待 ${want}）: $out"
  fi
}

check "不具合修正だけなら auto" 0 "GATE=auto" 'echo "let x = 2" >Packages/GameKit/Sources/Core/A.swift'
check "版数の更新だけなら auto" 0 "GATE=auto" 'perl -pi -e "s/1\\.0\\.0/1.0.1/" project.yml'
check "新ゲームの登録は chairman" 10 "REASON=new_game:GameBModule" 'registry "GameAModule()," "GameBModule(),"'
check "倉庫からの公開（コメントを外す）も新ゲーム" 10 "REASON=new_game:GameZModule" 'registry "GameAModule()," "GameZModule(),"'
check "倉庫に置いたままなら新ゲームではない" 0 "GATE=auto" 'registry "GameAModule()," "// GameZModule()," "// GameYModule(),"'
check "品質チェック済みのモジュールは外れる" 0 "REASON=new_game_checked:GameBModule" 'registry "GameAModule()," "GameBModule(),"' "GameBModule"
check "品質チェック済みでない別の新ゲームは止まる" 10 "REASON=new_game:GameCModule" 'registry "GameAModule()," "GameBModule()," "GameCModule(),"' "GameBModule"
check "外部パッケージの追加は chairman" 10 "money:project.yml の外部パッケージ一覧" \
  'perl -0pi -e "s|\n  GameKit:|\n  Firebase:\n    url: https://example.invalid/fb\n  GameKit:|" project.yml'
check "GameKit 以外の製品の追加は chairman" 10 "money:project.yml に外部パッケージの製品を追加" \
  'printf "      - package: GoogleMobileAds\n        product: Other\n" >>project.yml'
check "GameKit の製品の追加は auto" 0 "GATE=auto" \
  'perl -0pi -e "s|        product: GameA\n|        product: GameA\n      - package: GameKit\n        product: GameB\n|" project.yml'
check "Package.resolved の変更は chairman" 10 "money:Config/Package.resolved" 'echo "{\"v\":2}" >Config/Package.resolved'
check "広告設定の変更は chairman" 10 "money:App/AdConfig.swift" 'echo "let unit = 1" >App/AdConfig.swift'
check "Package.swift の外部依存の追加は chairman" 10 "money:Package.swift" \
  'perl -0pi -e "s|    targets: \\[|    dependencies: [.package(url: \"https://example.invalid/x\", from: \"1.0.0\")],\n    targets: [|" Packages/GameKit/Package.swift'
check "Package.swift の内部ターゲット追加は auto" 0 "GATE=auto" \
  'perl -0pi -e "s|        .target\\(name: \"GameA\"\\),\n|        .target(name: \"GameA\"),\n        .target(name: \"GameB\"),\n|" Packages/GameKit/Package.swift'
check "課金のコードは chairman" 10 "money:課金・通信" 'echo "import StoreKit" >>Packages/GameKit/Sources/Core/A.swift'
check "通信のコードは chairman" 10 "money:課金・通信" 'echo "let s = URLSession.shared" >>Packages/GameKit/Sources/Core/A.swift'
check "コメントの URL は数えない" 0 "GATE=auto" 'echo "// 経緯: https://example.invalid/issue" >>Packages/GameKit/Sources/Core/A.swift'
check "品質チェック済みでもお金の理由は外れない" 10 "money:" \
  'registry "GameAModule()," "GameBModule()," && echo "let s = URLSession.shared" >>Packages/GameKit/Sources/Core/A.swift' "GameBModule"

# 判定できないときは止める側（終了コード 1）
git checkout -q main
bash "$TARGET" main no-such-branch >/dev/null 2>&1
[ $? = 1 ] && ok "存在しない ref は 1（止める側）" || ng "存在しない ref は 1（止める側）"
bash "$TARGET" >/dev/null 2>&1
[ $? = 1 ] && ok "引数なしは 1" || ng "引数なしは 1"

echo "release-gate: $PASS 件成功 / $FAIL 件失敗"
[ "$FAIL" = 0 ]
