# ねこのおでかけ（GameCatJam）の面づくり

60 面は手で描かず、ここのスクリプトで掘って選んでいる。面を作り直すときは上から順に回す。

| ファイル | 役目 |
| --- | --- |
| `catjam.py` | 盤・規則・最短手の探索（A*）。規則は Swift の `CatJamBoard`・`CatJamSolver` と同じ |
| `mine.py` | ランダムな盤を解き、解けた候補を `pool_<段>.jsonl` に足す（候補はコミットしない） |
| `climb.py` | 山登りで難しい盤を掘る（猫・のれん・家具を少しずつ動かし、最短手数と譲り合いが上がった盤を `pool_c<部屋>.jsonl` に足す） |
| `select.py` | 候補から部屋ごとに 20 面ずつ選び、`stages.json` に書く |
| `emit_swift.py` | `stages.json` を解き直して確かめ、`CatJamStages.swift` に書き出す |
| `hub_art.py` | ハブのタイルの絵（名前なし・`hub-art.png`）を描く |

```sh
# 1. 候補を掘る（段ごとに別プロセスにすると速い）
for t in r1a r1b r1c r1d r2a r2b r2c r3a r3b r3c; do
  python3 Scripts/catjam/mine.py $t --seconds 120 --seed 1 &
done; wait
# 1b. 難しい盤を山登りで掘る（30 手を超える盤はこちらでないとほぼ出ない）
for t in c1 c2 c3; do
  python3 Scripts/catjam/climb.py $t --seconds 1500 --seed 1 &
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
- 部屋ごとに最短手数の平均が上がる（居間 19.0・縁側 22.4・お座敷 27.0 手）。1 面目は 10 手前後、60 面目は 35 手以上（会長 QA 2026-12-18: 易しすぎてテストにならない）。各部屋の 5・10・15 面目は ひと休みの面で、前の面より易しい。
- どの面も 猫どうしの譲り合い（yielding）が 1 手以上あり、ぐっすり猫は飾りでない（起きたままだと最短手数が変わる）。
- 盤は 7×7 まで。どの面もソルバーが調べる状態は 40 万以内（ヒントの探索の上限 150 万に十分収まる）。
