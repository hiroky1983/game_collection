import Foundation

/// 1 面ぶんの表（盤の文字・ドア・ぐっすり猫・最短手数）。
struct CatJamStageSpec: Sendable {
    let rows: [String]
    let doors: [CatJamDoor]
    /// 猫のマスのどれか → 起きる手数（盤全体の手数）。
    let sleepers: [CatJamCell: Int]
    let minimumMoves: Int
}

/// ねこのおでかけの 12 面（易 → 難）。
///
/// 盤は自前の探索（ランダムな配置のうち、A* のソルバー `CatJamSolver` で解け、最短手数が狙いの幅に入り、
/// 「猫どうしの譲り合い」の手数＝最短手数 − 猫が 1 匹ずつ出る手数の合計（`independentMoves`）が多いものを選ぶ）で作った。
/// 4×4（2〜3 匹）→ 5×5（4〜5 匹）→ 6×6（6〜8 匹）。7 面から 5 色・9 面から 6 色（首輪の目印が出る）、
/// 11・12 面はぐっすり猫（盤全体で何手か指されるまで動かない）が入る。
/// `minimumMoves` はソルバーで確かめた最短手数で、テストが全面を解き直して一致を見る。
/// 文字は `CatJamBoard.parse` の書式（`.` 空き・`#` 家具・`g k c h t b` が毛色、隣り合う同じ毛色は大文字で書き分ける）。
enum CatJamStages {
    private static let stages: [CatJamStageSpec] = [
        // 1: 黒い猫を横へよけてから、サバ白を下のドアへ。
        CatJamStageSpec(rows: [
            "....",
            ".g..",
            ".g..",
            "kk..",
        ], doors: [
            CatJamDoor(.down, 1, width: 1, .gray),
            CatJamDoor(.up, 0, width: 2, .kuro),
        ], sleepers: [:], minimumMoves: 4),
        // 2
        CatJamStageSpec(rows: [
            "....",
            "k...",
            "k.gg",
            "#cc.",
        ], doors: [
            CatJamDoor(.down, 2, width: 2, .gray),
            CatJamDoor(.left, 1, width: 2, .kuro),
            CatJamDoor(.up, 1, width: 2, .cream),
        ], sleepers: [:], minimumMoves: 7),
        // 3: 同じ毛色の猫が 2 匹（ドアは 1 つ）。
        CatJamStageSpec(rows: [
            ".....",
            "...ck",
            "...ck",
            "..gg.",
            ".GG##",
        ], doors: [
            CatJamDoor(.up, 2, width: 2, .gray),
            CatJamDoor(.left, 1, width: 2, .kuro),
            CatJamDoor(.right, 1, width: 2, .cream),
        ], sleepers: [:], minimumMoves: 9),
        // 4: 4 色。
        CatJamStageSpec(rows: [
            "..hcc",
            "..h.g",
            "kk..g",
            ".##..",
            ".....",
        ], doors: [
            CatJamDoor(.up, 4, width: 1, .gray),
            CatJamDoor(.up, 1, width: 2, .kuro),
            CatJamDoor(.right, 3, width: 1, .cream),
            CatJamDoor(.right, 0, width: 2, .choco),
        ], sleepers: [:], minimumMoves: 9),
        // 5
        CatJamStageSpec(rows: [
            ".#..k",
            "hc..k",
            "hcgg.",
            "gg##.",
            ".....",
        ], doors: [
            CatJamDoor(.left, 2, width: 1, .gray),
            CatJamDoor(.right, 3, width: 2, .kuro),
            CatJamDoor(.down, 1, width: 1, .cream),
            CatJamDoor(.up, 4, width: 1, .choco),
        ], sleepers: [:], minimumMoves: 13),
        // 6: 6×6 の部屋。
        CatJamStageSpec(rows: [
            "....#.",
            "......",
            "ggkk.c",
            "#...#c",
            ".kk.#.",
            "gghh..",
        ], doors: [
            CatJamDoor(.up, 1, width: 2, .gray),
            CatJamDoor(.down, 1, width: 2, .kuro),
            CatJamDoor(.right, 0, width: 2, .cream),
            CatJamDoor(.left, 0, width: 1, .choco),
        ], sleepers: [:], minimumMoves: 15),
        // 7: 5 色（首輪の目印が出る）。
        CatJamStageSpec(rows: [
            ".#....",
            "#.#hh.",
            "..tgg.",
            "ggtcck",
            ".#...k",
            "......",
        ], doors: [
            CatJamDoor(.up, 3, width: 2, .gray),
            CatJamDoor(.right, 3, width: 2, .kuro),
            CatJamDoor(.left, 2, width: 1, .cream),
            CatJamDoor(.down, 1, width: 2, .choco),
            CatJamDoor(.down, 5, width: 1, .chatora),
        ], sleepers: [:], minimumMoves: 16),
        // 8
        CatJamStageSpec(rows: [
            "..#h#.",
            ".g.hcc",
            "#g....",
            "#.#.k.",
            ".k..kg",
            ".ktt.g",
        ], doors: [
            CatJamDoor(.up, 5, width: 1, .gray),
            CatJamDoor(.right, 4, width: 2, .kuro),
            CatJamDoor(.down, 4, width: 2, .cream),
            CatJamDoor(.right, 1, width: 2, .choco),
            CatJamDoor(.down, 0, width: 2, .chatora),
        ], sleepers: [:], minimumMoves: 16),
        // 9: 6 色。
        CatJamStageSpec(rows: [
            "G..##.",
            "G..#..",
            "g..ckb",
            "gttckb",
            "...#hh",
            "..#...",
        ], doors: [
            CatJamDoor(.right, 2, width: 2, .gray),
            CatJamDoor(.down, 4, width: 1, .kuro),
            CatJamDoor(.up, 5, width: 1, .cream),
            CatJamDoor(.up, 1, width: 2, .choco),
            CatJamDoor(.left, 2, width: 1, .chatora),
            CatJamDoor(.down, 1, width: 1, .blue),
        ], sleepers: [:], minimumMoves: 19),
        // 10: 8 匹。
        CatJamStageSpec(rows: [
            "#.ggcc",
            "tt.#..",
            ".#.#gg",
            "hhkk..",
            ".#....",
            ".bb.kk",
        ], doors: [
            CatJamDoor(.right, 2, width: 1, .gray),
            CatJamDoor(.left, 5, width: 1, .kuro),
            CatJamDoor(.up, 1, width: 2, .cream),
            CatJamDoor(.right, 4, width: 1, .choco),
            CatJamDoor(.right, 0, width: 1, .chatora),
            CatJamDoor(.up, 4, width: 2, .blue),
        ], sleepers: [:], minimumMoves: 21),
        // 11: ぐっすり猫（3 手指されるまで動かない）。
        CatJamStageSpec(rows: [
            "...gg#",
            "..#cc.",
            ".k...#",
            "Kk..h.",
            "K.ggh.",
            "#.....",
        ], doors: [
            CatJamDoor(.left, 4, width: 1, .gray),
            CatJamDoor(.up, 4, width: 1, .kuro),
            CatJamDoor(.right, 4, width: 1, .cream),
            CatJamDoor(.down, 1, width: 1, .choco),
        ], sleepers: [CatJamCell(row: 3, column: 0): 3], minimumMoves: 15),
        // 12: ぐっすり猫が 2 匹。
        CatJamStageSpec(rows: [
            "..KK..",
            "..kkt.",
            "#c..t.",
            "#c....",
            ".gg#hh",
            ".GG##.",
        ], doors: [
            CatJamDoor(.left, 0, width: 1, .gray),
            CatJamDoor(.right, 2, width: 1, .kuro),
            CatJamDoor(.left, 4, width: 2, .cream),
            CatJamDoor(.right, 0, width: 1, .choco),
            CatJamDoor(.down, 2, width: 1, .chatora),
        ], sleepers: [CatJamCell(row: 4, column: 4): 3, CatJamCell(row: 1, column: 4): 4], minimumMoves: 19),
    ]

    static var count: Int { stages.count }

    static func spec(_ stage: Int) -> CatJamStageSpec { stages[index(stage)] }

    /// `stage` は 1 始まり（範囲外は端に寄せる）。表の盤は全部読める（テストで確かめる）。
    static func board(_ stage: Int) -> CatJamBoard {
        let spec = spec(stage)
        return CatJamBoard.parse(spec.rows, doors: spec.doors, sleepers: spec.sleepers)!
    }

    static func minimumMoves(_ stage: Int) -> Int { spec(stage).minimumMoves }

    private static func index(_ stage: Int) -> Int {
        max(0, min(stages.count - 1, stage - 1))
    }
}
