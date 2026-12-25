# Gemini（Antigravity CLI）で絵素材を作る試し（2026-12-25）

あそびばの猫の絵を、Antigravity CLI（`agy`）の内蔵画像生成で描けるかを 1 枚だけ試した記録。
アプリのコードと素材（`Packages/`）は変えていない。

## ファイル

| ファイル | 中身 |
|---|---|
| `prompt.txt` | agy に渡した指示文（そのまま） |
| `cat_walk_side.jpg` | agy が描いた元の絵（無加工。生成時の名前は `cat_walk_side_1798186723041.jpg`） |

参考画像は `Packages/GameKit/Sources/CoreCatArt/Resources/Cats/cat_sit_side.png`（192×155）。

## 環境

- Antigravity CLI 1.6.4（`~/.local/bin/agy`。Google 公式 `install.sh` と同じ手順で取得し SHA512 照合・Google LLC 署名を確認。
  シェル設定を書き換える最後の `agy install` は実行していない）
- Google アカウントでログイン（OAuth）。API キーは使わない（`GEMINI_API_KEY` / `GOOGLE_API_KEY` を外して実行）
- モデルは既定（Gemini）。実行前の残り枠は Gemini の週・5 時間とも 100%

## 実行したコマンド

作業フォルダ（使い捨て）に `cat_sit_side.png` と `prompt.txt` だけを置き、そこで実行した。

```bash
env -u NODE_OPTIONS -u GEMINI_API_KEY -u GOOGLE_API_KEY ~/.local/bin/agy \
  --print "$(cat prompt.txt)" \
  --mode accept-edits --sandbox --print-timeout 15m --output-format text
```

## 結果

- 1 回の実行で 1 枚描けた。1152×864 の JPEG（RGB、透過なし）。
- 背景: 四辺の画素は最小 252・平均 254.9 でほぼ真っ白。影・床・文字なし。
- 見た目: 灰色と白のサバトラ、白い胸とお腹、赤い首輪と金の鈴、しま模様のしっぽ、目の描き方まで参考画像と同じ猫に見える。
  真横向きで歩いている途中の姿。
- 使われた道具（会話ログで確認）: `read_file`・`generate_image`・`run_command`（`sips` での変換）・サブエージェント呼び出しのみ。
  ウェブ検索・URL 読み込みはなし。

## 気づいたこと（次に直す点）

- **`--print` は絵の保存を待たずに終わる。** agy は「生成しています」と返して終了し、指示した `cat_walk_side.png` は
  作業フォルダに出なかった。絵そのものは `~/.gemini/antigravity-cli/brain/<会話ID>/` に JPEG で残っていたので、
  そこから取り出した。流れに組み込むときは、終了後にこのフォルダから新しい画像を拾う手順にする。
- 出力は JPEG・白背景。アプリの素材（PNG・透過）にするには、白抜きと縮小の工程が別に要る。
- 参考画像（192×155）より大きく描かれるので、縮小前提で使える。
