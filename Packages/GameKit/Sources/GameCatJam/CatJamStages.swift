import Foundation

/// ねこのおでかけの 5 面（易 → 難）。`Scripts/catjam/emit_swift.py` が書く表なので手で直さない。
///
/// 盤は `Scripts/catjam/mine.py`（ランダムな配置を解く）と `climb.py`（山登りで難しくする）がソルバーで解いて掘り、
/// いまは難しさの幅が分かる 5 面を、面ごとに盤が大きくなる並び（4×4 → 5×5 → 6×6 → 7×7 → 8×8）で `grow.py` が選んで遊ぶ
/// （会長 2026-12-19: 5 面ぐらいで難易度の幅が分かるように・盤面の大きさ自体を増やしてほしい）。最短手数は 10・18・26・35・43 手。盤は 8×8 まで。
/// 居間（1〜2 面）、縁側（3〜4 面）、お座敷（5 面）。居間は猫とのれんだけ、縁側はぐっすり猫、お座敷は子ねこが入る。
/// `minimumMoves` はソルバーで確かめた最短手数で、テストが全面を解き直して一致を見る。
/// 文字は `CatJamBoard.parse` の書式（`.` 空き・`#` 家具・`g k c h t b` が毛色、隣り合う同じ毛色は大文字で書き分ける）。
enum CatJamStages {
    static let all: [CatJamStage] = [
        // 居間（1〜2 面）
        CatJamStage(number: 1, minimumMoves: 10, isRest: false, rows: [
            ".gg#",
            ".kk.",
            ".KK.",
            "....",
        ], doors: [CatJamDoor(.up, 1, width: 2, .kuro), CatJamDoor(.down, 1, width: 2, .gray)]),
        CatJamStage(number: 2, minimumMoves: 18, isRest: false, rows: [
            ".....",
            "kk...",
            "gg.#.",
            "...#.",
            "gg.cc",
        ], doors: [CatJamDoor(.down, 3, width: 2, .gray), CatJamDoor(.up, 1, width: 2, .cream), CatJamDoor(.down, 1, width: 2, .kuro)]),
        // 縁側（3〜4 面）
        CatJamStage(number: 3, minimumMoves: 26, isRest: false, rows: [
            "..tt..",
            "hh....",
            ".ggk#.",
            ".c.k..",
            ".c....",
            "..#bb.",
        ], doors: [CatJamDoor(.right, 5, width: 1, .chatora), CatJamDoor(.left, 1, width: 1, .blue), CatJamDoor(.right, 3, width: 1, .choco), CatJamDoor(.right, 0, width: 1, .gray), CatJamDoor(.down, 0, width: 1, .kuro), CatJamDoor(.down, 3, width: 1, .cream)], sleepers: [CatJamCell(row: 2, column: 1): 13, CatJamCell(row: 2, column: 3): 9]),
        CatJamStage(number: 4, minimumMoves: 35, isRest: false, rows: [
            "...#kK.",
            "....kK#",
            "...#cc.",
            "...hh.k",
            "..ccgGk",
            "....gG.",
            "....#..",
        ], doors: [CatJamDoor(.up, 2, width: 1, .gray), CatJamDoor(.up, 5, width: 2, .choco), CatJamDoor(.left, 2, width: 2, .kuro), CatJamDoor(.right, 0, width: 1, .cream)], sleepers: [CatJamCell(row: 0, column: 5): 8, CatJamCell(row: 4, column: 2): 12]),
        // お座敷（5 面）
        CatJamStage(number: 5, minimumMoves: 43, isRest: false, rows: [
            "..#k....",
            "...k.#.h",
            ".cc....h",
            "..g.#...",
            "...#h...",
            "..b.h...",
            "g.bB.#..",
            "g..tt...",
        ], doors: [CatJamDoor(.right, 2, width: 2, .kuro), CatJamDoor(.down, 2, width: 2, .cream), CatJamDoor(.left, 0, width: 1, .chatora), CatJamDoor(.up, 4, width: 1, .choco), CatJamDoor(.up, 6, width: 1, .gray), CatJamDoor(.down, 6, width: 1, .blue)]),
    ]

    /// 部屋（居間・縁側・お座敷）ごとの最初の面。
    static let roomFirstStages: [Int] = [1, 3, 5]
}
