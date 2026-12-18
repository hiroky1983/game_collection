# ねこのおでかけ（GameCatJam）の面づくり

60 面は手で描かず、ここのスクリプトで掘って選んでいる。面を作り直すときは上から順に回す。

| ファイル | 役目 |
| --- | --- |
| `catjam.py` | 盤・規則・最短手の探索（A*）。規則は Swift の `CatJamBoard`・`CatJamSolver` と同じ |
| `mine.py` | ランダムな盤を解き、解けた候補を `pool_<段>.jsonl` に足す（候補はコミットしない） |
| `select.py` | 候補から部屋ごとに 20 面ずつ選び、`stages.json` に書く |
| `emit_swift.py` | `stages.json` を解き直して確かめ、`CatJamStages.swift` に書き出す |
| `hub_art.py` | ハブのタイルの絵（名前なし・`hub-art.png`）を描く |

```sh
# 1. 候補を掘る（段ごとに別プロセスにすると速い）
for t in r1a r1b r1c r1d r2a r2b r2c r3a r3b r3c; do
  python3 Scripts/catjam/mine.py $t --seconds 120 --seed 1 &
done; wait
# 2. 60 面を選ぶ → stages.json
python3 Scripts/catjam/select.py
# 3. Swift の表に書き出す → Packages/GameKit/Sources/GameCatJam/CatJamStages.swift
python3 Scripts/catjam/emit_swift.py
# ハブの絵を描き直したら、タイルも作り直す（Mac の Chrome が要る）
python3 Scripts/catjam/hub_art.py && python3 Scripts/generate-hub-tiles.py --only catjam
```

並べ方の決まり（テスト `CatJamStagesTests` が見ている）:

- 居間（1〜20 面）は のれんと猫だけ。縁側（21〜40 面）は どの面にもぐっすり猫、お座敷（41〜60 面）は どの面にも子ねこ。
- 部屋ごとに最短手数の平均が上がる（居間 9.7・縁側 14.3・お座敷 17.3 手）。各部屋の 5・10・15 面目は ひと休みの面で、前の面より易しい。
- どの面も 猫どうしの譲り合い（yielding）が 1 手以上あり、ぐっすり猫は飾りでない（起きたままだと最短手数が変わる）。
- 盤は 6×6 まで（ヒントの探索がすぐ終わる大きさ）。
