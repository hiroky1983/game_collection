// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GameKit",
    // 文言の表（String Catalog）の開発言語（多言語① #2109）。表のキーは日本語の原文で、英語は訳を引く。
    defaultLocalization: "ja",
    // macOS も含めることで、SwiftUI を含む各ターゲットを `swift test`（macターゲット）で
    // シミュレータ抜きにビルド・検証できる。iOS 専用 API は使わず、必要なら #if os(iOS) で隔離する。
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "Core",             targets: ["Core"]),
        .library(name: "Game2048",         targets: ["Game2048"]),
        .library(name: "GameShogi",        targets: ["GameShogi"]),
        .library(name: "GameGomoku",       targets: ["GameGomoku"]),
        .library(name: "GameGo",           targets: ["GameGo"]),
        .library(name: "GameChess",        targets: ["GameChess"]),
        .library(name: "GameMinesweeper",  targets: ["GameMinesweeper"]),
        .library(name: "GameOthello",      targets: ["GameOthello"]),
        .library(name: "GamePoker",         targets: ["GamePoker"]),
        .library(name: "GameConcentration", targets: ["GameConcentration"]),
        .library(name: "GameBlackjack",     targets: ["GameBlackjack"]),
        .library(name: "GameDaifugo",       targets: ["GameDaifugo"]),
        .library(name: "GameMahjongSolitaire", targets: ["GameMahjongSolitaire"]),
        .library(name: "GameMahjong",      targets: ["GameMahjong"]),
        .library(name: "GameSudoku",       targets: ["GameSudoku"]),
        .library(name: "GameSolitaire",    targets: ["GameSolitaire"]),
        .library(name: "GameBlocks",       targets: ["GameBlocks"]),
        .library(name: "GameFreeCell",     targets: ["GameFreeCell"]),
        .library(name: "GameSpider",       targets: ["GameSpider"]),
        .library(name: "GameFifteen",     targets: ["GameFifteen"]),
        .library(name: "GameFruits",       targets: ["GameFruits"]),
        .library(name: "GameColorRelay",   targets: ["GameColorRelay"]),
        .library(name: "GameAnzan",        targets: ["GameAnzan"]),
        .library(name: "GameBackgammon",   targets: ["GameBackgammon"]),
        .library(name: "GameMancala",      targets: ["GameMancala"]),
        .library(name: "GameSpeed",        targets: ["GameSpeed"]),
        .library(name: "GameOldMaid",      targets: ["GameOldMaid"]),
        .library(name: "GameAkariKeshi",   targets: ["GameAkariKeshi"]),
        // サイコロ役づくり（#1752・企画倉庫）。
        .library(name: "GameDiceCombo",    targets: ["GameDiceCombo"]),
        .library(name: "HomerunCore",      targets: ["HomerunCore"]),
        .library(name: "GameHomerun",      targets: ["GameHomerun"]),
        .library(name: "GameShiritori",    targets: ["GameShiritori"]),
        .library(name: "GameRunner",       targets: ["GameRunner"]),
        .library(name: "GameHanafuda",     targets: ["GameHanafuda"]),
        // おじさんの荷物運びパズル（#1016・v1.1.11 でハブに公開 #1904）。
        .library(name: "GameOjisanPuzzle", targets: ["GameOjisanPuzzle"]),
        // ハーツ（#1884・企画倉庫）。
        .library(name: "GameHearts",       targets: ["GameHearts"]),
        // 線つなぎ（#2235・企画倉庫）。
        .library(name: "GameTsunagi",      targets: ["GameTsunagi"]),
        // ハノイの塔（#2003・企画倉庫）。
        .library(name: "GameHanoi",        targets: ["GameHanoi"]),
        // 四目並べ（#1738・企画倉庫）。
        .library(name: "GameYonmoku",      targets: ["GameYonmoku"]),
        // ルドー（#3376・企画倉庫）。
        .library(name: "GameLudo",         targets: ["GameLudo"]),
        .library(name: "GameCatPuzzle",    targets: ["GameCatPuzzle"]),
        // ねこの仕分けパズルのモック 4 案（#3569・企画倉庫）。
        .library(name: "GameCatSort",      targets: ["GameCatSort"]),
        // 会長の猫が主役の定番パズルのデモ 4 本（ねこ第二弾・企画倉庫）。
        .library(name: "GameCatSlide",     targets: ["GameCatSlide"]),
        .library(name: "GameCatJam",       targets: ["GameCatJam"]),
        .library(name: "GameCatIce",       targets: ["GameCatIce"]),
        .library(name: "GameCatWalk",      targets: ["GameCatWalk"]),
        .library(name: "GameCatSnake",     targets: ["GameCatSnake"]),
        .library(name: "MahjongTiles",     targets: ["MahjongTiles"]),
    ],
    targets: [
        // 純ロジックの層（#834 Step 0）。import は Foundation（と Observation）だけに限り、SwiftUI や
        // Apple 固有のフレームワークを持ち込まない。Core が `@_exported import CoreEngine` するので、
        // 各ゲーム・App の `import Core` はそのまま CoreEngine の型も見える。
        // 各ターゲットの `.copy("Resources/Localization")` は、そのモジュール自身の文言の表（String Catalog・#2109）。
        // コンパイルせずにそのまま同梱し、`StringTable` が実行時に読む（理由は StringTable.swift の説明）。
        .target(name: "CoreEngine",
                // トランプの効果音 4 種（CC0・出所は docs/design/card-sfx/assets-license.md・#2697）と、
                // 盤ゲームの着手音 5 種（CC0・出所は docs/design/board-sfx/assets-license.md・#2767）。
                resources: [.copy("Resources/Localization"), .copy("Resources/Sounds")]),
        // 具体物カードのドット絵（#1243・#1244）。神経衰弱とカードしりとりだけが使うので、Core から切り出して
        // 絵を描き足しても他のゲームのテストを走らせない（#2953）。
        .target(name: "CoreObjectArt",      dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        // 盤ゲームの遊び方の図（#2044）で共通に使う小さな盤。将棋・五目並べ・囲碁・チェス・オセロ・バックギャモン・四目並べだけが使うので
        // Core から切り出し、盤を直しても他のゲームのテストを走らせない（#2953）。
        .target(name: "CoreMiniBoard",      dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        // 遊び方の図（#2044）でトランプ系ゲームが共通で使う小さな札・列・置き場。
        // 11 本のゲームだけが使うので Core から切り出し、札を直しても他のゲームのテストを走らせない（#2953）。
        .target(name: "CoreMiniCard",       dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        // ソリティア・フリーセル・スパイダーの遊び方の図（#2044）。3 本だけが使うので Core から切り出し、
        // 図を直しても他のゲームのテストを走らせない（#2953）。
        .target(name: "CoreSolitaireFigures", dependencies: ["Core", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        // チャリンコおじさんのドット絵（走者のコマ・正面顔。#1092）。ランナー・ねこパズル・盆栽縁側だけが使うので
        // Core から切り出し、絵を直しても他のゲームのテストを走らせない（#2953）。
        .target(name: "CoreOjisanPixel",    dependencies: ["Core"],
                // おじさんの正面顔 3 表情（#2064。Codex 製 64×60・出所は docs/design/ojisan-pixel-pipeline）。
                resources: [.copy("Resources/Localization"),
                            .copy("Resources/OjisanFace_smile.png"),
                            .copy("Resources/OjisanFace_cheer.png"),
                            .copy("Resources/OjisanFace_frown.png")]),
        // 会長の猫（ハチワレ・赤い首輪に金の鈴）の絵 9 枚（#2250。出所は docs/design/cat-puzzle-2250/README.md）。
        // おじさんちのねこさがしとルドー（#3376）だけが使うので、おじさんのドット絵（上）と同じく Core の外の専用モジュールに置く。
        .target(name: "CoreCatArt",         dependencies: ["Core"],
                resources: [.copy("Resources/Localization"),
                            .copy("Resources/Cats")]),
        // 共通キャラクター「おじさん」のベクター版の図案（#700）。柵越えおじさん・盆栽縁側だけが使うので
        // Core から切り出し、図案を直しても他のゲームのテストを走らせない（#2953）。
        .target(name: "CoreOjisan",         dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "Core",               dependencies: ["CoreEngine"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "Game2048",           dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameShogi",          dependencies: ["Core", "CoreEngine", "CoreMiniBoard"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameGomoku",         dependencies: ["Core", "CoreEngine", "CoreMiniBoard"],
                resources: [.copy("Resources/Localization")]),
        // 囲碁（#398）。ルール・終局計算・MCTS はすべて純粋ロジックなので Core だけに依存する。
        .target(name: "GameGo",             dependencies: ["Core", "CoreEngine", "CoreMiniBoard"],
                resources: [.copy("Resources/Localization")]),
        // チェス（#462）。ルール・探索は純粋ロジックなので Core だけに依存する。
        .target(name: "GameChess",          dependencies: ["Core", "CoreEngine", "CoreMiniBoard"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameMinesweeper",    dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameOthello",        dependencies: ["Core", "CoreMiniBoard"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GamePoker",          dependencies: ["Core", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameConcentration",  dependencies: ["Core", "CoreObjectArt", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameBlackjack",      dependencies: ["Core", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameDaifugo",        dependencies: ["Core", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        // 数独（#262・元 #5）。生成アルゴリズムは純粋ロジックなので Core だけに依存する。
        // 乱数（`SplitMix64`）・探索の待ち行列（`BestFirstQueue`）は純ロジックのファイルから CoreEngine を
        // 直接 import するので、使うターゲットは CoreEngine への依存も明示する（#916）。
        .target(name: "GameSudoku",         dependencies: ["Core", "CoreEngine"],
                resources: [.copy("Resources/Localization")]),
        // ソリティア（クロンダイク・#397）。ルール・ソルバー・配札生成は純粋ロジックなので Core だけに依存する。
        .target(name: "GameSolitaire",      dependencies: ["Core", "CoreEngine", "CoreSolitaireFigures", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        // ブロック崩し（#463）。アクション枠の 1 本目で、**唯一 SpriteKit に依存するターゲット**。
        // ルール・当たり判定・得点は SpriteKit 非依存の純粋ロジックに分けてあるため、
        // 検証はこれまでどおりシミュレータ抜きの `swift test` で足りる。
        .target(name: "GameBlocks",         dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        // フリーセル（#492）。ルール・ソルバー・配札生成は純粋ロジックなので Core だけに依存する。
        .target(name: "GameFreeCell",       dependencies: ["Core", "CoreEngine", "CoreSolitaireFigures", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        // スパイダーソリティア（#717）。盤・配札・ソルバーは Core すら import しない純粋ロジックで、
        // 種の事前計算は `swiftc -O` で単体バイナリにして回す（`SpiderDealerTests` に手順）。
        .target(name: "GameSpider",         dependencies: ["Core", "CoreEngine", "CoreSolitaireFigures", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        // カードしりとり（#1243）。読みの判定・CPU の手は純粋ロジックで、絵は `CoreObjectArt` の
        // `ObjectCardArt`（神経衰弱 #1244 と共有するドット絵）を使う。
        .target(name: "GameShiritori",      dependencies: ["Core", "CoreObjectArt"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameFifteen",        dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        // おじさんの盆栽（#2361。もとは くっつきフルーツ #1319・企画倉庫）。落下・衝突・合体は SpriteKit に依存しない
        // 純粋ロジックで、落とす盆栽の抽選に CoreEngine の `SplitMix64` を使う。描画だけ SpriteKit（アクション枠の基盤規約）。
        .target(name: "GameFruits",         dependencies: ["Core", "CoreEngine", "CoreOjisanPixel"],
                resources: [.copy("Resources/Localization"),
                            // 盆栽 11 段の絵（会長提供・ChatGPT 生成。出どころは docs/design/bonsai/assets-license.md）。
                            .copy("Resources/Bonsai"),
                            // 縁側のおじさん（専用ドット絵ができるまでの代用。作業服おじさんから箱を消したコマ）。
                            .copy("Resources/BonsaiOjisan_hold.png")]),
        // いろリレー（#1320・企画倉庫）。色合わせのカードゲーム。出せるかの判定・CPU は純粋ロジックで、
        // 配りの乱数に CoreEngine の `SplitMix64` を使う。CPU の手番は大富豪と同じ `AITurnGuarded` の定石。
        .target(name: "GameColorRelay",     dependencies: ["Core", "CoreEngine", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        // ぱっと暗算（#1321・企画倉庫）。出題・表示の並び・合計は純粋ロジックで、出題の乱数に CoreEngine の
        // `SplitMix64` を使う。表示の進行は Model が待ち時間を返すだけで、時間は View の `.task` が待つ。
        .target(name: "GameAnzan",          dependencies: ["Core", "CoreEngine"],
                resources: [.copy("Resources/Localization")]),
        // バックギャモン（#1322・企画倉庫）。移動・叩き・ベアオフの判定と CPU の手順選びは純粋ロジックで、
        // サイコロの乱数に CoreEngine の `SplitMix64` を使う。CPU の手番はオセロと同じ `AITurnGuarded` の定石。
        .target(name: "GameBackgammon",     dependencies: ["Core", "CoreEngine", "CoreMiniBoard"],
                resources: [.copy("Resources/Localization")]),
        // マンカラ（#1626・企画倉庫）。種まき・取り・終局の回収と CPU の αβ 探索は純粋ロジックで、
        // 入門の無作為選択に CoreEngine の `SplitMix64` を使う。CPU の手番はオセロと同じ `AITurnGuarded` の定石。
        .target(name: "GameMancala",        dependencies: ["Core", "CoreEngine"],
                resources: [.copy("Resources/Localization")]),
        // スピード（#1323・企画倉庫）。手番の無い同時進行のトランプ。出せるかの判定と CPU の選択は純粋ロジックで、
        // 配りと反応の揺らぎに CoreEngine の `SplitMix64` を使う。CPU は `AITurnGuarded` ではなく、Model が
        // 「次に待つ時間」を返して View の `.task` が待つ形（ぱっと暗算と同じ）。
        .target(name: "GameSpeed",          dependencies: ["Core", "CoreEngine", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        // ババ抜き（#1577・企画倉庫）。配り・引き方・終局判定・CPU の選び方・顔の出方は `OldMaidGame`（純粋な値）で、
        // 乱数に CoreEngine の `SplitMix64` を使う。札の絵はトランプ共通基盤（#397・ジョーカー含む）。
        // CPU の手番はいろリレーと同じ `AITurnGuarded` の定石。
        .target(name: "GameOldMaid",        dependencies: ["Core", "CoreEngine", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        // 明かり消しパズル（#1883・企画倉庫）。押したマスと上下左右が入れ替わる 5×5 の盤。盤の規則・問題の逆生成・
        // 解の数え上げは純粋ロジックで、出題の乱数に CoreEngine の `SplitMix64` を使う。
        .target(name: "GameAkariKeshi",     dependencies: ["Core", "CoreEngine"],
                resources: [.copy("Resources/Localization")]),
        // サイコロ役づくり（#1752・企画倉庫）。1 人用のダイスゲーム。役の判定と得点は純粋ロジックで、
        // サイコロの乱数に CoreEngine の `SplitMix64` を使う。サイコロの絵はコードで描く。
        .target(name: "GameDiceCombo",      dependencies: ["Core", "CoreEngine"],
                resources: [.copy("Resources/Localization")]),
        // 柵越えおじさんのロジック層（#1348・プレミアム枠）。判定（2 軸・乱数なし）・日次台帳・蓄積。
        // 画面は `GameHomerun`。`Game` 接頭辞のディレクトリは画面の走査テスト（GameChromeTests）が
        // gameChrome を要求するため、画面を持たないロジック層はこの名前にしている。
        .target(name: "HomerunCore",        dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        // 柵越えおじさんの画面（#1348・企画倉庫。v1.1.8 では非公開・会長指示 2026-10-02）。打席・外野は 3D（RealityKit）。判定・台帳・蓄積は HomerunCore。
        // 時間は Model が「次に起こしてほしい時刻」を返し、View の `.task` が待つだけ（スピード・ぱっと暗算と同じ）。
        // 広告での回数回復・解析・Game Center への送信も入っている。
        // 打者おじさんの 3D モデル（Meshy 製・右打ちスイング 1 本入り USDZ）を同梱する。
        .target(name: "GameHomerun",        dependencies: ["Core", "CoreOjisan", "HomerunCore"],
                resources: [.copy("Resources/Localization"),
                            .copy("Resources/HomerunBatter.usdz"),
                            // ハブの特別枠の絵（#1761。会長提供・ロゴ入り横長 1206×804）。
                            .copy("Resources/HomerunHubHeroArtLogo.jpg"),
                            // 打席の操作の説明の図の元絵（#1763。ゾーン・カーソル無しの打席・前カメラ・2x 相当）。
                            .copy("Resources/HomerunTutorialShot.jpg"),
                            // 打席前・結果画面のおじさん（#1772。3D の構えを書き出した透明 PNG・3x）。撮り直し手順は HomerunToonView.swift。
                            .copy("Resources/HomerunOjisanStance.png"),
                            // 10 球後の結果の演出のおじさんの絵 5 枚（会長作成・2026-10-05・長辺 750px の透明 PNG）。
                            .copy("Resources/Finale")]),
        // チャリンコおじさん（#494）。アクション枠の2本目。地形・ジャンプ・当たり判定は
        // SpriteKit に依存しない純粋ロジックなので Core だけに依存する。
        .target(name: "GameRunner",         dependencies: ["Core", "CoreEngine", "CoreOjisanPixel"],
                resources: [.copy("Resources/Localization")]),
        // 花札こいこい（#495）。札の絵柄・役の判定・CPU はすべて純粋ロジックなので
        // Core だけに依存する。麻雀牌のような共有描画基盤は持たない（花札は他ゲームと札を共有しない）。
        .target(name: "GameHanafuda",       dependencies: ["Core", "CoreEngine"],
                // 札 48 枚の絵（#2188。Codex 製・出所は docs/design/hanafuda-cards）。
                resources: [.copy("Resources/Localization"),
                            .copy("Resources/Cards")]),
        // おじさんの荷物運びパズル（#1016・v1.1.11 で公開 #1904）。連結判定・消去・重力・連鎖は SwiftUI 非依存の純粋ロジックなので
        // Core だけに依存する（乱数の `SplitMix64` を純ロジックのファイルから直に使うので CoreEngine も）。
        .target(name: "GameOjisanPuzzle",   dependencies: ["Core", "CoreEngine"],
                // 作業服おじさんの全身ドット絵 4 コマ（#1909。Codex 製・出所は docs/design/ojisan-pixel-pipeline）。
                resources: [.copy("Resources/Localization"),
                            .copy("Resources/OjisanWork_carry_light_smile.png"),
                            .copy("Resources/OjisanWork_carry_heavy_pain_sweat.png"),
                            .copy("Resources/OjisanWork_limit_back_pain.png"),
                            .copy("Resources/OjisanWork_fallen_face_down_crying.png"),
                            // 入院の結果に出すベッドのおじさん（#2064。Codex 製 83×64）。
                            .copy("Resources/OjisanWork_hospital_bed.png"),
                            // 荷物 5 種のドット絵（#2115。Codex 製 24×24・出所は docs/design/ojisan-pixel-pipeline）。
                            .copy("Resources/OjisanLuggage_1_zabuton.png"),
                            .copy("Resources/OjisanLuggage_2_suika.png"),
                            .copy("Resources/OjisanLuggage_3_coolerbox.png"),
                            .copy("Resources/OjisanLuggage_4_polytank.png"),
                            .copy("Resources/OjisanLuggage_5_beercase.png")]),
        // ハーツ（#1884・企画倉庫）。出せる札・巡の決着・CPU の選択は純粋ロジックで、配りの乱数に CoreEngine の
        // `SplitMix64` を使う。札の絵は Core のトランプ共通描画（#397）。CPU の手番は大富豪と同じ `AITurnGuarded` の定石。
        .target(name: "GameHearts",         dependencies: ["Core", "CoreEngine", "CoreMiniCard"],
                resources: [.copy("Resources/Localization")]),
        // 線つなぎ（#2235・企画倉庫）。問題の生成（解が 1 つに絞れたものだけ採る）・解の数え上げ・線の判定は
        // 純粋ロジックで、生成の乱数に CoreEngine の `SplitMix64` を使う。絵はコード描画だけ（画像を持たない）。
        .target(name: "GameTsunagi",        dependencies: ["Core", "CoreEngine"],
                resources: [.copy("Resources/Localization")]),
        // ハノイの塔（#2003・企画倉庫）。移動の可否・最少手順は純粋ロジックで、乱数は使わない。円盤はコード描画。
        .target(name: "GameHanoi",          dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        // 四目並べ（#1738・企画倉庫）。落下・勝ちの判定と CPU の αβ 探索（ビットボード）は純粋ロジックで、
        // 弱い段の外しの乱数に CoreEngine の `SplitMix64` を使う。CPU の手番は五目並べと同じ `AITurnGuarded` の定石。
        .target(name: "GameYonmoku",        dependencies: ["Core", "CoreEngine", "CoreMiniBoard"],
                resources: [.copy("Resources/Localization")]),
        // ルドー（#3376・v1.1.18 でハブに公開）。盤の座標・移動・取り・ゴール・合法手と CPU の駒選びは純粋ロジックで、
        // サイコロの乱数に CoreEngine の `SplitMix64` を使う。CPU の手番はバックギャモンと同じ `AITurnGuarded` の定石。
        // 案内役の猫の絵は `CoreCatArt`（ねこさがしと共有）。
        .target(name: "GameLudo",           dependencies: ["Core", "CoreEngine", "CoreCatArt"],
                resources: [.copy("Resources/Localization")]),
        // ねこの仕分けパズルのモック 4 案（#3569・企画倉庫）。器・柄つきの猫・上だけ動かす・取り消しの共通エンジンに、
        // 遊び方ごとの差分（注ぐ量・行列が消える・母猫・こたつの固定）を持たせる。問題は SplitMix64 で配り、
        // ソルバーで解けると確かめたものだけを出す。猫・器はコード描画だけ（画像を持たない）。
        .target(name: "GameCatSort",        dependencies: ["Core", "CoreEngine", "CoreOjisanPixel"],
                resources: [.copy("Resources/Localization")]),
        // ねこ第二弾のデモ（企画倉庫）: スライド脱出・氷すべり・一筆書き・スネークを会長の猫で。
        .target(name: "GameCatSlide",       dependencies: ["Core", "CoreEngine", "CoreCatArt", "CoreOjisanPixel"],
                resources: [.copy("Resources/Localization")]),
        // ねこのおでかけ（企画倉庫）: ねこの通り道の色つき版。毛色ちがいの猫を同じ毛色の猫ドアから外へ出す。
        // 猫の絵は CoreCatArt の寝ている絵の色違い（Resources/Cats）。
        .target(name: "GameCatJam",         dependencies: ["Core", "CoreEngine", "CoreOjisanPixel"],
                resources: [.copy("Resources/Localization"),
                            .copy("Resources/Cats")]),
        .target(name: "GameCatIce",         dependencies: ["Core", "CoreEngine", "CoreCatArt", "CoreOjisanPixel"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameCatWalk",        dependencies: ["Core", "CoreEngine", "CoreCatArt", "CoreOjisanPixel"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameCatSnake",       dependencies: ["Core", "CoreEngine", "CoreCatArt", "CoreOjisanPixel"],
                resources: [.copy("Resources/Localization")]),
        // おじさんちのねこさがし（#2250・v1.1.14 でハブに公開）。問題の生成（解が 1 つに絞れたものだけ採る）・解の数え上げ・
        // 矛盾の判定は純粋ロジックで、生成の乱数に CoreEngine の `SplitMix64` を使う。
        .target(name: "GameCatPuzzle",      dependencies: ["Core", "CoreEngine", "CoreOjisanPixel", "CoreCatArt"],
                resources: [.copy("Resources/Localization")]),
        // 牌の絵柄と描画。麻雀ソリティアと四人打ち麻雀(#106)で共有するのでゲームの外に置く。
        .target(name: "MahjongTiles",       dependencies: ["Core"],
                resources: [.copy("Resources/Localization")]),
        .target(name: "GameMahjongSolitaire", dependencies: ["Core", "MahjongTiles", "CoreEngine"],
                resources: [.copy("Resources/Localization")]),
        // 四人打ち麻雀（#106）。牌の描画は上の共有部品を使い、独自に描き直さない。
        .target(name: "GameMahjong",        dependencies: ["Core", "MahjongTiles"],
                resources: [.copy("Resources/Localization")]),
        // テストの共通部品（#529。ソース走査の読み口・非同期タスクのゲート）。製品には含めず、
        // テストターゲットからだけ依存する。
        .target(name: "GameKitTestSupport", path: "Tests/GameKitTestSupport"),
        // テスト用の Core の差し替え部品（#841。メモリ上の中断データ置き場・触覚フィードバックのスパイ・
        // 解析イベントのスパイ）。GameKitTestSupport と違って Core に依存するので別ターゲットにする。製品には含めない。
        .target(name: "CoreTestSupport",    dependencies: ["Core"]),
        // チャリンコおじさんの自動操縦（#1150）。横断のテスト 5 本と GameRunnerTests が同じ塊を
        // 持っていたのを 1 本に寄せた。GameRunner に依存するので CoreTestSupport とも分ける
        // （寄せ先を CoreTestSupport にすると、GameRunner を使わないテストまで巻き込む）。
        .target(name: "GameRunnerTestSupport", dependencies: ["GameRunner"], path: "Tests/GameRunnerTestSupport"),
        // 上の部品を製品コードが import していないことと、テスト側に同じ実装が再び増えていないことの走査。
        .testTarget(name: "CoreTestSupportTests", dependencies: ["CoreEngine", "CoreTestSupport", "GameKitTestSupport"]),
        // 配色（#187 のダークモード対応）はゲーム横断の共有資産なので Core 単体で検証する。
        // 多言語（#2109）。表示言語の決め方・文言の表の引き方と、全モジュール・App の表の検査（訳し漏れ・
        // 書式の食い違い・同梱漏れ）。表は JSON をそのまま読むので、英語の表示もシミュレータ無しで確かめられる。
        .testTarget(name: "LocalizationTests", dependencies: ["Core", "CoreEngine", "GameKitTestSupport"]),
        .testTarget(name: "ThemeTests",       dependencies: ["Core", "GameKitTestSupport"]),
        .testTarget(name: "PixelArtTests",    dependencies: ["Core", "CoreOjisanPixel"]),
        // 広告枠（バナー）の生成判断。実際の GADBannerView は端末側なので、判断だけを純粋関数で検証する。
        .testTarget(name: "AdsTests",         dependencies: ["Core", "GameKitTestSupport"]),
        // 画面の広さに応じた適応レイヤ（#458 の iPad 対応）。判定と数値を Core に集約しているため、
        // レイアウトの正しさはシミュレータを起動しなくてもここで検証できる。
        .testTarget(name: "LayoutTests",      dependencies: ["Core", "GameKitTestSupport"]),
        // ハブ最上部の「つづき・最近」行（#660）。行は App ターゲットにあるが、並び順と
        // 打ち切りの規則は Core の純粋関数なので、シミュレータ無しでここで固定できる。
        // 「続きから」の判定（#809）は、対象外の宣言を持つチャリンコおじさんと、終局後も見返しを
        // 残す将棋・チェスを Model で決着させて確かめる。
        .testTarget(name: "RecentGamesTests", dependencies: [
            "Core", "Game2048", "GameRunner", "GameShogi", "GameChess",
            "GameKitTestSupport", "CoreTestSupport",
        ]),
        // 中断したゲームのお知らせ（#663）。対象外の宣言を持つチャリンコおじさんと、既定のまま使う
        // 2048 を並べて、宣言が規則に届いていることまで確かめる。終局後も見返しを保存する将棋・
        // チェスは、決着済みの局に予約しないことを Model を通して確かめる。
        .testTarget(name: "ResumeReminderTests", dependencies: [
            "Core", "Game2048", "GameRunner", "GameShogi", "GameChess", "GameMahjong",
            "MahjongTiles", "GameKitTestSupport", "CoreTestSupport",
        ]),
        // 再エンゲージメント通知（#1193）。#663 とは別の判定・別の許諾のため、テストも分ける。
        .testTarget(name: "ReengagementReminderTests", dependencies: ["Core", "CoreTestSupport", "GameKitTestSupport"]),
        // 盤ゲーム（将棋・チェス）の共通の枠（#530）。値も重なり順も「両方で同じ」であることが
        // 性質そのものなので、各ゲームではなく Core 単体で検証する。
        .testTarget(name: "BoardGameChromeTests", dependencies: ["Core", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameChromeTests",   dependencies: ["Core", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "OjisanTests",       dependencies: ["Core", "CoreOjisan"]),
        .testTarget(name: "Game2048Tests",    dependencies: ["Game2048", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameShogiTests",   dependencies: ["GameShogi", "CoreEngine", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameGomokuTests",  dependencies: ["GameGomoku", "CoreEngine", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameGoTests",      dependencies: ["GameGo", "CoreTestSupport"]),
        .testTarget(name: "GameChessTests",   dependencies: ["GameChess", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameMinesweeperTests", dependencies: ["GameMinesweeper", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameOthelloTests", dependencies: ["GameOthello", "CoreEngine", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GamePokerTests",          dependencies: ["GamePoker", "GameKitTestSupport", "CoreTestSupport", "CoreMiniCard"]),
        .testTarget(name: "GameConcentrationTests",  dependencies: ["GameConcentration", "CoreObjectArt", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameBlackjackTests",       dependencies: ["GameBlackjack", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameDaifugoTests",         dependencies: ["GameDaifugo", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameSudokuTests",          dependencies: ["GameSudoku", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameSolitaireTests",       dependencies: ["GameSolitaire", "CoreSolitaireFigures", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameBlocksTests",         dependencies: ["GameBlocks", "CoreTestSupport"]),
        .testTarget(name: "GameFreeCellTests",       dependencies: ["GameFreeCell", "CoreSolitaireFigures", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameSpiderTests",         dependencies: ["GameSpider", "CoreSolitaireFigures", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameShiritoriTests",      dependencies: ["GameShiritori", "CoreObjectArt", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameFifteenTests",        dependencies: ["GameFifteen", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameFruitsTests",         dependencies: ["GameFruits", "CoreOjisanPixel", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameColorRelayTests",     dependencies: ["GameColorRelay", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameAnzanTests",          dependencies: ["GameAnzan", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameBackgammonTests",     dependencies: ["GameBackgammon", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameMancalaTests",        dependencies: ["GameMancala", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameSpeedTests",          dependencies: ["GameSpeed", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameOldMaidTests",        dependencies: ["GameOldMaid", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameAkariKeshiTests",     dependencies: ["GameAkariKeshi", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameDiceComboTests",      dependencies: ["GameDiceCombo", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "HomerunCoreTests",        dependencies: ["HomerunCore"]),
        .testTarget(name: "GameHomerunTests",        dependencies: ["GameHomerun", "HomerunCore", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameRunnerTests",         dependencies: ["GameRunner", "CoreOjisanPixel", "GameRunnerTestSupport", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameHanafudaTests",       dependencies: ["GameHanafuda", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameOjisanPuzzleTests",   dependencies: ["GameOjisanPuzzle", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameHeartsTests",         dependencies: ["GameHearts", "CoreEngine", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameTsunagiTests",        dependencies: ["GameTsunagi", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameHanoiTests",          dependencies: ["GameHanoi", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameYonmokuTests",        dependencies: ["GameYonmoku", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameLudoTests",           dependencies: ["GameLudo", "GameKitTestSupport", "CoreTestSupport", "CoreEngine"]),
        .testTarget(name: "GameCatPuzzleTests",      dependencies: ["GameCatPuzzle", "GameKitTestSupport", "CoreTestSupport", "CoreEngine"]),
        .testTarget(name: "GameCatSortTests",        dependencies: ["GameCatSort", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameCatSlideTests",       dependencies: ["GameCatSlide", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameCatJamTests",         dependencies: ["GameCatJam", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameCatIceTests",         dependencies: ["GameCatIce", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameCatWalkTests",        dependencies: ["GameCatWalk", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameCatSnakeTests",       dependencies: ["GameCatSnake", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameMahjongSolitaireTests", dependencies: ["GameMahjongSolitaire", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "GameMahjongTests",           dependencies: ["GameMahjong", "GameKitTestSupport", "CoreTestSupport"]),
        .testTarget(name: "MahjongTilesTests",          dependencies: ["MahjongTiles"]),
        // 触覚フィードバックは全ゲーム横断のため 1 ターゲットにまとめる（スパイ実装の重複を避ける）。
        .testTarget(name: "FeedbackTests", dependencies: [
            "Core", "Game2048", "GameShogi", "GameGomoku", "GameMinesweeper",
            "GameOthello", "GamePoker", "GameConcentration", "GameBlackjack", "GameDaifugo",
            "GameMahjongSolitaire", "GameMahjong", "GameSudoku", "GameGo", "GameSolitaire",
            "GameChess", "GameBlocks", "GameFreeCell", "GameRunner", "GameRunnerTestSupport",
            "GameHanafuda", "GameSpider", "GameShiritori", "GameFifteen", "CoreTestSupport",
        ]),
        // ゲーム間レコメンドも全ゲーム横断（決着の数え上げを全 Model で検証する）。
        .testTarget(name: "RecommendationTests", dependencies: [
            "Core", "Game2048", "GameShogi", "GameGomoku", "GameMinesweeper",
            "GameOthello", "GamePoker", "GameConcentration", "GameBlackjack", "GameDaifugo",
            "GameMahjongSolitaire", "GameMahjong", "GameSudoku", "GameGo", "GameSolitaire",
            "GameChess", "GameBlocks", "GameFreeCell", "GameRunner",
            "GameHanafuda", "GameSpider", "GameShiritori", "GameFifteen", "GameHomerun", "GameOjisanPuzzle", "GameAnzan",
            "GameColorRelay", "GameFruits", "GameDiceCombo", "GameCatPuzzle", "GameSpeed", "GameOldMaid", "GameHearts",
            "GameLudo", "GameKitTestSupport", "CoreTestSupport",
        ]),
        // プレイ記録（#115）も全ゲーム横断（どのゲームがどの指標を記録するかを全 Model で検証する）。
        .testTarget(name: "PlayRecordTests", dependencies: [
            "Core", "Game2048", "GameShogi", "GameGomoku", "GameMinesweeper",
            "GameOthello", "GamePoker", "GameConcentration", "GameBlackjack", "GameDaifugo",
            "GameMahjongSolitaire", "GameMahjong", "GameSudoku", "GameGo", "GameSolitaire",
            "GameChess", "GameBlocks", "GameFreeCell", "GameRunner", "GameRunnerTestSupport",
            "GameHanafuda", "GameSpider", "GameShiritori", "GameFifteen", "CoreTestSupport",
            "GameAnzan", "GameAkariKeshi", "GameTsunagi", "GameHanoi", "GameOjisanPuzzle", "GameSpeed", "GameCatPuzzle", "GameKitTestSupport",
        ]),
        // 遊び方ガイド（#118）も全ゲーム横断（全ゲームぶんの文言と初回フラグの永続化を検証する）。
        .testTarget(name: "HowToPlayTests", dependencies: [
            "Core", "Game2048", "GameShogi", "GameGomoku", "GameMinesweeper",
            "GameOthello", "GamePoker", "GameConcentration", "GameBlackjack", "GameDaifugo",
            "GameMahjongSolitaire", "GameMahjong", "GameSudoku", "GameGo", "GameSolitaire",
            "GameChess", "GameBlocks", "GameFreeCell", "GameRunner",
            "GameHanafuda", "GameSpider", "GameShiritori", "GameFifteen", "GameFruits", "GameColorRelay",
            "GameAnzan", "GameBackgammon", "GameMancala", "GameSpeed", "GameHomerun", "GameOjisanPuzzle",
            "GameOldMaid",
            "GameHearts",
            "GameTsunagi", "GameAkariKeshi",
            "GameDiceCombo", "GameHanoi",
            "GameYonmoku", "GameCatPuzzle", "GameLudo",
            "GameKitTestSupport",
        ]),
        // 解析イベント（#158）も全ゲーム横断（1プレイ 1 組の発火を全 Model で検証する）。
        .testTarget(name: "AnalyticsTests", dependencies: [
            "Core", "Game2048", "GameShogi", "GameGomoku", "GameMinesweeper",
            "GameOthello", "GamePoker", "GameConcentration", "GameBlackjack", "GameDaifugo",
            "GameMahjongSolitaire", "GameMahjong", "GameSudoku", "GameGo", "GameSolitaire",
            "GameChess", "GameBlocks", "GameFreeCell", "GameRunner", "GameRunnerTestSupport",
            "GameHanafuda", "GameSpider", "GameShiritori", "GameFifteen", "GameFruits", "GameColorRelay",
            "GameAnzan", "GameBackgammon", "GameMancala", "GameSpeed", "GameHomerun", "GameOjisanPuzzle", "GameKitTestSupport", "CoreTestSupport",
            "GameTsunagi", "GameAkariKeshi", "GameYonmoku", "GameLudo",
        ]),
        // Game Center（#289）も全ゲーム横断（どのゲームがどのリーダーボードへ送るかを全 Model で検証する）。
        .testTarget(name: "GameCenterTests", dependencies: [
            "Core", "Game2048", "GameShogi", "GameGomoku", "GameMinesweeper",
            "GameOthello", "GamePoker", "GameConcentration", "GameBlackjack", "GameDaifugo",
            "GameMahjongSolitaire", "GameMahjong", "GameSudoku", "GameGo", "GameSolitaire",
            "GameChess", "GameBlocks", "GameFreeCell", "GameRunner", "GameRunnerTestSupport",
            "GameHanafuda", "GameSpider", "GameShiritori", "GameFifteen", "GameFruits", "GameColorRelay",
            "GameAnzan", "GameBackgammon", "GameMancala", "GameSpeed", "GameHomerun", "GameOjisanPuzzle", "GameKitTestSupport", "CoreTestSupport",
            "GameTsunagi", "GameAkariKeshi", "GameYonmoku", "GameLudo",
        ]),
        // VoiceOver の読み上げ文（#188）も盤面を持つゲーム横断。
        // 読み上げ文の生成は純関数に切り出してあるので、View を組まずに検証できる。
        // Reduce Motion 追従（#210）の共通レイヤーも同じアクセシビリティ横断の関心なのでここに置く。
        .testTarget(name: "AccessibilityTests", dependencies: [
            "Core", "GameShogi", "GameGomoku", "GameMinesweeper", "GameOthello",
            "GameDaifugo", "GameMahjongSolitaire", "GameMahjong", "MahjongTiles", "GameSudoku",
            "GameGo", "GameSolitaire", "GameChess", "GameBlocks", "GameFreeCell",
            "GameHanafuda", "GameSpider", "GameKitTestSupport",
        ]),
        // 評価リクエストも全ゲーム横断（勝敗の振り分けを全 Model で検証する）。
        .testTarget(name: "ReviewRequestTests", dependencies: [
            "Core", "Game2048", "GameShogi", "GameGomoku", "GameMinesweeper",
            "GameOthello", "GamePoker", "GameConcentration", "GameBlackjack", "GameDaifugo",
            "GameMahjongSolitaire", "GameMahjong", "GameSudoku", "GameGo", "GameSolitaire",
            "GameChess", "GameBlocks", "GameFreeCell", "GameRunner", "GameRunnerTestSupport",
            "GameHanafuda", "GameSpider", "GameShiritori", "GameFifteen", "CoreTestSupport",
        ]),
    ]
)
