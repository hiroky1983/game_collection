import Foundation

/// ねこのおでかけの 5 面（易 → 難）。`Scripts/catjam/emit_swift.py` が書く表なので手で直さない。
///
/// 盤は `Scripts/catjam/mine.py`（ランダムな配置を解く）と `climb.py`（山登りで難しくする）がソルバーで解いて掘り、
/// いまは難しさの幅が分かる 5 面を、面ごとに盤が大きくなる並び（6×6 → 7×7 → 8×8 → 9×9 → 10×10）で `grow.py` が選んで遊ぶ
/// （会長 2026-12-19: 5 面ぐらいで難易度の幅が分かるように・盤面の大きさ自体を増やしてほしい、
/// 2026-12-20: 8×8 だと少ない）。最短手数は 23・31・37・42・49 手。盤は 10×10 まで。
/// 居間（1 面）、縁側（2 面）、お座敷（3〜5 面）。居間は猫とのれんだけ、縁側はぐっすり猫、お座敷は子ねこが入る。
/// `minimumMoves` はソルバーで確かめた最短手数で、テストが全面を解き直して一致を見る。
/// 文字は `CatJamBoard.parse` の書式（`.` 空き・`#` 家具・`g k c h t b` が毛色、隣り合う同じ毛色は大文字で書き分ける）。
enum CatJamStages {
    static let all: [CatJamStage] = [
        // 居間（1 面）
        CatJamStage(number: 1, minimumMoves: 23, isRest: false, rows: [
            ".#....",
            "..#...",
            ".g#c..",
            "#gCc#k",
            "h.C..k",
            "h.....",
        ], doors: [CatJamDoor(.right, 1, width: 2, .gray), CatJamDoor(.up, 5, width: 1, .choco), CatJamDoor(.up, 0, width: 1, .cream), CatJamDoor(.left, 4, width: 2, .kuro)]),
        // 縁側（2 面）
        CatJamStage(number: 2, minimumMoves: 31, isRest: false, rows: [
            "...#kK.",
            "....kK#",
            "...#hh.",
            "...cc.k",
            "..CCgGk",
            "....gG.",
            ".......",
        ], doors: [CatJamDoor(.up, 2, width: 1, .gray), CatJamDoor(.up, 5, width: 2, .choco), CatJamDoor(.left, 2, width: 2, .kuro), CatJamDoor(.right, 0, width: 1, .cream)], sleepers: [CatJamCell(row: 0, column: 5): 8, CatJamCell(row: 4, column: 2): 10]),
        // お座敷（3〜5 面）
        CatJamStage(number: 3, minimumMoves: 37, isRest: false, rows: [
            "..hk....",
            "..hk.#..",
            "#cc.....",
            "..g.#...",
            "...#h...",
            "g.b.h...",
            "g.b.b#..",
            "...tt...",
        ], doors: [CatJamDoor(.right, 0, width: 2, .kuro), CatJamDoor(.down, 4, width: 2, .cream), CatJamDoor(.right, 2, width: 1, .chatora), CatJamDoor(.up, 4, width: 1, .choco), CatJamDoor(.up, 6, width: 1, .gray), CatJamDoor(.down, 6, width: 1, .blue)]),
        CatJamStage(number: 4, minimumMoves: 42, isRest: false, rows: [
            ".ccbbB#..",
            "bb..cBtt.",
            ".h..cC...",
            "..gg.C.h.",
            "...h.tth.",
            "b.....#..",
            "b..#..b..",
            "...k#.b..",
            ".........",
        ], doors: [CatJamDoor(.right, 5, width: 1, .chatora), CatJamDoor(.down, 7, width: 1, .blue), CatJamDoor(.right, 0, width: 1, .blue), CatJamDoor(.up, 4, width: 2, .gray), CatJamDoor(.up, 2, width: 1, .choco), CatJamDoor(.up, 0, width: 1, .choco), CatJamDoor(.left, 1, width: 1, .cream), CatJamDoor(.left, 6, width: 2, .cream), CatJamDoor(.right, 4, width: 1, .kuro)]),
        CatJamStage(number: 5, minimumMoves: 49, isRest: false, rows: [
            "..cc.h.ttk",
            ".CCHHhH..k",
            "....k.H.tt",
            "...gk..#..",
            "..g....k..",
            "t.g......#",
            "t.GG......",
            "...tt#kt..",
            "..#....t..",
            "..........",
        ], doors: [CatJamDoor(.left, 5, width: 2, .kuro), CatJamDoor(.left, 3, width: 1, .kuro), CatJamDoor(.right, 7, width: 1, .choco), CatJamDoor(.left, 8, width: 2, .choco), CatJamDoor(.right, 1, width: 1, .gray), CatJamDoor(.down, 4, width: 1, .gray), CatJamDoor(.up, 5, width: 1, .chatora), CatJamDoor(.right, 6, width: 1, .chatora), CatJamDoor(.down, 5, width: 2, .cream)]),
    ]

    /// 部屋（居間・縁側・お座敷）ごとの最初の面。
    static let roomFirstStages: [Int] = [1, 2, 3]
}
