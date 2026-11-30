import Foundation

/// ねこの通り道の 10 面（易 → 難）。
///
/// 盤は自前の探索（ランダムな配置から、解ける状態のうち最短手数が狙いの値のものを選ぶ）で作った。
/// `minimumMoves` は幅優先のソルバー（`CatSlideSolver`）で確かめた最短手数で、テストが全面を解き直して一致を見る。
/// 文字は `CatSlideBoard.parse` の書式（`C` が猫・英大文字が家具・`.` が空き）。
enum CatSlideStages {
    private static let stages: [(rows: [String], minimumMoves: Int)] = [
        // 1: 前の段ボールを縦にどかすだけ。
        ([
            "......",
            "BBB...",
            "..CCF.",
            "EEE.F.",
            "GDDDA.",
            "G...A.",
        ], 2),
        // 2
        ([
            "......",
            "AA.F.D",
            "CCEF.D",
            "..E...",
            "......",
            "..BB..",
        ], 4),
        // 3
        ([
            "G....E",
            "GFAADE",
            "GFCCDE",
            "......",
            ".H....",
            ".HIIBB",
        ], 6),
        // 4
        ([
            ".....E",
            "AA..DE",
            ".FCCDE",
            "GF....",
            "GH....",
            "GHIIBB",
        ], 8),
        // 5
        ([
            "K.J.GG",
            "KFJHHH",
            ".FCCAI",
            "BF..AI",
            "B..ED.",
            ".LLED.",
        ], 10),
        // 6
        ([
            "DDDJ.H",
            ".KKJLH",
            "CCF.L.",
            "AAFGG.",
            "I.B..E",
            "I.B..E",
        ], 13),
        // 7
        ([
            "FFA...",
            ".GAJJ.",
            ".GCCB.",
            "KDDEB.",
            "K.HEB.",
            "K.HII.",
        ], 16),
        // 8
        ([
            "BBJ.DI",
            "..J.DI",
            "FCC..K",
            "FE.NNK",
            ".EHALL",
            "GGHAMM",
        ], 19),
        // 9
        ([
            "BBJ.DI",
            ".EJ.DI",
            ".ECC.K",
            "FNNA.K",
            "F.HALL",
            "GGHMM.",
        ], 22),
        // 10: 窓のすぐ手前なのに、いちばん遠い。
        ([
            ".BB.DI",
            "FEJ.DI",
            "FEJCCK",
            ".NNA.K",
            "..HALL",
            "GGHMM.",
        ], 25),
    ]

    static var count: Int { stages.count }

    /// `stage` は 1 始まり（範囲外は端に寄せる）。表の盤は全部読める（テストで確かめる）。
    static func board(_ stage: Int) -> CatSlideBoard {
        CatSlideBoard.parse(stages[index(stage)].rows)!
    }

    static func minimumMoves(_ stage: Int) -> Int {
        stages[index(stage)].minimumMoves
    }

    private static func index(_ stage: Int) -> Int {
        max(0, min(stages.count - 1, stage - 1))
    }
}
