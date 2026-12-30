#!/bin/bash
# 夜間ワークフロー（nightly-gamekit-full.yml・nightly-shogi-selfplay.yml）が schedule で赤になったら
# Issue を 1 本起票する（#3077）。
#
# 経緯: schedule の実行は PR に紐づかないため、PR の CI のように赤が当番の PR 消化に載らない。
# 失敗に気づく経路が GitHub 既定のメール通知（会長の受信箱）しか無かった。
#
# 動き: 各ワークフローの main の最新の schedule 実行を 1 件読み、conclusion が failure / startup_failure / timed_out のときだけ、
#   run URL と `gh run view --log-failed` の先頭を書いた Issue を起票する（ランナー未確保の再試行ジョブで回復した run は除く）。同じ run（databaseId）では
#   二重に起票しない（本文の `nightly-run-id: <id>` を検索で確かめる）。success に戻ったら何もしない
#   （Issue は開発当番が通常の手順で直して閉じる）。
#
# gh の失敗は終了コード 0 のまま標準エラーに 1 行ずつ残す（当番を止めず、起票できなかった理由を追えるように・#3137）。
#
# 呼び出し: ai-duty.sh のスロット1が毎回（仕事14 の自動ハンコの直後に）呼ぶ。失敗しても当番を止めない。
# 使い方: Scripts/check-nightly-failures.sh
#   環境変数: NIGHTLY_MILESTONE_CMD（積み先を出すコマンド。既定は同ディレクトリの pick-issue-milestone.sh）
set -uo pipefail

REPO="hiroky1983/game_collection"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MILESTONE_CMD="${NIGHTLY_MILESTONE_CMD:-bash $SCRIPT_DIR/pick-issue-milestone.sh}"
# 監視対象。schedule: を持つワークフローを足したらここも更新する（tests/test-check-nightly-failures.sh が一致を検査する）
WORKFLOWS=(nightly-gamekit-full.yml nightly-shogi-selfplay.yml)

warn() { echo "check-nightly-failures: $*" >&2; }
# 複数行の gh のエラーを 1 行にまとめる
oneline() { tr '\n' ' ' <<<"$1" | sed 's/ *$//'; }

for wf in "${WORKFLOWS[@]}"; do
  run=$(gh run list -R "$REPO" --workflow "$wf" --branch main --event schedule --limit 1 \
    --json conclusion,databaseId,url --jq '.[0] // empty | "\(.conclusion)\t\(.databaseId)\t\(.url)"' 2>&1) \
    || { warn "$wf: gh run list が失敗したため検査できませんでした: $(oneline "$run")"; continue; }
  [ -n "$run" ] || continue
  IFS=$'\t' read -r conclusion id url <<<"$run"
  # failure のほか、ワークフローが動き出せなかった startup_failure（構文エラー等）と timed_out も壊れている印（#3349）。
  # cancelled は手動中止・concurrency による置き換えで普通に起きる（実測: 直近 300 run の 44 件が cancelled）ので除く。
  # timed_out は実測 0 件（ジョブの timeout-minutes 超過は run の conclusion が failure になる見込み）だが、API 上の値なので含めておく
  case "$conclusion" in failure|startup_failure|timed_out) ;; *) continue ;; esac

  # ランナー未確保の再試行（`<job>-retry`・#3617 / #3623）で回復した run は起票しない。最初の job が cancelled のまま残るため、
  # 再試行が成功しても run 全体は failure になりうる。success / skipped 以外の job がすべて「ステップが 1 つも走らずに cancelled で、
  # 対の -retry が success」のときだけ回復とみなす（timeout-minutes 超過も cancelled になるが、ステップがあるので起票する）。job を読めないときは見送らず起票する（本当の赤を落とさない）
  if ! recovered=$(gh run view "$id" -R "$REPO" --json jobs --jq '.jobs as $all
    | [$all[] | select(.conclusion != "success" and .conclusion != "skipped")] as $bad
    | ($bad | length) > 0 and all($bad[]; .conclusion == "cancelled" and (.steps | length) == 0
        and ((.name + "-retry") as $retry | any($all[]; .name == $retry and .conclusion == "success")))' 2>&1); then
    warn "$wf: 再試行の確認(gh run view)が失敗しました: $(oneline "$recovered")"
    recovered=""
  fi
  [ "$recovered" = true ] && continue

  found=$(gh issue list -R "$REPO" --state all --search "nightly-run-id: $id in:body" --json number --jq 'length' 2>&1) \
    || { warn "$wf: 起票済みの確認(gh issue list)が失敗したため見送りました: $(oneline "$found")"; continue; }
  [ "${found:-0}" = 0 ] || continue

  failed=$(gh run view "$id" -R "$REPO" --log-failed 2>/dev/null | head -20)
  milestone=$($MILESTONE_CMD 2>/dev/null) || milestone=""
  title="運用: 夜間ワークフロー ${wf%.yml} が schedule で失敗"
  [ -n "$milestone" ] && title="[$milestone] $title"
  body=$(printf '%s\n' \
    "## 概要" \
    "夜間ワークフロー \`$wf\` の main の schedule 実行が失敗しました（#3077 の検知）。" \
    "" \
    "- run: $url" \
    "- nightly-run-id: $id" \
    "" \
    "## 落ちたログの先頭（\`gh run view --log-failed\`）" \
    '```' \
    "${failed:-（ログを取得できませんでした。run を開いて確認してください）}" \
    '```' \
    "" \
    "## 受け入れ条件" \
    "- 原因を直し、次の夜間（または workflow_dispatch）が success になる" \
    "" \
    "自動ハンコの区分: 不具合")
  args=(issue create -R "$REPO" --title "$title" --body "$body" --label bug --label ai:proposed --label stamp:auto)
  [ -n "$milestone" ] && args+=(--milestone "$milestone")
  out=$(gh "${args[@]}" 2>&1) \
    || warn "$wf: run $id の Issue を起票できませんでした(gh issue create): $(oneline "$out")"
done
exit 0
