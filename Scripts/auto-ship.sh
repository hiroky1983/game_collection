#!/bin/bash
# 自動出荷（会長決裁 2026-12-17「新ゲームが入った版だけ品質チェック、お金が発生するもの以外は自動」）。
# 当番（ai-duty-prompt.md 2.5）が、版数の更新と検査を終えた release ブランチについて呼ぶ。
#
#   bash Scripts/auto-ship.sh gate   X.Y.Z          関所の判定だけ（release-gate.sh に品質チェック済みの印を足して呼ぶ）
#   bash Scripts/auto-ship.sh start  X.Y.Z ISSUE    事前確認のあと、出荷の本体（run）を切り離して起動してすぐ戻る
#   bash Scripts/auto-ship.sh confirm-pending      当番用: 確認待ちの版に会長の「提出OK」があれば提出を起動
#   bash Scripts/auto-ship.sh run    X.Y.Z ISSUE    本体: TestFlight へ上げ（ship-beta.sh）→ 提出（fastlane submit_review）
#   bash Scripts/auto-ship.sh submit X.Y.Z ISSUE    確認待ちで止めた版を、会長が手で提出に進める（最初の試し用）
#   bash Scripts/auto-ship.sh testflight-notes X.Y.Z TestFlight の「テスト内容」（run が渡すもの）を表示するだけ
#
# ISSUE はマイルストーン vX.Y.Z の `ops:chairman` Issue（`[vX.Y.Z]【会長操作依頼】…`）の番号。結果はそこへコメントする。
#
# 設定は Scripts/auto-ship/config.json（enabled・confirm_before_submit・段階的リリース・連続却下の上限・品質チェック済み）、
# 「新機能」欄の文言は Scripts/auto-ship/release-notes.json、提出の lane は Scripts/auto-ship/fastlane/Fastfile。
# confirm_before_submit が true の間は、TestFlight へ上げて提出の計画を出したところで止まる（何も提出しない）。
# 状態は ~/.asobiba-duty/auto-ship/state.json（版ごとの進み・連続却下の回数・止めた理由）。
# Scripts/auto-ship-watch.py が審査結果とクラッシュを見て、ここを更新する（2回続けて却下で自動出荷を止める）。
#
# お金に関わる操作（課金・広告・サーバー・契約）はしない。提出に使う ASC の API キーは、専用の
# ~/.appstoreconnect/asc-key-auto.json があればそれ、無ければ TestFlight と同じ既存の ~/.appstoreconnect/asc-key.json。
# どちらのキーでも、ユーザー・契約・支払いには触れない。
#
# 終了コード（start）: 0 = 起動した / 3 = 自動出荷が止めてある / 4 = この版はもう走った・走っている /
#                     5 = 自動提出用の API キーが無い / 1 = その他の失敗（どれも当番は従来の会長依頼に戻る）
set -uo pipefail

REPO_SLUG="hiroky1983/game_collection"
TRUSTED_CHAIRMAN="${AUTO_SHIP_CHAIRMAN:-hiroky1983}"
SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SELF_DIR/.." && pwd)"
CONFIG="${AUTO_SHIP_CONFIG:-$ROOT/Scripts/auto-ship/config.json}"
NOTES="${AUTO_SHIP_NOTES:-$ROOT/Scripts/auto-ship/release-notes.json}"
HOME_DIR="${AUTO_SHIP_HOME:-$HOME/.asobiba-duty/auto-ship}"
STATE="$HOME_DIR/state.json"
LOCK="$HOME_DIR/lock"
CLONE="$HOME_DIR/repo"   # 出荷する release ブランチを置く専用クローン
OPS="$HOME_DIR/ops"      # 起動時点の main（自動出荷の仕組み）を置く、同じクローンの作業ツリー
# 提出に使う ASC の API キー。専用のキー（asc-key-auto.json）が無ければ、TestFlight へ上げるのに使っている
# 既存の Admin キー（asc-key.json）をそのまま使う（会長決裁 2026-12-17「キーを移動・コピーしない」）。
# 中身はここでは読まない。fastlane とクラッシュの見張りが同じ順で探す
if [ -n "${ASOBIBA_ASC_AUTO_KEY_JSON:-}" ]; then
  AUTO_KEY="$ASOBIBA_ASC_AUTO_KEY_JSON"
elif [ -f "$HOME/.appstoreconnect/asc-key-auto.json" ]; then
  AUTO_KEY="$HOME/.appstoreconnect/asc-key-auto.json"
else
  AUTO_KEY="$HOME/.appstoreconnect/asc-key.json"
fi
export ASOBIBA_ASC_AUTO_KEY_JSON="$AUTO_KEY"  # 呼び出す fastlane に同じキーを渡す
LOG_DIR="${AUTO_SHIP_LOG_DIR:-$HOME/Library/Logs/asobiba-ship}"

die() { echo "auto-ship: $*" >&2; exit 1; }
cfg() { jq -r "$1" "$CONFIG" 2>/dev/null; }
now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

state_read() { if [ -f "$STATE" ]; then cat "$STATE"; else echo '{}'; fi; }
# state_update <jq の式> [--arg ...]: 状態を書き換える（書き込み途中で壊さないよう一時ファイル経由）
state_update() {
  local expr="$1"; shift
  mkdir -p "$HOME_DIR"
  state_read | jq "$@" "$expr" >"$STATE.tmp" && mv "$STATE.tmp" "$STATE"
}

valid_version() { printf '%s' "$1" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$'; }

comment() {  # comment <issue> <本文のファイル>
  [ -n "${AUTO_SHIP_NO_COMMENT:-}" ] && { cat "$2"; return 0; }
  gh issue comment "$1" -R "$REPO_SLUG" --body-file "$2" >/dev/null
}

# 会長の品質チェック済みの印。Scripts/auto-ship/config.json の quality_checked と、マイルストーンの ops:chairman Issue に
# 会長が書いた `品質チェック済み: vX.Y.Z @<SHA7>`（その時点の新ゲームをまとめて済みにする）を合わせる。
checked_modules() {  # checked_modules <V> <repo>
  local v="$1" repo="$2" mods sha issues n
  mods=$(jq -r --arg v "$v" '.quality_checked[$v] // [] | .[]' "$CONFIG" 2>/dev/null)
  if [ -z "${AUTO_SHIP_NO_GH:-}" ]; then
    issues=$(gh issue list -R "$REPO_SLUG" --milestone "v$v" --label ops:chairman --state all --limit 50 \
      --json number --jq '.[].number' 2>/dev/null)
    for n in $issues; do
      for sha in $(gh api "repos/$REPO_SLUG/issues/$n/comments?per_page=100" \
        --jq ".[] | select(.user.login == \"$TRUSTED_CHAIRMAN\") | .body" 2>/dev/null \
        | sed -nE "s/^品質チェック済み: v${v//./\\.} @([0-9a-f]{7,40}).*/\1/p"); do
        git -C "$repo" rev-parse -q --verify "$sha^{commit}" >/dev/null 2>&1 || continue
        mods="$mods
$(cd "$repo" && bash "$ROOT/Scripts/release-gate.sh" origin/main "$sha" 2>/dev/null | sed -nE 's/^REASON=new_game:(.*)$/\1/p')"
      done
    done
  fi
  printf '%s\n' "$mods" | grep -v '^$' | sort -u | paste -sd, -
}

gate() {  # gate <V> <repo>: release-gate.sh の出力をそのまま出し、終了コードも引き継ぐ
  local v="$1" repo="$2" checked
  checked=$(checked_modules "$v" "$repo")
  if [ -n "$checked" ]; then
    (cd "$repo" && bash "$ROOT/Scripts/release-gate.sh" --checked "$checked" origin/main "origin/release/v$v")
  else
    (cd "$repo" && bash "$ROOT/Scripts/release-gate.sh" origin/main "origin/release/v$v")
  fi
}

preflight() {  # preflight <V> <SHA>
  local v="$1" sha="$2" st max cur
  [ -f "$CONFIG" ] || { echo "設定ファイルがありません: $CONFIG" >&2; return 1; }
  [ "$(cfg '.enabled')" = "true" ] || { echo "自動出荷は止めてあります（Scripts/auto-ship/config.json の enabled）" >&2; return 3; }
  st=$(state_read)
  if [ -n "$(printf '%s' "$st" | jq -r '.disabled // empty')" ]; then
    echo "自動出荷は止まっています: $(printf '%s' "$st" | jq -r '.disabled')" >&2; return 3
  fi
  max=$(cfg '.max_consecutive_rejections // 2')
  cur=$(printf '%s' "$st" | jq -r '.consecutive_rejections // 0')
  [ "$cur" -lt "$max" ] || { echo "審査の却下が ${cur} 回続いたため止まっています" >&2; return 3; }
  if [ "$(printf '%s' "$st" | jq -r --arg v "$v" --arg s "$sha" \
    '(.versions[$v] // {}) | select(.sha == $s and (.status | IN("running","awaiting_confirm","submitted"))) | "y"')" = "y" ]; then
    echo "v$v @${sha:0:7} はもう走った・走っています" >&2; return 4
  fi
  if [ -d "$LOCK" ] && kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null; then
    echo "別の自動出荷が走っています" >&2; return 4
  fi
  [ -f "$AUTO_KEY" ] || { echo "自動提出用の API キーがありません: ${AUTO_KEY}" >&2; return 5; }
  return 0
}

# 本体（run）は当番の作業ツリーではなく、ここに置いた main の写しから動かす。当番の作業ツリーは当番が
# 終わると片付けられるため、切り離した本体の足元が消えないようにする
prepare_ops() {
  if [ ! -d "$CLONE/.git" ]; then
    mkdir -p "$HOME_DIR"
    gh repo clone "$REPO_SLUG" "$CLONE" >/dev/null 2>&1 || return 1
  fi
  git -C "$CLONE" fetch -q origin main || return 1
  if [ ! -e "$OPS/.git" ]; then
    git -C "$CLONE" worktree add -q --detach "$OPS" origin/main || return 1
  else
    git -C "$OPS" checkout -q --detach origin/main && git -C "$OPS" reset -q --hard origin/main || return 1
  fi
}

prepare_clone() {  # prepare_clone <V>: 専用クローンを release/vV の最新にする（当番の作業ツリーには触らない）
  local v="$1"
  if [ ! -d "$CLONE/.git" ]; then
    mkdir -p "$HOME_DIR"
    gh repo clone "$REPO_SLUG" "$CLONE" >/dev/null 2>&1 || return 1
  fi
  git -C "$CLONE" fetch -q origin main "release/v$v" || return 1
  git -C "$CLONE" checkout -q -B "release/v$v" "origin/release/v$v" || return 1
  git -C "$CLONE" reset -q --hard "origin/release/v$v" && git -C "$CLONE" clean -qfd
}

build_number() { sed -nE 's/^[[:space:]]*CURRENT_PROJECT_VERSION:[[:space:]]*"?([0-9]+)"?.*/\1/p' "$1/project.yml" | head -1; }

# 審査に出した版を凍結する（ai-duty-prompt.md 3.5 と同じ。提出した中身を後から変えない）
freeze() {  # freeze <V> <SHA>
  local v="$1" sha="$2"
  git -C "$CLONE" tag -f "v$v-submitted" "$sha" && git -C "$CLONE" push -q origin "v$v-submitted" || return 1
  echo '{"required_status_checks":null,"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null,"lock_branch":true}' \
    | gh api -X PUT "repos/$REPO_SLUG/branches/release%2Fv$v/protection" --input - >/dev/null
}

# 提出の lane を呼ぶ。dry_run は "true" / "false"
submit_lane() {  # submit_lane <V> <B> <dry_run> <default_notes> <plan_out> <log>
  local phased
  phased=$(cfg '.phased_release // true')
  (cd "$ROOT/Scripts/auto-ship" && export LANG="${LANG:-en_US.UTF-8}" LC_ALL="${LC_ALL:-en_US.UTF-8}" \
    BUNDLE_GEMFILE="$ROOT/Gemfile" \
    && bundle exec fastlane ios submit_review version:"$1" build:"$2" dry_run:"$3" default_notes:"$4" \
       phased:"$phased" notes_file:"$NOTES" plan_out:"$5") >>"$6" 2>&1
}

# TestFlight の「テスト内容」（fastlane beta の TESTFLIGHT_CHANGELOG）。手作業の出荷では、その版の release ブランチへ
# マージした PR から作って渡していた（docs/ai-devops.md「配信」）。自動出荷でも同じものを作る（会長指示 2026-12-18
# 「ローカルで回していたときと同じ運用を」）。版数更新と、前の版からの取り込み PR は変更ではないので載せない。
# TestFlight の上限（4000 文字）に収まらない分は件数だけ書く。取れなければ何も出さない（空のまま上げる）。
testflight_notes() {  # testflight_notes <V>
  local v="$1" pulls p page
  if [ -n "${AUTO_SHIP_PULLS_JSON:-}" ]; then
    pulls=$(cat "$AUTO_SHIP_PULLS_JSON") || return 1
  else
    # 最後のページ（100 件未満）まで読む。件数と「ほか N 件」が欠けないように、切り詰めは全部読んでから行う
    pulls='[]'
    page=1
    while :; do
      p=$(gh api "repos/$REPO_SLUG/pulls?state=closed&base=release/v$v&per_page=100&page=$page" 2>/dev/null) || return 1
      pulls=$(printf '%s\n%s\n' "$pulls" "$p" | jq -s 'add') || return 1
      [ "$(printf '%s' "$p" | jq 'length')" -lt 100 ] && break
      page=$((page + 1))
      [ "$page" -le 50 ] || return 1
    done
  fi
  printf '%s' "$pulls" | jq -r --arg v "$v" '
    [ .[] | select(.merged_at != null)
          | select((.head.ref // "") | test("^chore/(release-version-|merge-)") | not)
          | { at: .merged_at,
              line: ("- " + (.title
                       | sub("^\\[v[0-9]+\\.[0-9]+\\.[0-9]+\\] *"; "")
                       | sub("^[a-z]+(\\([^)]*\\))?!?: *"; "")
                       | sub(" *[（(]#[0-9]+[）)] *$"; ""))
                     + "（#" + (.number | tostring) + "）") } ]
    | sort_by(.at) | map(.line)
    | if length == 0 then empty else
        . as $all
        | (reduce $all[] as $l ({out: [], len: 0, full: false};
             if (.full | not) and .len + ($l | length) + 1 <= 3700
             then .out += [$l] | .len += ($l | length) + 1
             else .full = true end)) as $r
        | ["v\($v) で変わったところ（\($all | length) 件）"] + $r.out
          + (if ($r.out | length) < ($all | length) then ["ほか \(($all | length) - ($r.out | length)) 件"] else [] end)
        | join("\n")
      end'
}

# fastlane のログから、公開してよい失敗の見出しだけを拾う（リポジトリは公開なので、ログ全体は貼らない）
failure_summary() { grep -E '^\[!\]|user_error|ビルドの処理|新機能欄|できませんでした|ありません' "$1" 2>/dev/null | tail -3 | cut -c1-200; }

run_job() {  # run_job <V> <ISSUE>
  local v="$1" issue="$2" log sha b g dry notes plan body rc tf
  mkdir -p "$LOG_DIR" "$HOME_DIR"
  log="$LOG_DIR/auto-ship-v$v-$(date +%Y%m%d-%H%M%S).log"
  body=$(mktemp); plan=$(mktemp)
  mkdir "$LOCK" 2>/dev/null || { kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null && die "別の自動出荷が走っています"; }
  echo $$ >"$LOCK/pid"
  trap 'rm -rf "$LOCK" "$body" "$plan"' EXIT

  fail() {
    state_update '.versions[$v].status = "failed" | .versions[$v].failed_at = $t | .versions[$v].reason = $r' \
      --arg v "$v" --arg t "$(now)" --arg r "$1"
    { echo "自動出荷: v$v は途中で止まりました（$1）"
      echo
      echo "- 何も提出していません。この版は従来どおり会長の手作業で出せます（実機確認 → fastlane beta → 提出）。"
      echo "- ログ（会長の Mac）: \`$log\`"
      s=$(failure_summary "$log"); [ -n "$s" ] && { echo "- 失敗の見出し:"; printf '%s\n' "$s" | sed 's/^/  - /'; }
    } >"$body"
    comment "$issue" "$body"
    exit 1
  }

  prepare_clone "$v" >>"$log" 2>&1 || fail "release/v$v を取得できませんでした"
  sha=$(git -C "$CLONE" rev-parse HEAD)
  state_update '.versions[$v] = {status: "running", sha: $s, issue: ($i | tonumber), started_at: $t}' \
    --arg v "$v" --arg s "$sha" --arg i "$issue" --arg t "$(now)"

  # 起動から今までに中身が変わっていても、出す直前の中身で関所をもう一度通す
  g=$(gate "$v" "$CLONE" 2>>"$log"); rc=$?
  echo "$g" >>"$log"
  [ "$rc" = 0 ] || fail "関所で会長の確認が必要になりました: $(printf '%s\n' "$g" | sed -n 's/^REASON=//p' | paste -sd' ' -)"
  # 新ゲームの版（品質チェック済み）には既定の「新機能」文言を使わない
  if printf '%s\n' "$g" | grep -q '^REASON=new_game_checked:'; then notes=false; else notes=true; fi

  # TestFlight の「テスト内容」を、この版に入った変更から作って渡す（取れなければ空のまま上げる）
  if [ -z "${TESTFLIGHT_CHANGELOG:-}" ]; then
    tf=$(testflight_notes "$v" 2>>"$log") || tf=""
    [ -n "$tf" ] && export TESTFLIGHT_CHANGELOG="$tf"
    [ -n "$tf" ] || echo "TestFlight のテスト内容を作れなかったため、空のまま上げます" >>"$log"
  fi
  (cd "$CLONE" && bash Scripts/ship-beta.sh) >>"$log" 2>&1 || fail "TestFlight へのアップロードに失敗しました"
  sha=$(git -C "$CLONE" rev-parse HEAD)  # ship-beta.sh が版数更新 PR を取り込んでいることがある
  b=$(build_number "$CLONE")
  [ -n "$b" ] || fail "ビルド番号を読めませんでした"
  state_update '.versions[$v].sha = $s | .versions[$v].build = ($b | tonumber) | .versions[$v].default_notes = ($n == "true")' \
    --arg v "$v" --arg s "$sha" --arg b "$b" --arg n "$notes"

  if [ "$(cfg '.confirm_before_submit')" = "false" ]; then dry=false; else dry=true; fi
  submit_lane "$v" "$b" "$dry" "$notes" "$plan" "$log" || fail "審査への提出（の計画づくり）に失敗しました"

  if [ "$dry" = true ]; then
    state_update '.versions[$v].status = "awaiting_confirm" | .versions[$v].planned_at = $t' --arg v "$v" --arg t "$(now)"
    { echo "自動出荷: v$v @${sha:0:7} を TestFlight へ上げました（ビルド ${b}）。提出の直前で止めています"
      echo
      echo "提出の計画（まだ何も変えていません）:"
      sed 's/^/- /' "$plan"
      echo
      echo "会長の作業: 問題なければ、この Issue に \`提出OK: v$v @${sha:0:7}\` と1行でコメントしてください。次の当番（1時間以内）がこの計画どおり審査に出します。"
      echo "会長の Mac で \`bash Scripts/auto-ship.sh submit $v $issue\` を実行しても同じです。"
    } >"$body"
  else
    freeze "$v" "$sha" >>"$log" 2>&1 || echo "凍結に失敗（仕事7 が公開後に拾う）" >>"$log"
    state_update '.versions[$v].status = "submitted" | .versions[$v].submitted_at = $t' --arg v "$v" --arg t "$(now)"
    { echo "自動出荷: v$v @${sha:0:7}（ビルド ${b}）を審査に出しました"
      echo
      sed 's/^/- /' "$plan"
      echo "- \`v$v-submitted\` タグと lock_branch で凍結しました"
      echo "- 審査の結果とクラッシュは auto-ship-watch.py が見ます（却下が2回続くと自動出荷を止め、クラッシュが増えたら段階的リリースを一時停止します）"
    } >"$body"
  fi
  comment "$issue" "$body"
}

submit_confirmed() {  # submit_confirmed <V> <ISSUE>: 確認待ちの版を会長が提出に進める
  local v="$1" issue="$2" st sha b notes log plan body
  mkdir -p "$HOME_DIR"
  mkdir "$LOCK" 2>/dev/null || { kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null && die "別の自動出荷が走っています"; }
  echo $$ >"$LOCK/pid"
  trap 'rm -rf "$LOCK"' EXIT
  st=$(state_read)
  [ "$(printf '%s' "$st" | jq -r --arg v "$v" '.versions[$v].status // empty')" = "awaiting_confirm" ] \
    || die "v$v は確認待ちではありません（auto-ship.sh run で計画まで進んだ版だけ提出できます）"
  sha=$(printf '%s' "$st" | jq -r --arg v "$v" '.versions[$v].sha')
  b=$(printf '%s' "$st" | jq -r --arg v "$v" '.versions[$v].build')
  notes=$(printf '%s' "$st" | jq -r --arg v "$v" '.versions[$v].default_notes // false')
  prepare_clone "$v" >/dev/null 2>&1 || die "release/v$v を取得できませんでした"
  [ "$(git -C "$CLONE" rev-parse HEAD)" = "$sha" ] \
    || die "計画を作った後に release/v$v が動いています。もう一度 run からやり直してください"
  mkdir -p "$LOG_DIR"
  log="$LOG_DIR/auto-ship-submit-v$v-$(date +%Y%m%d-%H%M%S).log"
  plan=$(mktemp); body=$(mktemp)
  echo "提出します: v$v ビルド ${b}（ログ: ${log}）"
  if ! submit_lane "$v" "$b" false "$notes" "$plan" "$log"; then
    # 当番が1時間ごとに同じ提出を繰り返さないよう、確認待ちから外す（やり直しは会長の手作業か、もう一度 run から）
    state_update '.versions[$v].status = "submit_failed" | .versions[$v].failed_at = $t' --arg v "$v" --arg t "$(now)"
    { echo "自動出荷: v$v の審査への提出に失敗しました。何も提出されていない可能性が高いので、App Store Connect で確かめてください"
      echo
      echo "- ログ（会長の Mac）: \`${log}\`"
      s=$(failure_summary "$log"); [ -n "$s" ] && { echo "- 失敗の見出し:"; printf '%s\n' "$s" | sed 's/^/  - /'; }
    } >"$body"
    comment "$issue" "$body"
    die "提出に失敗しました（ログ: ${log}）"
  fi
  freeze "$v" "$sha" >>"$log" 2>&1 || echo "凍結に失敗しました。ai-duty-prompt.md 3.5 の手順で凍結してください" >&2
  state_update '.versions[$v].status = "submitted" | .versions[$v].submitted_at = $t' --arg v "$v" --arg t "$(now)"
  { echo "自動出荷: 会長の確認のうえ、v$v @${sha:0:7}（ビルド ${b}）を審査に出しました"
    echo
    sed 's/^/- /' "$plan"
    echo "- \`v$v-submitted\` タグと lock_branch で凍結しました"
  } >"$body"
  comment "$issue" "$body"
  rm -f "$plan" "$body"
  echo "提出しました"
}

# 確認待ちの版に、会長の `提出OK: vX.Y.Z @<SHA7>`（計画を作った時点の SHA）が付いていれば提出を切り離して起動する。
# 当番（ai-duty.sh のスロット1）が1時間に1回呼ぶ。SHA が違う・会長以外の書き込み・走っている最中は何もしない
confirm_pending() {
  local st v issue sha bodies
  st=$(state_read)
  for v in $(printf '%s' "$st" | jq -r '.versions // {} | to_entries[] | select(.value.status == "awaiting_confirm") | .key'); do
    valid_version "$v" || continue
    issue=$(printf '%s' "$st" | jq -r --arg v "$v" '.versions[$v].issue // empty')
    sha=$(printf '%s' "$st" | jq -r --arg v "$v" '.versions[$v].sha // empty')
    printf '%s' "$issue" | grep -qE '^[0-9]+$' || continue
    [ "${#sha}" -ge 7 ] || continue
    bodies=$(gh api "repos/$REPO_SLUG/issues/$issue/comments?per_page=100" \
      --jq ".[] | select(.user.login == \"$TRUSTED_CHAIRMAN\") | .body" 2>/dev/null) || continue
    printf '%s\n' "$bodies" | grep -qE "^提出OK: v${v//./\\.} @${sha:0:7}" || continue
    if [ -d "$LOCK" ] && kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null; then
      echo "別の自動出荷が走っているため、v$v の提出は次の回に回します"; continue
    fi
    mkdir -p "$LOG_DIR"
    if [ -n "${AUTO_SHIP_TEST_NO_SPAWN:-}" ]; then echo "SPAWN submit $v $issue"; return 0; fi  # テスト用
    # start と同じく、片付けられうる当番の作業ツリーではなく main の写しから動かす
    prepare_ops >/dev/null 2>&1 || { echo "自動出荷用のクローンを用意できませんでした" >&2; return 1; }
    /usr/bin/perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV or exit 127' /bin/bash "$OPS/Scripts/auto-ship.sh" submit "$v" "$issue" \
      </dev/null >>"$LOG_DIR/auto-ship-runner.log" 2>&1 &
    echo "会長の提出OKを受けて v$v @${sha:0:7} の提出を起動しました（#${issue}）"
    return 0
  done
}

cmd="${1:-}"; V="${2:-}"; ISSUE="${3:-}"
command -v jq >/dev/null || die "jq がありません"
[ -f "$NOTES" ] || [ "$cmd" = preflight ] || [ "$cmd" = gate ] || [ "$cmd" = confirm-pending ] || die "新機能欄の文言のファイルがありません: $NOTES"
case "$cmd" in
  gate)
    valid_version "$V" || die "版の形式が違います: $V"
    git -C "$ROOT" fetch -q origin main "release/v$V" || die "release/v$V を取得できません"
    gate "$V" "$ROOT"
    ;;
  start)
    valid_version "$V" || die "版の形式が違います: $V"
    printf '%s' "$ISSUE" | grep -qE '^[0-9]+$' || die "Issue 番号を指定してください"
    SHA=$(git -C "$ROOT" ls-remote origin "refs/heads/release/v$V" 2>/dev/null | cut -f1)
    [ -n "$SHA" ] || die "release/v$V が見つかりません"
    preflight "$V" "$SHA" || exit $?
    mkdir -p "$HOME_DIR" "$LOG_DIR"
    # 本体は長い（アーカイブ・アップロード・ビルドの処理待ちで1〜2時間）ので、当番を待たせないよう切り離す。
    # setsid で別のプロセスグループにして、当番の終了時の後始末でも止まらないようにする（ai-duty.sh と同じ方法）
    prepare_ops >/dev/null 2>&1 || die "自動出荷用のクローンを用意できませんでした"
    /usr/bin/perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV or exit 127' /bin/bash "$OPS/Scripts/auto-ship.sh" run "$V" "$ISSUE" \
      </dev/null >>"$LOG_DIR/auto-ship-runner.log" 2>&1 &
    echo "自動出荷を起動しました: v$V @${SHA:0:7}（結果は #$ISSUE にコメントされます）"
    ;;
  run)
    valid_version "$V" || die "版の形式が違います: $V"
    printf '%s' "$ISSUE" | grep -qE '^[0-9]+$' || die "Issue 番号を指定してください"
    run_job "$V" "$ISSUE"
    ;;
  submit)
    valid_version "$V" || die "版の形式が違います: $V"
    printf '%s' "$ISSUE" | grep -qE '^[0-9]+$' || die "Issue 番号を指定してください"
    submit_confirmed "$V" "$ISSUE"
    ;;
  confirm-pending)
    confirm_pending
    ;;
  testflight-notes)  # TestFlight の「テスト内容」を表示するだけ（何も変えない）
    valid_version "$V" || die "版の形式が違います: $V"
    testflight_notes "$V"
    ;;
  preflight)  # テスト用: preflight <V> <SHA>
    preflight "$V" "$ISSUE"
    ;;
  *)
    sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
