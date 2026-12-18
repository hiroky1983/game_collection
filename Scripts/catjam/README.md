# ねこのおでかけ（GameCatJam）の面づくり

面は手で描かず、ここのスクリプトで掘って選んでいる。面を作り直すときは上から順に回す。

**いま（2026-12-19〜）遊べるのは、難しさの幅を見る 5 面だけ**（会長: 60 面は一旦要らない、5 面ぐらいで難易度の幅が分かるように）。
60 面の表は `stages60.json` に残してあり、`trial.py` がそこから 1・12・33・53・60 面（最短 10・19・25・31・38 手）を
抜いて `stages.json` に書く。60 面に戻すときは `stages60.json` を `stages.json` に写して `emit_swift.py` を回し、
`CatJamProgress` のキーの版を上げる（同じ番号の面が別の盤になるため）。

| ファイル | 役目 |
| --- | --- |
| `catjam.py` | 盤・規則・最短手の探索（A*）。規則は Swift の `CatJamBoard`・`CatJamSolver` と同じ |
| `mine.py` | ランダムな盤を解き、解けた候補を `pool_<段>.jsonl` に足す（候補はコミットしない） |
| `climb.py` | 山登りで難しい盤を掘る（猫・のれん・家具を少しずつ動かし、最短手数と譲り合いが上がった盤を `pool_c<部屋>.jsonl` に足す） |
| `select.py` | 候補から部屋ごとに 20 面ずつ選び、`stages60.json` に書く |
| `trial.py` | `stages60.json` から難しさの幅を見る 5 面を抜き、`stages.json` に書く（部屋の区切りも持たせる） |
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
# 2. 60 面を選ぶ → stages60.json、そこから 5 面を抜く → stages.json
python3 Scripts/catjam/select.py
python3 Scripts/catjam/trial.py
# 3. Swift の表に書き出す → Packages/GameKit/Sources/GameCatJam/CatJamStages.swift
python3 Scripts/catjam/emit_swift.py
# ハブの絵を描き直したら、タイルも作り直す（Mac の Chrome が要る）
python3 Scripts/catjam/hub_art.py && python3 Scripts/generate-hub-tiles.py --only catjam
```

並べ方の決まり（60 面のとき。5 面のときは `CatJamStagesTests` が「面ごとに最短手数が伸びる・部屋は居間 1〜2 面／縁側 3 面／お座敷 4〜5 面」を見る）:

- 居間（1〜20 面）は のれんと猫だけ。縁側（21〜40 面）は どの面にもぐっすり猫、お座敷（41〜60 面）は どの面にも子ねこ。
- 部屋ごとに最短手数の平均が上がる（居間 19.0・縁側 22.4・お座敷 27.0 手）。1 面目は 10 手前後、60 面目は 35 手以上（会長 QA 2026-12-18: 易しすぎてテストにならない）。各部屋の 5・10・15 面目は ひと休みの面で、前の面より易しい。
- どの面も 猫どうしの譲り合い（yielding）が 1 手以上あり、ぐっすり猫は飾りでない（起きたままだと最短手数が変わる）。
- 盤は 7×7 まで。どの面もソルバーが調べる状態は 40 万以内（ヒントの探索の上限 150 万に十分収まる）。
