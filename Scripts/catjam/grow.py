#!/usr/bin/env python3
"""ねこのおでかけの 5 面を「面ごとに盤が大きくなる」並びで選ぶ（会長 2026-12-19: 難易度で盤面が同じ大きさなのが
気になるので、盤面の大きさ自体を増やしてほしい）。

climb.py / mine.py が貯めた候補（pool_*.jsonl）から、次の並びで 1 面ずつ選び、stages.json に書く。

    1 面 4×4 居間（猫とのれんだけ・毛色 3 つまで）  10 手前後
    2 面 5×5 居間
    3 面 6×6 縁側（ぐっすり猫。寝ていなければ解き方が変わる）
    4 面 7×7 縁側
    5 面 8×8 お座敷（子ねこ）                    8×8 の候補で一番手数の多い面

2〜4 面の手数は 1 面と 5 面の間をほぼ等しく割った所に一番近い面。どの面も猫どうしの譲り合いが要る（yielding ≥ 1）。

    python3 Scripts/catjam/grow.py && python3 Scripts/catjam/emit_swift.py
"""
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent

# (面, 部屋, 候補の tier, 大きさ, 仕掛け)
PLAN = [
    (1, 0, ["r1a", "r1b"], (4, 4), "plain"),
    (2, 0, ["r1c", "r1d"], (5, 5), "plain"),
    (3, 1, ["c2", "r2b", "r2c"], (6, 6), "sleeper"),
    (4, 1, ["c2"], (7, 7), "sleeper"),
    (5, 2, ["c4"], (8, 8), "kitten"),
]
FIRST = 10


def load(tiers, size, gimmick):
    out = []
    for tier in tiers:
        path = HERE / f"pool_{tier}.jsonl"
        if not path.exists():
            continue
        for line in path.read_text(encoding="utf-8").splitlines():
            entry = json.loads(line)
            if (entry["width"], entry["height"]) != size or entry.get("yielding", 0) < 1:
                continue
            sleepers, kittens = bool(entry.get("sleepers")), entry.get("kittens", 0) > 0
            if gimmick == "plain" and (sleepers or kittens):
                continue
            if gimmick == "sleeper" and (not sleepers or kittens or entry.get("sleepCost", 0) <= 0):
                continue
            if gimmick == "kitten" and not kittens:
                continue
            out.append(entry)
    return out


def main():
    pools = {number: load(tiers, size, gimmick) for number, _, tiers, size, gimmick in PLAN}
    for number, pool in pools.items():
        if not pool:
            raise SystemExit(f"{number} 面の候補がない")
    last = max(pools[5], key=lambda e: (e["minimum"], e["yielding"]))
    targets = {1: FIRST, 5: last["minimum"]}
    for number in (2, 3, 4):
        targets[number] = round(FIRST + (last["minimum"] - FIRST) * (number - 1) / 4)
    out, previous = [], 0
    for number, room, _, _, gimmick in PLAN:
        pool = [e for e in pools[number] if e["minimum"] > previous]
        if number == 1:
            pool = [e for e in pool if e["coats"] <= 3]
        if number == 5:
            chosen = last
        else:
            chosen = min(pool, key=lambda e: (abs(e["minimum"] - targets[number]), -e["yielding"], -e["coats"]))
        previous = chosen["minimum"]
        out.append({
            "number": number,
            "minimum": chosen["minimum"],
            "isRest": False,
            "room": room,
            "rows": chosen["rows"],
            "doors": chosen["doors"],
            "sleepers": chosen.get("sleepers", []),
            "source": chosen["tier"],
        })
    if any(a["minimum"] >= b["minimum"] for a, b in zip(out, out[1:])):
        raise SystemExit("手数が面ごとに伸びていない: " + ", ".join(str(s["minimum"]) for s in out))
    (HERE / "stages.json").write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("stages.json:", ", ".join(f'{s["number"]}面 {len(s["rows"][0])}×{len(s["rows"])} {s["minimum"]}手' for s in out))


if __name__ == "__main__":
    main()
