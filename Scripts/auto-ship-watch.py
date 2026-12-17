#!/usr/bin/env python3
"""自動出荷した版の見張り（会長決裁 2026-12-17・Scripts/auto-ship.sh の後段）。

ai-duty.sh のスロット1が毎回呼び、実際に見に行くのは 1 時間に 1 回まで。見るのは auto-ship.sh が
審査に出した版（~/.asobiba-duty/auto-ship/state.json の versions で status が submitted / live のもの）だけ。

  1. 審査の結果（App Store Connect の版の状態）
     - 却下（REJECTED / METADATA_REJECTED / INVALID_BINARY）: 連続却下の回数を 1 増やす。
       上限（Scripts/auto-ship/config.json の max_consecutive_rejections・既定 2）に達したら自動出荷を止める
       （state.json の disabled。auto-ship.sh の事前確認が以後の版を通さない。戻すのは会長）
     - 公開（READY_FOR_SALE / READY_FOR_DISTRIBUTION）: 連続却下の回数を 0 に戻し、クラッシュの見張りへ
  2. 段階的リリース中のクラッシュ（GA4 の app_exception。Crashlytics が送る）
     - 新しい版の「1 人あたりの app_exception」が、直前の版の ratio 倍（既定 2 倍）を超え、件数が min_events
       （既定 5）以上なら、段階的リリースを一時停止（PAUSED）する。再開・取り下げは会長が判断する
     - 段階的リリースが終わった（COMPLETE）か、公開から 8 日たったら見張りを終える
  どれも Issue（auto-ship.sh に渡した ops:chairman の Issue）へコメントで知らせる。

ASC の書き込みは段階的リリースの一時停止（PATCH）だけで、自動出荷と同じキー（専用の
~/.appstoreconnect/asc-key-auto.json、無ければ既存の asc-key.json）を使う。課金・広告・契約には触れない。
取得に失敗したらその回は何も変えずに終える（ai-duty.sh を止めない。終了コードは常に 0）。

  使い方: python3 Scripts/auto-ship-watch.py [--force]
"""
import datetime
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = "hiroky1983/game_collection"
APP_ID = "6781719499"
API = "https://api.appstoreconnect.apple.com"
HOME_DIR = os.environ.get("AUTO_SHIP_HOME", os.path.expanduser("~/.asobiba-duty/auto-ship"))
STATE = os.path.join(HOME_DIR, "state.json")
STAMP = os.path.join(HOME_DIR, "last-watch")
CONFIG = os.environ.get("AUTO_SHIP_CONFIG", os.path.join(HERE, "auto-ship", "config.json"))
_DEDICATED_KEY = os.path.expanduser("~/.appstoreconnect/asc-key-auto.json")
# 専用のキーが無ければ既存の Admin キーを使う（auto-ship.sh と同じ順）
AUTO_KEY = os.environ.get("ASOBIBA_ASC_AUTO_KEY_JSON") or (
    _DEDICATED_KEY if os.path.exists(_DEDICATED_KEY) else os.path.expanduser("~/.appstoreconnect/asc-key.json"))
INTERVAL_SEC = 55 * 60
WATCH_DAYS = 8

REJECTED = {"REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
LIVE = {"READY_FOR_SALE", "READY_FOR_DISTRIBUTION"}


# ---- 判定（純粋関数。Scripts/tests/test-auto-ship-watch.sh が検証する） ----

def review_step(state, version, store_state, max_rejections, now_iso):
    """審査の状態を 1 版ぶん反映する。state を書き換え、知らせること（(種類, 本文) の list）を返す。"""
    v = state.setdefault("versions", {}).get(version)
    if not v or v.get("status") != "submitted":
        return []
    notes = []
    if store_state in REJECTED:
        n = int(state.get("consecutive_rejections") or 0) + 1
        state["consecutive_rejections"] = n
        v["status"] = "rejected"
        v["rejected_at"] = now_iso
        notes.append(("rejected", "自動出荷: v%s は審査で却下されました（%s）。連続 %d 回目です。"
                      "App Store Connect の Resolution Center で理由を確かめてください。" % (version, store_state, n)))
        if n >= max_rejections:
            state["disabled"] = "審査の却下が %d 回続いた（v%s・%s）" % (n, version, now_iso[:10])
            notes.append(("disabled", "自動出荷を止めました（審査の却下が %d 回続いたため）。次の版からは従来どおり"
                          "会長の実機確認と提出に戻ります。再開するときは会長の Mac の "
                          "~/.asobiba-duty/auto-ship/state.json の disabled を消し、consecutive_rejections を 0 にしてください。" % n))
    elif store_state in LIVE:
        state["consecutive_rejections"] = 0
        v["status"] = "live"
        v["live_at"] = now_iso
        notes.append(("live", "自動出荷: v%s が審査を通り、公開されました。段階的リリース中はクラッシュの増え方を見張ります。" % version))
    return notes


def _vkey(s):
    try:
        return tuple(int(x) for x in s.split("."))
    except ValueError:
        return None


def crash_verdict(stats, new_ver, ratio, min_events):
    """stats: {版: {"exceptions": 件数, "users": 人数}}。新しい版を一時停止すべきかを返す。

    比べる相手は、新しい版より小さい版のうち利用者のいる最大の版。比べられないとき・件数が少ないときは止めない。
    """
    new = stats.get(new_ver) or {}
    ne, nu = int(new.get("exceptions") or 0), int(new.get("users") or 0)
    nk = _vkey(new_ver)
    prevs = [k for k, s in stats.items()
             if k != new_ver and _vkey(k) and nk and _vkey(k) < nk and int(s.get("users") or 0) > 0]
    res = {"pause": False, "new_exceptions": ne, "new_users": nu, "prev": None}
    if ne < min_events or nu == 0 or not prevs:
        return res
    prev = max(prevs, key=_vkey)
    pe, pu = int(stats[prev].get("exceptions") or 0), int(stats[prev]["users"])
    res.update(prev=prev, prev_exceptions=pe, prev_users=pu)
    new_rate, prev_rate = ne / nu, pe / pu
    res["new_rate"], res["prev_rate"] = new_rate, prev_rate
    res["pause"] = new_rate > ratio * prev_rate
    return res


def watch_over(v, phased_state, now):
    """クラッシュの見張りを終えるか（段階的リリースが終わった・公開から WATCH_DAYS 日たった）。"""
    if phased_state in ("COMPLETE",):
        return True
    live_at = v.get("live_at")
    if not live_at:
        return False
    try:
        t = datetime.datetime.strptime(live_at, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=datetime.timezone.utc)
    except ValueError:
        return False
    return now - t > datetime.timedelta(days=WATCH_DAYS)


# ---- 外とのやりとり ----

def _aso_module():
    spec = importlib.util.spec_from_file_location("aso_daily", os.path.join(HERE, "aso-daily.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    mod.KEY_JSON = AUTO_KEY  # JWT は自動出荷と同じキーで作る
    return mod


class Asc:
    def __init__(self, mod):
        self.mod = mod

    def call(self, method, path, body=None):
        req = urllib.request.Request(API + path, method=method,
                                     data=json.dumps(body).encode() if body is not None else None,
                                     headers={"Authorization": "Bearer " + self.mod.make_jwt(),
                                              "Content-Type": "application/json", "Accept": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                raw = resp.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            raise RuntimeError("ASC API が HTTP %d を返しました（%s %s）" % (e.code, method, path.split("?")[0]))

    def version(self, ver):
        r = self.call("GET", "/v1/apps/%s/appStoreVersions?filter[versionString]=%s&filter[platform]=IOS&limit=1"
                      % (APP_ID, ver))
        d = (r.get("data") or [None])[0]
        if not d:
            return None, None
        a = d.get("attributes") or {}
        return d["id"], a.get("appVersionState") or a.get("appStoreState")

    def phased(self, version_id):
        try:
            r = self.call("GET", "/v1/appStoreVersions/%s/appStoreVersionPhasedRelease" % version_id)
        except RuntimeError:
            return None, None
        d = r.get("data")
        if not d:
            return None, None
        return d["id"], (d.get("attributes") or {}).get("phasedReleaseState")

    def pause(self, phased_id):
        self.call("PATCH", "/v1/appStoreVersionPhasedReleases/%s" % phased_id,
                  {"data": {"type": "appStoreVersionPhasedReleases", "id": phased_id,
                            "attributes": {"phasedReleaseState": "PAUSED"}}})


def ga4_stats(mod, days=3):
    end = datetime.date.today()
    start = end - datetime.timedelta(days=days)
    dr = [{"startDate": start.isoformat(), "endDate": end.isoformat()}]
    tok = mod.google_token(mod.GA4_SCOPE)
    ex = mod.ga4_run(tok, {"dateRanges": dr, "dimensions": [{"name": "appVersion"}],
                           "metrics": [{"name": "eventCount"}],
                           "dimensionFilter": {"filter": {"fieldName": "eventName",
                                                          "stringFilter": {"value": "app_exception"}}}})
    us = mod.ga4_run(tok, {"dateRanges": dr, "dimensions": [{"name": "appVersion"}],
                           "metrics": [{"name": "activeUsers"}]})
    stats = {}
    for rep, key in ((ex, "exceptions"), (us, "users")):
        for row in rep.get("rows") or []:
            ver = row["dimensionValues"][0]["value"]
            stats.setdefault(ver, {"exceptions": 0, "users": 0})[key] = int(float(row["metricValues"][0]["value"]))
    return stats


def comment(issue, body):
    if not issue:
        print(body)
        return
    subprocess.run(["gh", "issue", "comment", str(issue), "-R", REPO, "--body-file", "-"],
                   input=body.encode(), capture_output=True, timeout=60)


def load_json(path, default):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save_state(state):
    os.makedirs(HOME_DIR, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=HOME_DIR, prefix=".state-")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(state, f, ensure_ascii=False, indent=2)
    os.replace(tmp, STATE)


def main(argv):
    force = "--force" in argv
    state = load_json(STATE, {})
    targets = [k for k, v in (state.get("versions") or {}).items() if v.get("status") in ("submitted", "live")]
    if not targets:
        return 0
    if not force and os.path.exists(STAMP) and time.time() - os.path.getmtime(STAMP) < INTERVAL_SEC:
        return 0
    os.makedirs(HOME_DIR, exist_ok=True)
    with open(STAMP, "w") as f:
        f.write(str(int(time.time())))
    if not os.path.exists(AUTO_KEY):
        print("auto-ship-watch: 自動出荷用の API キーが無いため見送り", file=sys.stderr)
        return 0
    cfg = load_json(CONFIG, {})
    max_rej = int(cfg.get("max_consecutive_rejections") or 2)
    cp = cfg.get("crash_pause") or {}
    ratio, min_events = float(cp.get("ratio") or 2.0), int(cp.get("min_events") or 5)
    now = datetime.datetime.now(datetime.timezone.utc)
    now_iso = now.strftime("%Y-%m-%dT%H:%M:%SZ")
    try:
        mod = _aso_module()
        asc = Asc(mod)
    except Exception as e:  # noqa: BLE001 — 見張りは当番を止めない
        print("auto-ship-watch: 準備に失敗（%s）" % e, file=sys.stderr)
        return 0

    stats = None
    for ver in sorted(targets, key=lambda k: _vkey(k) or ()):
        v = state["versions"][ver]
        try:
            vid, st = asc.version(ver)
        except Exception as e:  # noqa: BLE001
            print("auto-ship-watch: v%s の状態を取れない（%s）" % (ver, e), file=sys.stderr)
            continue
        if v.get("status") == "submitted" and st:
            for _, body in review_step(state, ver, st, max_rej, now_iso):
                comment(v.get("issue"), body)
            save_state(state)
        if v.get("status") != "live" or not vid:
            continue
        pid, pst = asc.phased(vid)
        if watch_over(v, pst, now):
            v["status"] = "done"
            save_state(state)
            continue
        if pst != "ACTIVE" or v.get("paused_at"):
            continue
        try:
            if stats is None:
                stats = ga4_stats(mod)
        except Exception as e:  # noqa: BLE001
            print("auto-ship-watch: GA4 を読めない（%s）" % e, file=sys.stderr)
            continue
        verdict = crash_verdict(stats, ver, ratio, min_events)
        if not verdict["pause"]:
            continue
        try:
            asc.pause(pid)
        except Exception as e:  # noqa: BLE001
            comment(v.get("issue"), "自動出荷: v%s のクラッシュが増えています（1 人あたり %.3f 件・前の版 v%s は %.3f 件）。"
                    "段階的リリースの一時停止を試みましたが失敗しました（%s）。App Store Connect で一時停止を検討してください。"
                    % (ver, verdict["new_rate"], verdict["prev"], verdict["prev_rate"], e))
            continue
        v["paused_at"] = now_iso
        save_state(state)
        comment(v.get("issue"), "自動出荷: v%s のクラッシュが増えたため、段階的リリースを一時停止しました。\n\n"
                "- 直近 3 日の app_exception: v%s は %d 件・%d 人（1 人あたり %.3f 件）、前の版 v%s は %d 件・%d 人（%.3f 件）\n"
                "- 再開するか取り下げるかは会長の判断です（App Store Connect の段階的リリースから再開できます）"
                % (ver, ver, verdict["new_exceptions"], verdict["new_users"], verdict["new_rate"],
                   verdict["prev"], verdict["prev_exceptions"], verdict["prev_users"], verdict["prev_rate"]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
