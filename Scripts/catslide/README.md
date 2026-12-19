# ねこの通り道 面の生成器

- `catslide.py` 盤の読み書きとソルバー（最少手数・行き止まり・手の分かれ方を数える）
- `mine.py` 部屋ごと（plain / plant / robot）に候補を集めて `pool_*.jsonl` に書く
- `select.py` 候補から難しさの曲線に合う 60 面を選び `stages.json` に書く
- `emit_swift.py` `stages.json` から `CatSlideStages.swift` を書く

候補ファイル（pool_*.jsonl, evals_*.json）は大きいのでリポジトリに入れない。面を変えるときは mine → select → emit の順に回す。
