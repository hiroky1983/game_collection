#!/bin/bash
# auto-ship-watch.py（自動出荷した版の見張り・会長決裁 2026-12-17）の判定の検証。
#
# 「却下が2回続いたら自動出荷を止める」「クラッシュが前の版の2倍を超えたら段階的リリースを一時停止する」が
# 見張りの約束なので、数え方（同じ版を二重に数えない・公開で 0 に戻す）と、件数が少ないときに止めないことを固定する。
# App Store Connect・GA4 には繋がない（純粋関数だけを呼ぶ）。
#
# 使い方: bash Scripts/tests/test-auto-ship-watch.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY="${PYTHON:-python3}"

"$PY" -I -B - "$SCRIPT_DIR/../auto-ship-watch.py" <<'EOF'
import datetime
import importlib.util
import sys

spec = importlib.util.spec_from_file_location("watch", sys.argv[1])
w = importlib.util.module_from_spec(spec)
spec.loader.exec_module(w)

passed = failed = 0


def check(desc, cond):
    global passed, failed
    if cond:
        passed += 1
        print("  ok   - " + desc)
    else:
        failed += 1
        print("  NG   - " + desc)


T = "2026-12-20T00:00:00Z"

# 審査の結果
s = {"versions": {"1.2.0": {"status": "submitted", "issue": 1}}}
n = w.review_step(s, "1.2.0", "WAITING_FOR_REVIEW", 2, T)
check("審査待ちは何も変えない", n == [] and s["versions"]["1.2.0"]["status"] == "submitted")
n = w.review_step(s, "1.2.0", "REJECTED", 2, T)
check("1 回目の却下は数えるが止めない",
      s["consecutive_rejections"] == 1 and "disabled" not in s and [k for k, _ in n] == ["rejected"])
n = w.review_step(s, "1.2.0", "REJECTED", 2, T)
check("同じ版の却下を二重に数えない", s["consecutive_rejections"] == 1 and n == [])
s["versions"]["1.2.1"] = {"status": "submitted"}
n = w.review_step(s, "1.2.1", "METADATA_REJECTED", 2, T)
check("2 回続けて却下で止める", s["consecutive_rejections"] == 2 and "disabled" in s
      and [k for k, _ in n] == ["rejected", "disabled"])
s = {"consecutive_rejections": 1, "versions": {"1.3.0": {"status": "submitted"}}}
n = w.review_step(s, "1.3.0", "READY_FOR_SALE", 2, T)
check("公開されたら連続却下を 0 に戻す",
      s["consecutive_rejections"] == 0 and s["versions"]["1.3.0"]["status"] == "live" and [k for k, _ in n] == ["live"])
s = {"versions": {"1.3.0": {"status": "submitted"}}}
w.review_step(s, "1.3.0", "READY_FOR_DISTRIBUTION", 2, T)
check("新しい状態名（READY_FOR_DISTRIBUTION）も公開と読む", s["versions"]["1.3.0"]["status"] == "live")
s = {"versions": {"1.3.0": {"status": "awaiting_confirm"}}}
check("提出していない版（確認待ち）は数えない", w.review_step(s, "1.3.0", "REJECTED", 2, T) == [])

# クラッシュ
st = {"1.3.0": {"exceptions": 30, "users": 100}, "1.2.0": {"exceptions": 10, "users": 1000}, "1.1.0": {"exceptions": 0, "users": 5}}
r = w.crash_verdict(st, "1.3.0", 2.0, 5)
check("前の版の 2 倍を超えたら止める（比べる相手は直前の版）", r["pause"] and r["prev"] == "1.2.0")
st = {"1.3.0": {"exceptions": 3, "users": 10}, "1.2.0": {"exceptions": 1, "users": 1000}}
check("件数が少ないうちは止めない", not w.crash_verdict(st, "1.3.0", 2.0, 5)["pause"])
st = {"1.3.0": {"exceptions": 15, "users": 1000}, "1.2.0": {"exceptions": 10, "users": 1000}}
check("1.5 倍なら止めない", not w.crash_verdict(st, "1.3.0", 2.0, 5)["pause"])
st = {"1.3.0": {"exceptions": 10, "users": 100}}
check("比べる版が無ければ止めない", not w.crash_verdict(st, "1.3.0", 2.0, 5)["pause"])
st = {"1.3.0": {"exceptions": 10, "users": 100}, "1.4.0": {"exceptions": 0, "users": 50}}
check("新しい版より大きい版とは比べない", not w.crash_verdict(st, "1.3.0", 2.0, 5)["pause"])
st = {"1.10.0": {"exceptions": 50, "users": 100}, "1.9.0": {"exceptions": 1, "users": 100}, "1.2.0": {"exceptions": 90, "users": 100}}
r = w.crash_verdict(st, "1.10.0", 2.0, 5)
check("版の大小は数字で比べる（1.10 > 1.9）", r["prev"] == "1.9.0" and r["pause"])
st = {"1.3.0": {"exceptions": 6, "users": 100}, "1.2.0": {"exceptions": 0, "users": 1000}}
check("前の版がクラッシュ 0 なら、件数がそろえば止める", w.crash_verdict(st, "1.3.0", 2.0, 5)["pause"])

# 見張りの終わり
now = datetime.datetime(2026, 12, 30, tzinfo=datetime.timezone.utc)
check("段階的リリースが終われば見張りを終える", w.watch_over({"live_at": T}, "COMPLETE", now))
check("公開から 8 日たてば見張りを終える", w.watch_over({"live_at": "2026-12-20T00:00:00Z"}, "ACTIVE", now))
check("公開から 3 日なら続ける", not w.watch_over({"live_at": "2026-12-27T00:00:00Z"}, "ACTIVE", now))

print("auto-ship-watch: %d 件成功 / %d 件失敗" % (passed, failed))
sys.exit(1 if failed else 0)
EOF
