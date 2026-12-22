#!/usr/bin/env python3
"""ねこのおでかけの 5 面を「面ごとに盤が大きくなる」並びで選ぶ（会長 2026-12-19: 盤面の大きさ自体を増やしてほしい。
2026-12-20: 8×8 だと少ない）。

climb.py / mine.py が貯めた候補（pool_*.jsonl）から、次の並びで 1 面ずつ選び、stages.json に書く。

    1 面 6×6 居間（猫とのれんだけ）
    2 面 7×7 縁側（ぐっすり猫。寝ていなければ解き方が変わる）
    3 面 8×8 お座敷（子ねこ）
    4 面 9×9 お座敷
    5 面 10×10 お座敷                         10×10 の候補で一番手数の多い面

1〜4 面の手数は TARGETS に一番近い面で、どの面も前の面より手数が多い。どの面も猫どうしの譲り合いが要る（yielding ≥ 1）。

    python3 Scripts/catjam/grow.py && python3 Scripts/catjam/emit_swift.py
"""
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent

# (面, 部屋, 候補の tier, 大きさ, 仕掛け)
PLAN = [
    (1, 0, ["c1"], (6, 6), "plain"),
    (2, 1, ["c2"], (7, 7), "sleeper"),
    (3, 2, ["c4"], (8, 8), "kitten"),
    (4, 2, ["c5"], (9, 9), "kitten"),
    (5, 2, ["c6"], (10, 10), "kitten"),
]
# 1〜3 面のねらいの手数。4 面は 3 面と 5 面の間。
TARGETS = {1: 22, 2: 30, 3: 36}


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
    targets = dict(TARGETS)
    targets[4] = round((targets[3] + last["minimum"]) / 2)
    out, previous = [], 0
    for number, room, _, _, gimmick in PLAN:
        pool = [e for e in pools[number] if previous < e["minimum"] < last["minimum"]]
        if number == 1:
            pool = [e for e in pool if e["coats"] <= 4]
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
