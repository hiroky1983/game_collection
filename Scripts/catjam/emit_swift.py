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

    body = []
    for room in range(3):
        first = room * 20 + 1
        body.append(f"        // {ROOM_NAMES[room]}（{first}〜{first + 19} 面）")
        body.extend(swift_stage(s) for s in stages[room * 20:(room + 1) * 20])
    text = f'''import Foundation

/// ねこのおでかけの 60 面（易 → 難）。`Scripts/catjam/emit_swift.py` が書く表なので手で直さない。
///
/// 盤は `Scripts/catjam/mine.py`（ランダムな配置を解く）と `climb.py`（山登りで難しくする）がソルバーで解いて掘り、
/// `select.py` が部屋ごとの手数の上がり方（5・10・15 面目はひと休み）に合わせて、猫どうしの譲り合いが多いものを選んだ。
/// 1 面目から 10 手前後、60 面目は 38 手（会長 QA 2026-12-18: 易しすぎてテストにならない）。盤は 7×7 まで。
/// 居間（1〜20 面）は猫とのれんだけ、縁側（21〜40 面）はぐっすり猫、お座敷（41〜60 面）は子ねこが入る。
/// `minimumMoves` はソルバーで確かめた最短手数で、テストが全面を解き直して一致を見る。
/// 文字は `CatJamBoard.parse` の書式（`.` 空き・`#` 家具・`g k c h t b` が毛色、隣り合う同じ毛色は大文字で書き分ける）。
enum CatJamStages {{
    static let all: [CatJamStage] = [
{chr(10).join(body)}
    ]
}}
'''
    OUT.write_text(text, encoding="utf-8")
    print(f"wrote {OUT.relative_to(HERE.parent.parent)} ({len(stages)} stages)")


if __name__ == "__main__":
    main()
