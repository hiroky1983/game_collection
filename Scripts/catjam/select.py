#!/usr/bin/env python3
"""mine.py が掘った候補（pool_*.jsonl）から 60 面を選び、stages60.json に書く（遊ぶ面の表 stages.json は trial.py が作る）。

部屋ごとに 20 面。各面に狙いの最短手数（REST は一息つく面）と猫の数の目安があり、
最短手数が狙いに近く、猫の譲り合い（yielding）が多い盤を選ぶ。同じ盤は 2 度使わない。

    python3 Scripts/catjam/select.py   # → Scripts/catjam/stages60.json
"""
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent

# (狙いの最短手数, ひと休みか) の並び。部屋ごとに 20 面。
ROOMS = [
    {   # 居間: のれんと猫だけ（1 面目から 10 手前後の手ごたえ）
        "tiers": ["r1c", "r1d", "c1"],
        "targets": [10, 11, 12, 13, (10, True), 14, 15, 16, 17, (13, True), 18, 19, 21, 22, (17, True), 23, 24, 26, 28, 30],
        "cats": (4, 8),
        "need": lambda r: r["kittens"] == 0 and not r["sleepers"],
    },
    {   # 縁側: ぐっすり猫
        "tiers": ["r2a", "r2b", "r2c", "c2"],
        "targets": [14, 15, 16, 17, (13, True), 18, 19, 21, 22, (18, True), 23, 24, 25, 27, (21, True), 28, 29, 31, 33, 35],
        "cats": (5, 9),
        "need": lambda r: r["kittens"] == 0 and len(r["sleepers"]) >= 1,
    },
    {   # お座敷: 子ねこ
        "tiers": ["r3a", "r3b", "r3c", "c3"],
        "targets": [18, 19, 20, 22, (17, True), 23, 24, 26, 27, (22, True), 28, 29, 31, 32, (26, True), 33, 34, 35, 37, 38],
        "cats": (6, 10),
        "need": lambda r: r["kittens"] >= 1,
    },
]


def load(tier):
    path = HERE / f"pool_{tier}.jsonl"
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text().splitlines() if line.strip()]


def main():
    chosen, seen = [], set()
    for room_index, room in enumerate(ROOMS):
        pool = [r for tier in room["tiers"] for r in load(tier) if room["need"](r)]
        if not pool:
            raise SystemExit(f"room {room_index + 1}: no candidates")
        low, high = room["cats"]
        count = len(room["targets"])
        for i, entry in enumerate(room["targets"]):
            target, rest = entry if isinstance(entry, tuple) else (entry, False)
            want_cats = low + (high - low) * i / (count - 1)
            # 部屋の 1 面目は仕掛けの紹介: ぐっすり猫・子ねこは 1 匹だけの盤にする。
            intro = i == 0 and room_index > 0

            def score(r):
                s = abs(r["minimum"] - target) * 12 + abs(r["cats"] - want_cats) * 5
                s -= min(r["yielding"], 8) * (1 if rest else 2)
                # 手数が多いだけで猫どうしがほとんど譲り合わない盤（1 匹ずつ遠回りするだけ）は避ける。
                if not rest and r["yielding"] < max(3, target // 6):
                    s += 40
                if intro:
                    s += (len(r["sleepers"]) - 1) * 20 if room_index == 1 else (r["kittens"] - 1) * 20
                return s

            candidates = [r for r in pool if tuple(r["rows"]) not in seen]
            best = min(candidates, key=score)
            seen.add(tuple(best["rows"]))
            chosen.append({**best, "number": len(chosen) + 1, "isRest": rest, "target": target})
    out = HERE / "stages60.json"
    out.write_text(json.dumps(chosen, ensure_ascii=False, indent=1) + "\n")
    for s in chosen:
        flag = "r" if s["isRest"] else " "
        print(f'{s["number"]:2}{flag} target {s["target"]:2} min {s["minimum"]:2} yield {s["yielding"]} '
              f'cats {s["cats"]} coats {s["coats"]} kittens {s["kittens"]} sleepers {len(s["sleepers"])} '
              f'{s["width"]}x{s["height"]}')


if __name__ == "__main__":
    main()
