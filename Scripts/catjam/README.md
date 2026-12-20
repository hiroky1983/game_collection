# ねこのおでかけ（GameCatJam）の面づくり

面は手で描かず、ここのスクリプトで掘って選んでいる。面を作り直すときは上から順に回す。

**いま（2026-12-19〜）遊べるのは、難しさの幅を見る 5 面だけ**（会長: 60 面は一旦要らない、5 面ぐらいで難易度の幅が分かるように。
難しさで盤面の大きさ自体を増やしてほしい。2026-12-20: 8×8 だと少ない）。`grow.py` が候補から 6×6・7×7・8×8・9×9・10×10 を
1 面ずつ選んで `stages.json` に書く（1 面が居間、2 面が縁側、3〜5 面がお座敷）。8×8 は `climb.py c4`、9×9 は `c5`、10×10 は `c6` で掘る。
60 面の表は `stages60.json` に残してあり、`trial.py` を回すと以前の 5 面（同じ大きさの盤から抜いたもの）に戻る。60 面に戻すときは `stages60.json` を `stages.json` に写して `emit_swift.py` を回し、
`CatJamProgress` のキーの版を上げる（同じ番号の面が別の盤になるため）。

| ファイル | 役目 |
| --- | --- |
| `catjam.py` | 盤・規則・最短手の探索（A*）。規則は Swift の `CatJamBoard`・`CatJamSolver` と同じ |
| `fastsolve.c` | 同じ A* の C 版。`catjam.fast_minimum` が使う（9×9・10×10 は Python では遅すぎる）。`cc -O2 -shared -fPIC -o Scripts/catjam/fastsolve.so Scripts/catjam/fastsolve.c` で作る（.so はコミットしない） |
| `mine.py` | ランダムな盤を解き、解けた候補を `pool_<段>.jsonl` に足す（候補はコミットしない） |
| `climb.py` | 山登りで難しい盤を掘る（猫・のれん・家具を少しずつ動かし、最短手数と譲り合いが上がった盤を `pool_c<部屋>.jsonl` に足す） |
| `select.py` | 候補から部屋ごとに 20 面ずつ選び、`stages60.json` に書く |
| `grow.py` | 候補から面ごとに盤が大きくなる 5 面（6×6 → 10×10）を選び、`stages.json` に書く（いまの表） |
| `trial.py` | `stages60.json` から難しさの幅を見る 5 面を抜き、`stages.json` に書く（以前の表） |
| `emit_swift.py` | `stages.json` を解き直して確かめ、`CatJamStages.swift` に書き出す |
| `hub_art.py` | ハブのタイルの絵（名前なし・`hub-art.png`）を描く |

```sh
# 1. 候補を掘る（段ごとに別プロセスにすると速い）
for t in r1a r1b r1c r1d r2a r2b r2c r3a r3b r3c; do
  python3 Scripts/catjam/mine.py $t --seconds 120 --seed 1 &
done; wait
# 1b. 難しい盤を山登りで掘る（30 手を超える盤はこちらでないとほぼ出ない）
cc -O2 -shared -fPIC -o Scripts/catjam/fastsolve.so Scripts/catjam/fastsolve.c
for t in c1 c2 c3 c4 c5 c6; do
  python3 Scripts/catjam/climb.py $t --seconds 1500 --seed 1 &
done; wait
# 2. 60 面を選ぶ → stages60.json、盤が大きくなる 5 面を選ぶ → stages.json
python3 Scripts/catjam/select.py
python3 Scripts/catjam/grow.py
# 3. Swift の表に書き出す → Packages/GameKit/Sources/GameCatJam/CatJamStages.swift
python3 Scripts/catjam/emit_swift.py
# ハブの絵を描き直したら、タイルも作り直す（Mac の Chrome が要る）
python3 Scripts/catjam/hub_art.py && python3 Scripts/generate-hub-tiles.py --only catjam
```

並べ方の決まり（60 面のとき。5 面のときは `CatJamStagesTests` が「面ごとに最短手数が伸び、盤が大きくなる・部屋は居間 1 面／縁側 2 面／お座敷 3〜5 面」を見る）:

- 居間（1〜20 面）は のれんと猫だけ。縁側（21〜40 面）は どの面にもぐっすり猫、お座敷（41〜60 面）は どの面にも子ねこ。
- 部屋ごとに最短手数の平均が上がる（居間 19.0・縁側 22.4・お座敷 27.0 手）。1 面目は 10 手前後、60 面目は 35 手以上（会長 QA 2026-12-18: 易しすぎてテストにならない）。各部屋の 5・10・15 面目は ひと休みの面で、前の面より易しい。
- どの面も 猫どうしの譲り合い（yielding）が 1 手以上あり、ぐっすり猫は飾りでない（起きたままだと最短手数が変わる）。
- 盤は 10×10 まで（Swift のソルバーは 1 匹 8 ビットで詰めるので 16×16・31 匹まで）。いまの 5 面でソルバーが調べる状態は 16 万ほどまで（上限 150 万に十分収まる）。
- 制限時間は `CatJamTimeLimit`（1 手 0.6 秒。一辺が 6 を超える分は 1 増えるごとに 1 手あたり 0.05 秒足し、5 秒を足して 5 秒単位に切り上げ。6×6〜10×10 で 20・30・35・40・45 秒）。ヒントは無い（2026-12-20）。
