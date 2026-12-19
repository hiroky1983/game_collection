#!/usr/bin/env python3
"""ねこのおでかけを「難しさの幅を見る 5 面」にする（会長 2026-12-19: 60 面は一旦要らない。5 面ぐらいで、
どれぐらいの難易度の幅があるか分かるように）。

select.py が選んだ 60 面（stages60.json）から、易 → 難へほぼ等しい間隔で 5 面を抜き、番号を 1〜5 に振り直して
stages.json に書く。部屋は 1〜2 面が居間（猫とのれんだけ）、3 面が縁側（ぐっすり猫）、4〜5 面がお座敷（子ねこ）。
60 面に戻すときは stages60.json を stages.json に戻して emit_swift.py を回す。

    python3 Scripts/catjam/trial.py && python3 Scripts/catjam/emit_swift.py
"""
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
# 60 面の番号 → 部屋（0 居間・1 縁側・2 お座敷）。最短手数は 10・19・25・31・38 手。
PICKS = [(1, 0), (12, 0), (33, 1), (53, 2), (60, 2)]


def main():
    stages = {s["number"]: s for s in json.loads((HERE / "stages60.json").read_text(encoding="utf-8"))}
    out = []
    for index, (number, room) in enumerate(PICKS, start=1):
        stage = dict(stages[number])
        stage["source"] = number
        stage["number"] = index
        stage["room"] = room
        stage["isRest"] = False
        out.append(stage)
    (HERE / "stages.json").write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("stages.json:", ", ".join(f'{s["number"]}面={s["minimum"]}手' for s in out))


if __name__ == "__main__":
    main()
