#!/usr/bin/env python3
"""ねこのおでかけの面の候補を掘る。ランダムな盤をソルバーで解き、解けたものの手ごたえを pool_<段>.jsonl に足していく。

  python3 Scripts/catjam/mine.py r1a --seconds 120 --seed 1
  （段を並べて回すときは、段ごとに別のプロセスで回すと 4 コアを使い切れる）

手ごたえ:
  minimum   最短手数（★3 の手数）
  yielding  最短手数 − 猫が 1 匹ずつ出る手数の合計（猫どうしの譲り合いの手数。多いほど考えどころが多い）
  sleepCost ぐっすり猫を起きたままにしたときより、何手多くかかるか（ぐっすり猫の面で 0 なら飾りなので捨てる）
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

# 段（tier）ごとの盤の作り方。cats・coats・furniture・sleepers・kittens は (下限, 上限)。
TIERS = {
    # 居間（1〜20 面）: のれんと猫だけ。
    "r1a": {"size": [(4, 4)], "cats": (2, 2), "coats": (2, 2), "furniture": (0, 1)},
    "r1b": {"size": [(4, 4)], "cats": (3, 3), "coats": (2, 3), "furniture": (0, 2)},
    "r1c": {"size": [(5, 5)], "cats": (4, 4), "coats": (3, 3), "furniture": (1, 3)},
    "r1d": {"size": [(5, 5)], "cats": (5, 5), "coats": (3, 4), "furniture": (1, 3)},
    # 縁側（21〜40 面）: ぐっすり猫が増える。
    "r2a": {"size": [(5, 5)], "cats": (4, 5), "coats": (3, 4), "furniture": (1, 2), "sleepers": (1, 1), "wake": (2, 4)},
    "r2b": {"size": [(6, 6), (5, 6), (6, 5)], "cats": (5, 6), "coats": (4, 5), "furniture": (2, 4), "sleepers": (1, 2), "wake": (2, 6)},
    "r2c": {"size": [(6, 6)], "cats": (6, 7), "coats": (5, 5), "furniture": (2, 4), "sleepers": (2, 2), "wake": (3, 7)},
    # お座敷（41〜60 面）: 子ねこ（1 マス）が増える。
    "r3a": {"size": [(5, 5), (6, 5)], "cats": (5, 6), "coats": (4, 5), "furniture": (1, 3), "kittens": (2, 2)},
    "r3b": {"size": [(6, 6)], "cats": (7, 8), "coats": (5, 6), "furniture": (2, 3), "kittens": (2, 3), "sleepers": (0, 1), "wake": (2, 5)},
    "r3c": {"size": [(6, 6)], "cats": (8, 9), "coats": (6, 6), "furniture": (1, 3), "kittens": (2, 3), "sleepers": (1, 2), "wake": (3, 7)},
}


def draw_spec(rng, tier):
    t = TIERS[tier]
    width, height = rng.choice(t["size"])
    pick = lambda key: rng.randint(*t.get(key, (0, 0)))
    cats = pick("cats")
    return {
        "width": width, "height": height, "cats": cats,
        "coats": min(pick("coats"), cats), "furniture": pick("furniture"),
        "sleepers": min(pick("sleepers"), cats), "kittens": min(pick("kittens"), cats),
        "wake": t.get("wake", (2, 5)),
    }


def wakeless(board):
    cats = [catjam.Cat(c.coat, c.horizontal, c.length, 0) for c in board.cats]
    return catjam.Board(board.width, board.height, board.furniture, cats, board.doors)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("tier", choices=sorted(TIERS))
    parser.add_argument("--seconds", type=float, default=60)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--limit", type=int, default=300_000)
    args = parser.parse_args()
    rng = random.Random(args.seed * 7919 + sum(map(ord, args.tier)))
    out_path = os.path.join(HERE, f"pool_{args.tier}.jsonl")
    end = time.time() + args.seconds
    kept = tried = 0
    with open(out_path, "a") as out:
        while time.time() < end:
            made = catjam.random_board(rng, draw_spec(rng, args.tier))
            if made is None:
                continue
            board, start = made
            tried += 1
            result = catjam.evaluate(board, start, args.limit)
            if result is None or result["yielding"] < 1:
                continue
            sleep_cost = 0
            if board.latest_wake:
                plain = catjam.solve(wakeless(board), start, 0, args.limit)
                if plain is None:
                    continue
                sleep_cost = result["minimum"] - len(plain)
                if sleep_cost < 1:
                    continue
            try:
                rows, sleepers = catjam.render(board, start)
            except ValueError:
                continue
            # 書き出した文字を読み直して、同じ盤になること（同じ毛色が隣り合う書き分けの確認）。
            back, back_start = catjam.parse(rows, board.doors, sleepers)
            if len(back.cats) != len(board.cats) or sorted(back_start) != sorted(start):
                continue
            record = {
                "tier": args.tier, "rows": rows,
                "doors": [list(d) for d in board.doors],
                "sleepers": [[r, c, v] for (r, c), v in sorted(sleepers.items())],
                "minimum": result["minimum"], "independent": result["independent"],
                "yielding": result["yielding"], "sleepCost": sleep_cost,
                "cats": len(board.cats), "coats": len({c.coat for c in board.cats}),
                "kittens": sum(1 for c in board.cats if c.length == 1),
                "width": board.width, "height": board.height,
            }
            out.write(json.dumps(record, ensure_ascii=False) + "\n")
            out.flush()
            kept += 1
    print(f"{args.tier}: tried {tried}, kept {kept}", file=sys.stderr)


if __name__ == "__main__":
    main()
