import Foundation

/// ねこのおでかけの 5 面（易 → 難）。`Scripts/catjam/emit_swift.py` が書く表なので手で直さない。
///
/// 盤は `Scripts/catjam/mine.py`（ランダムな配置を解く）と `climb.py`（山登りで難しくする）がソルバーで解いて掘り、
/// `select.py` が 60 面（stages60.json）を選んだ。いまはその中から、難しさの幅が分かる 5 面を `trial.py` が抜いて遊ぶ
/// （会長 2026-12-19: 60 面は一旦要らない、5 面ぐらいで難易度の幅が分かるように）。最短手数は 10・19・25・31・38 手。盤は 7×7 まで。
/// 居間（1〜2 面）、縁側（3 面）、お座敷（4〜5 面）。居間は猫とのれんだけ、縁側はぐっすり猫、お座敷は子ねこが入る。
/// `minimumMoves` はソルバーで確かめた最短手数で、テストが全面を解き直して一致を見る。
/// 文字は `CatJamBoard.parse` の書式（`.` 空き・`#` 家具・`g k c h t b` が毛色、隣り合う同じ毛色は大文字で書き分ける）。
enum CatJamStages {
    static let all: [CatJamStage] = [
        // 居間（1〜2 面）
        CatJamStage(number: 1, minimumMoves: 10, isRest: false, rows: [
            ".g...",
            ".g...",
            ".cc..",
            ".CC..",
            ".kk.#",
        ], doors: [CatJamDoor(.left, 3, width: 2, .gray), CatJamDoor(.up, 2, width: 2, .kuro), CatJamDoor(.down, 1, width: 2, .cream)]),
        CatJamStage(number: 2, minimumMoves: 19, isRest: false, rows: [
            ".#.kk",
            ".#...",
            "cc#..",
            "..hcc",
            "..hgg",
        ], doors: [CatJamDoor(.down, 0, width: 2, .kuro), CatJamDoor(.down, 3, width: 2, .cream), CatJamDoor(.up, 3, width: 2, .gray), CatJamDoor(.left, 2, width: 2, .choco)]),
        // 縁側（3 面）
        CatJamStage(number: 3, minimumMoves: 25, isRest: false, rows: [
            ".g.ht.",
            ".g.ht.",
            "h.cc#.",
            "h.#..t",
            "...#.t",
            ".#..kk",
        ], doors: [CatJamDoor(.right, 3, width: 2, .choco), CatJamDoor(.down, 2, width: 2, .kuro), CatJamDoor(.down, 0, width: 1, .chatora), CatJamDoor(.up, 2, width: 2, .cream), CatJamDoor(.up, 5, width: 1, .gray)], sleepers: [CatJamCell(row: 0, column: 1): 5, CatJamCell(row: 0, column: 4): 6]),
        // お座敷（4〜5 面）
        CatJamStage(number: 4, minimumMoves: 31, isRest: false, rows: [
            ".k#...",
            "gh#...",
            "gh....",
            "bbt.g.",
            "#.ccg.",
            ".#.tt.",
        ], doors: [CatJamDoor(.down, 2, width: 1, .gray), CatJamDoor(.left, 3, width: 1, .cream), CatJamDoor(.right, 4, width: 1, .chatora), CatJamDoor(.right, 2, width: 2, .choco), CatJamDoor(.up, 0, width: 2, .blue), CatJamDoor(.down, 3, width: 1, .kuro)], sleepers: [CatJamCell(row: 3, column: 2): 14]),
        CatJamStage(number: 5, minimumMoves: 38, isRest: false, rows: [
            "....g.",
            "..h#g.",
            "c.h#..",
            "...g#.",
            "t#kg..",
            "..kcc.",
        ], doors: [CatJamDoor(.up, 4, width: 1, .kuro), CatJamDoor(.right, 1, width: 1, .cream), CatJamDoor(.right, 2, width: 2, .choco), CatJamDoor(.left, 0, width: 2, .gray), CatJamDoor(.up, 3, width: 1, .chatora)]),
    ]

    /// 部屋（居間・縁側・お座敷）ごとの最初の面。
    static let roomFirstStages: [Int] = [1, 3, 4]
}
