# ねこのおでかけ 短い動画 1 本目（2026-12-26）

15 秒・1080x1920・30fps・H.264 + AAC。投稿はしていない。

| ファイル | 中身 |
|---|---|
| `nekonoodekake-short-1.mp4` | 完成した動画 |
| `build_video.swift` | 組み立て用の Swift スクリプト（AVFoundation / Core Animation のみ） |
| `ending_cat_noren.jpg` | 締めの絵（agy が描いた元の絵・無加工。756x1344） |
| `ending_prompt.txt` | 締めの絵を描かせた指示文 |

## 作り方

1. Debug ビルドを iPhone 17 Pro Max のシミュレータ（縦・1320x2868）に入れ、次の引数で起動して
   `xcrun simctl io <UDID> recordVideo --codec h264` で 26 秒録画した。

   ```bash
   xcrun simctl launch <UDID> com.hirockysan1983.asobiba -screenshotMode -startGame catjam -autoplayDemo \
     -review_newGameCardAsked_v1 YES -review_answered_v1 YES
   ```

2. 締めの絵は Antigravity CLI 1.6.4 で描いた（API キーを外して実行、ウェブ検索なし）。

   ```bash
   env -u NODE_OPTIONS -u GEMINI_API_KEY -u GOOGLE_API_KEY ~/.local/bin/agy --print "$(cat ending_prompt.txt)" \
     --mode accept-edits --sandbox --print-timeout 15m --output-format text
   ```

   `--print` は保存前に終わるので、`~/.gemini/antigravity-cli/brain/<会話ID>/cat_noren_garden_*.jpg` を拾った。

3. 組み立て:

   ```bash
   swift docs/video/nekonoodekake-short-1/build_video.swift <録画.mp4> docs/video/nekonoodekake-short-1/ending_cat_noren.jpg \
     Packages/GameKit/Sources/CoreEngine/Resources/Sounds docs/video/nekonoodekake-short-1/nekonoodekake-short-1.mp4
   ```

録画の元ファイル（44MB）はリポジトリに入れていない。

## 自分で決めたこと

- **使った面**: 1 面（居間・6×6・最短 23 手・制限 20 秒）。自動プレイは 0.45〜0.65 秒おきに最短手順を指し、0:15 でクリア。
  2 回目の録画を使ったので、カードは「タイム 0:15（制限 0:20）」「ベスト 0:15」になっている（1 回目だと「ベスト更新！」になる）。
- **映像の割り付け**: 0〜2 秒は最後の緑のねこがのれんをくぐってお庭へ歩いて出る所（等速）。
  2〜10 秒は 1 面の頭から最後の 1 匹の手前まで（13.3 秒を約 1.66 倍速）。10〜13 秒はクリアのカード（ひなたぼっこの場面は省いた）。
  録画の上のナビゲーションの段は隠し、上の段（残り時間）から下の操作の段までを幅いっぱいに置いた。
- **絵の構図**: 和室の出入り口の灰色ののれんを、灰色のサバトラ（`catjam_gray_sit_side.png` を参考）が頭でくぐってお庭へ出る、
  ななめ横向き。上は壁、下は板の間を文字の余白にした。文字は白い板の上に載せた。
- **音の割り当て**: 動かす＝`shogi-piece.caf`（木の駒の「コツ」が和室に合う）、出ていく＝`card-flip.caf`（のれんをめくる感じ）、
  クリア＝`card-shuffle.caf`（いちばん長く華やか）。締めの 13〜15 秒は無音。
- **文字の書体**: Mac 標準のヒラギノ丸ゴ（アプリの丸い字に寄せた）。

## 予定から変えた所

- **自動プレイ**: 既存の Debug 用の自動プレイ（`-catJamAutoplay`・0.9 秒おき）に `-autoplayDemo` を足した。0.9 秒おきだと
  1 面の制限 20 秒に間に合わないので、間合いを詰めた。1 面から始める処理も足した（`CatJamView.swift`、`#if DEBUG` の中だけ）。
- **感想カード**: クリアの直後に「新しいゲームはどうでしたか？」のカードが重なったので、起動引数で「聞き済み」の印を立てて止めた
  （アプリのコードは変えていない）。
- **出ていく音**: 2〜10 秒の倍速の間のねこが出る所は、動かす音だけにした（出ていく音は 0〜2 秒の 1 回）。
- **お庭を歩くねこ**: 歩いて去るねこは盤の枠の外の上の段の脇を通るので、画面の右上の端で小さめに映る。
- **音声**: 効果音の元が 22.05kHz なので、AAC も 22.05kHz になった。
- **ffmpeg**: Mac に前から入っていた（Homebrew の版）ので、録画の中で盤が動いた秒を拾う（場面検出）のと出来の確認にだけ使った。組み立ては Swift だけ。
