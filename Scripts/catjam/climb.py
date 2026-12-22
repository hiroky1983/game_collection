#!/usr/bin/env python3
"""ねこのおでかけの難しい面を「山登り」で掘る。ランダムな盤から始め、猫・のれん・家具を少しずつ動かして、
解き直すたびに手ごたえ（最短手数と、猫どうしの譲り合いの手数）が上がった盤だけを残していく。

ランダムに引くだけ（`mine.py`）では 30 手を超える盤がほとんど出ないので、難しい面はこちらで作る。
登る途中で手ごたえが上がった盤はすべて pool_<段>.jsonl に書く（易しい盤から難しい盤まで梯子のように残る）。

  python3 Scripts/catjam/climb.py c1 --seconds 600 --seed 1
"""
import argparse
import json
import os
import random
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import catjam  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))

# 段ごとの盤の作り方（mine.py の TIERS と同じ形）。
TIERS = {
    # 居間: のれんと猫だけ。
    "c1": {"size": [(5, 5), (6, 6), (6, 6), (7, 7)], "cats": (5, 9), "coats": (3, 5), "furniture": (1, 4)},
    # 縁側: ぐっすり猫。
    "c2": {"size": [(6, 6), (7, 7)], "cats": (6, 10), "coats": (4, 6), "furniture": (1, 4), "sleepers": (1, 2), "wake": (3, 8)},
    # お座敷: 子ねこ（とときどきぐっすり猫）。
    "c3": {"size": [(6, 6), (7, 7)], "cats": (7, 11), "coats": (5, 6), "furniture": (1, 4), "kittens": (2, 3),
           "sleepers": (0, 1), "wake": (3, 8)},
    # 8×8 の大きい盤（会長 2026-12-19: 難しさで盤の大きさ自体を増やしてほしい）。子ねこ入り。
    "c4": {"size": [(8, 8)], "cats": (9, 13), "coats": (5, 6), "furniture": (2, 5), "kittens": (2, 3)},
    # 9×9・10×10（会長 2026-12-20: 8×8 だと狭い）。子ねこ入り。
    "c5": {"size": [(9, 9)], "cats": (12, 16), "coats": (5, 6), "furniture": (2, 5), "kittens": (2, 4), "cover": True, "limit": 200_000},
    "c6": {"size": [(10, 10)], "cats": (14, 19), "coats": (5, 6), "furniture": (2, 5), "kittens": (2, 4), "cover": True, "limit": 200_000},
}

# 1 回の解き直しで調べる状態の上限（アプリのソルバーの上限 1.5M より十分小さく。大きい盤は段ごとの limit）。
# 探索は fastsolve.c（catjam.solve と同じ答え。無ければ Python の solve に戻る）。
LIMIT = 400_000


def draw_spec(rng, tier):
    t = TIERS[tier]
    width, height = rng.choice(t["size"])
    pick = lambda key: rng.randint(*t.get(key, (0, 0)))
    cats = pick("cats")
    return {
        "width": width, "height": height, "cats": cats,
        "coats": min(pick("coats"), cats), "furniture": pick("furniture"),
        "sleepers": min(pick("sleepers"), cats), "kittens": min(pick("kittens"), cats),
        "wake": t.get("wake", (2, 5)), "cover": t.get("cover", False),
    }


def wakeless(board):
    cats = [catjam.Cat(c.coat, c.horizontal, c.length, 0) for c in board.cats]
    return catjam.Board(board.width, board.height, board.furniture, cats, board.doors)


def copy_cats(cats):
    return [catjam.Cat(c.coat, c.horizontal, c.length, c.wake) for c in cats]


def occupied_cells(board, start, skip=None):
    cells = set(board.furniture)
    for i, pos in enumerate(start):
        if i != skip:
            cells.update(board.body(i, pos))
    return cells


def free_spots(board, cat, start):
    taken = occupied_cells(board, start, skip=cat)
    return [pos for pos in range(board.width * board.height)
            if board.fits(cat, pos) and not any(x in taken for x in board.body(cat, pos))]


def door_spans(board, coat, side):
    spans = set()
    for c in board.cats:
        if c.coat != coat:
            continue
        if c.length == 1:
            spans.add(1)
        elif side in ("up", "down"):
            spans.add(2 if c.horizontal else 1)
        else:
            spans.add(1 if c.horizontal else 2)
    return sorted(spans)


def mutate(rng, board, start):
    """少しだけ変えた (board, start)。作れなければ None。"""
    w, h = board.width, board.height
    cats = copy_cats(board.cats)
    furniture = set(board.furniture)
    doors = list(board.doors)
    positions = list(start)
    kind = rng.random()
    if kind < 0.45:
        # 猫を 1 匹、別の空いた所へ（ときどき向きも変える）。
        i = rng.randrange(len(cats))
        if cats[i].length == 2 and rng.random() < 0.3:
            cats[i].horizontal = not cats[i].horizontal
        trial = catjam.Board(w, h, furniture, cats, doors)
        spots = free_spots(trial, i, positions)
        if not spots:
            return None
        positions[i] = rng.choice(spots)
    elif kind < 0.65:
        # のれんを 1 つ、別の壁・位置へ。
        j = rng.randrange(len(doors))
        coat = doors[j][3]
        side = rng.choice(catjam.SIDES)
        trial = catjam.Board(w, h, furniture, cats, doors)
        spans = door_spans(trial, coat, side)
        width = rng.choice(spans)
        along = w if side in ("up", "down") else h
        offset = rng.randrange(0, along - width + 1)
        span = set(range(offset, offset + width))
        for k, (s, o, dw, _) in enumerate(doors):
            if k != j and s == side and span & set(range(o, o + dw)):
                return None
        doors[j] = (side, offset, width, coat)
    elif kind < 0.8:
        # 家具を 1 つ動かす・足す・減らす。
        taken = occupied_cells(catjam.Board(w, h, furniture, cats, doors), positions) - furniture
        empty = [x for x in range(w * h) if x not in taken and x not in furniture]
        roll = rng.random()
        if furniture and roll < 0.5 and empty:
            furniture.remove(rng.choice(sorted(furniture)))
            furniture.add(rng.choice(empty))
        elif roll < 0.75 and empty and len(furniture) < 5:
            furniture.add(rng.choice(empty))
        elif furniture:
            furniture.remove(rng.choice(sorted(furniture)))
        else:
            return None
    elif kind < 0.9:
        # 2 匹の毛色を入れ替える（のれんはそのまま）。
        i, k = rng.sample(range(len(cats)), 2)
        cats[i].coat, cats[k].coat = cats[k].coat, cats[i].coat
    else:
        # ぐっすり猫の起きる手数を変える（いなければ別の変更）。
        sleepers = [i for i, c in enumerate(cats) if c.wake > 0]
        if not sleepers:
            return None
        i = rng.choice(sleepers)
        cats[i].wake = max(1, min(15, cats[i].wake + rng.choice([-2, -1, 1, 2])))
    # 毛色ごとにのれんが 1 つずつあること（毛色の入れ替えで崩れない）。
    coats = {c.coat for c in cats}
    if coats != {d[3] for d in doors}:
        return None
    return catjam.Board(w, h, furniture, cats, doors), tuple(positions)


def measure(board, start, tier):
    """手ごたえ。解けない・規則に合わない盤は None。"""
    limit = TIERS[tier].get("limit", LIMIT)
    result = catjam.fast_evaluate(board, start, limit)
    if result is None or result["yielding"] < 1:
        return None
    sleep_cost = 0
    if board.latest_wake:
        if board.latest_wake >= 16:
            return None
        plain = catjam.fast_minimum(wakeless(board), start, 0, limit)
        if plain is None:
            return None
        sleep_cost = result["minimum"] - plain
        if sleep_cost < 1:
            return None
    result["sleepCost"] = sleep_cost
    return result


def score(result):
    # 譲り合いの手数を重く見る（ただ遠いだけの盤より、猫どうしがどき合う盤を難しいとみなす）。
    return result["minimum"] + 2 * result["yielding"]


def record(board, start, result, tier):
    rows, sleepers = catjam.render(board, start)
    back, back_start = catjam.parse(rows, board.doors, sleepers)
    if len(back.cats) != len(board.cats) or sorted(back_start) != sorted(start):
        return None
    return {
        "tier": tier, "rows": rows,
        "doors": [list(d) for d in board.doors],
        "sleepers": [[r, c, v] for (r, c), v in sorted(sleepers.items())],
        "minimum": result["minimum"], "independent": result["independent"],
        "yielding": result["yielding"], "sleepCost": result["sleepCost"],
        "cats": len(board.cats), "coats": len({c.coat for c in board.cats}),
        "kittens": sum(1 for c in board.cats if c.length == 1),
        "width": board.width, "height": board.height,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("tier", choices=sorted(TIERS))
    parser.add_argument("--seconds", type=float, default=600)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--steps", type=int, default=400, help="1 本の山登りで試す変更の数")
    args = parser.parse_args()
    rng = random.Random(args.seed * 104729 + sum(map(ord, args.tier)))
    out_path = os.path.join(HERE, f"pool_{args.tier}.jsonl")
    end = time.time() + args.seconds
    climbs = kept = 0
    with open(out_path, "a") as out:
        while time.time() < end:
            made = catjam.random_board(rng, draw_spec(rng, args.tier))
            if made is None:
                continue
            board, start = made
            result = measure(board, start, args.tier)
            if result is None:
                continue
            climbs += 1
            best = score(result)
            stale = 0
            for _ in range(args.steps):
                if time.time() >= end or stale > 120:
                    break
                trial = mutate(rng, board, start)
                if trial is None:
                    continue
                trial_result = measure(*trial, args.tier)
                if trial_result is None or score(trial_result) < best:
                    stale += 1
                    continue
                improved = score(trial_result) > best
                board, start = trial
                best = score(trial_result)
                stale = 0 if improved else stale + 1
                if improved:
                    try:
                        entry = record(board, start, trial_result, args.tier)
                    except ValueError:
                        entry = None
                    if entry:
                        out.write(json.dumps(entry, ensure_ascii=False) + "\n")
                        out.flush()
                        kept += 1
    print(f"{args.tier}: climbs {climbs}, kept {kept}", file=sys.stderr)


if __name__ == "__main__":
    main()
