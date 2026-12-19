#!/usr/bin/env python3
"""stages.json（select.py の出力）を Swift の面の表 CatJamStages.swift に書き出す。

書き出す前に、全面を catjam.py のソルバーで解き直して最短手数が表と合うかを確かめる。

    python3 Scripts/catjam/emit_swift.py
"""
import json
import os
import pathlib
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import catjam  # noqa: E402

OUT = HERE.parent.parent / "Packages/GameKit/Sources/GameCatJam/CatJamStages.swift"
COAT_NAMES = {"g": "gray", "k": "kuro", "c": "cream", "h": "choco", "t": "chatora", "b": "blue"}
ROOM_NAMES = ["居間", "縁側", "お座敷"]


def swift_stage(stage):
    rows = "\n".join(f'            "{row}",' for row in stage["rows"])
    doors = ", ".join(
        f'CatJamDoor(.{side}, {offset}, width: {width}, .{COAT_NAMES[coat]})'
        for side, offset, width, coat in stage["doors"]
    )
    rest = "true" if stage["isRest"] else "false"
    parts = [f'        CatJamStage(number: {stage["number"]}, minimumMoves: {stage["minimum"]}, isRest: {rest}, rows: [',
             rows,
             f'        ], doors: [{doors}]']
    if stage["sleepers"]:
        sleepers = ", ".join(f"CatJamCell(row: {r}, column: {c}): {v}" for r, c, v in stage["sleepers"])
        parts[-1] += f", sleepers: [{sleepers}]"
    parts[-1] += "),"
    return "\n".join(parts)


def main():
    stages = json.loads((HERE / "stages.json").read_text(encoding="utf-8"))
    for stage in stages:
        board, start = catjam.parse(stage["rows"], [tuple(d) for d in stage["doors"]],
                                    {(r, c): v for r, c, v in stage["sleepers"]})
        began = time.time()
        result = catjam.evaluate(board, start, limit=2_000_000)
        if result is None or result["minimum"] != stage["minimum"]:
            raise SystemExit(f'stage {stage["number"]}: minimum mismatch {result and result["minimum"]} != {stage["minimum"]}')
        print(f'{stage["number"]:2} ok {stage["minimum"]:2} ({time.time() - began:.2f}s)', file=sys.stderr)

    # 部屋: stages.json の "room"（trial.py が付ける）。無ければ 20 面ずつ。
    rooms = [stage.get("room", (stage["number"] - 1) // 20) for stage in stages]
    if rooms != sorted(rooms) or sorted(set(rooms)) != [0, 1, 2]:
        raise SystemExit(f"rooms must run 居間 → 縁側 → お座敷 in order: {rooms}")
    first_stages = [rooms.index(room) + 1 for room in range(3)]
    body = []
    for room in range(3):
        members = [s for s, r in zip(stages, rooms) if r == room]
        first, last = members[0]["number"], members[-1]["number"]
        span = f"{first} 面" if first == last else f"{first}〜{last} 面"
        body.append(f"        // {ROOM_NAMES[room]}（{span}）")
        body.extend(swift_stage(s) for s in members)
    minimums = "・".join(str(s["minimum"]) for s in stages)
    def span_of(r):
        first, last = first_stages[r], (first_stages[r + 1] - 1) if r < 2 else len(stages)
        return f"{first} 面" if first == last else f"{first}〜{last} 面"
    room_spans = "、".join(f"{ROOM_NAMES[r]}（{span_of(r)}）" for r in range(3))
    sizes = " → ".join(f'{len(stage["rows"][0])}×{len(stage["rows"])}' for stage in stages)
    text = f'''import Foundation

/// ねこのおでかけの {len(stages)} 面（易 → 難）。`Scripts/catjam/emit_swift.py` が書く表なので手で直さない。
///
/// 盤は `Scripts/catjam/mine.py`（ランダムな配置を解く）と `climb.py`（山登りで難しくする）がソルバーで解いて掘り、
/// いまは難しさの幅が分かる {len(stages)} 面を、面ごとに盤が大きくなる並び（{sizes}）で `grow.py` が選んで遊ぶ
/// （会長 2026-12-19: 5 面ぐらいで難易度の幅が分かるように・盤面の大きさ自体を増やしてほしい）。最短手数は {minimums} 手。盤は 8×8 まで。
/// {room_spans}。居間は猫とのれんだけ、縁側はぐっすり猫、お座敷は子ねこが入る。
/// `minimumMoves` はソルバーで確かめた最短手数で、テストが全面を解き直して一致を見る。
/// 文字は `CatJamBoard.parse` の書式（`.` 空き・`#` 家具・`g k c h t b` が毛色、隣り合う同じ毛色は大文字で書き分ける）。
enum CatJamStages {{
    static let all: [CatJamStage] = [
{chr(10).join(body)}
    ]

    /// 部屋（居間・縁側・お座敷）ごとの最初の面。
    static let roomFirstStages: [Int] = {first_stages}
}}
'''
    OUT.write_text(text, encoding="utf-8")
    print(f"wrote {OUT.relative_to(HERE.parent.parent)} ({len(stages)} stages)")


if __name__ == "__main__":
    main()
