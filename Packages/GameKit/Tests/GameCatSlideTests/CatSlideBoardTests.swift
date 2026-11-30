import Testing
@testable import GameCatSlide

@Suite("ねこの通り道の盤（読み込み・移動の規則）")
struct CatSlideBoardTests {
    /// 猫の前に縦のこたつ（B）、上に横のソファ（A）。
    private let sample = CatSlideBoard.parse([
        "AAA...",
        "......",
        "CC.B..",
        "...B..",
        "......",
        "......",
    ])!

    @Test("文字の盤から猫と家具を読み、形で種類と向きを決める")
    func parsesPieces() {
        #expect(sample.pieces.count == 3)
        let cat = sample.pieces[CatSlideBoard.catIndex]
        #expect(cat.kind == .cat && cat.axis == .horizontal && cat.length == 2 && cat.lane == CatSlideBoard.exitRow)
        #expect(sample.pieces[1].kind == .sofa && sample.pieces[1].axis == .horizontal && sample.pieces[1].length == 3)
        #expect(sample.pieces[2].axis == .vertical && sample.pieces[2].length == 2 && sample.pieces[2].lane == 3)
        #expect(sample.positions == [0, 0, 2])
    }

    @Test("不正な盤は読まない（猫がいない・猫が別の行・曲がった家具・長すぎる家具・行の長さ違い）")
    func rejectsInvalidBoards() {
        let empty = Array(repeating: "......", count: 6)
        #expect(CatSlideBoard.parse(empty) == nil)
        var catElsewhere = empty
        catElsewhere[0] = "CC...."
        #expect(CatSlideBoard.parse(catElsewhere) == nil)
        var bent = empty
        bent[2] = "CC.A.."
        bent[3] = "....A."
        #expect(CatSlideBoard.parse(bent) == nil)
        var long = empty
        long[2] = "CC...."
        long[4] = "AAAA.."
        #expect(CatSlideBoard.parse(long) == nil)
        var verticalCat = empty
        verticalCat[2] = "C....."
        verticalCat[3] = "C....."
        #expect(CatSlideBoard.parse(verticalCat) == nil)
        #expect(CatSlideBoard.parse(["CC"]) == nil)
    }

    @Test("自分の向きにだけ、ぶつかるまで滑れる")
    func slideRangeStopsAtWallsAndPieces() {
        // 猫: 左は壁、右はこたつ（3 列目）の手前まで。
        #expect(sample.slideRange(0) == 0...1)
        // ソファ: 右へ 3 マスまで。
        #expect(sample.slideRange(1) == 0...3)
        // こたつ（縦）: 上へ 2 マス（ソファは 0〜2 列目なので 3 列目は空いている）、下へ 2 マス。
        #expect(sample.slideRange(2) == -2...2)
    }

    @Test("動けない幅・0 マスの手は盤を変えない")
    func illegalMovesAreRejected() {
        #expect(sample.applying(CatSlideMove(piece: 0, delta: 2)) == nil, "こたつを飛び越えられない")
        #expect(sample.applying(CatSlideMove(piece: 0, delta: -1)) == nil, "壁の外へは出ない")
        #expect(sample.applying(CatSlideMove(piece: 1, delta: 0)) == nil)
        #expect(sample.applying(CatSlideMove(piece: 9, delta: 1)) == nil)
        let moved = sample.applying(CatSlideMove(piece: 2, delta: 2))
        #expect(moved?.positions == [0, 0, 4])
    }

    @Test("猫の右端が窓辺（6 列目）に着いたらクリア")
    func solvedWhenCatReachesWindow() throws {
        var board = try #require(sample.applying(CatSlideMove(piece: 2, delta: 2)))
        #expect(!board.isSolved)
        board = try #require(board.applying(CatSlideMove(piece: 0, delta: 4)))
        #expect(board.isSolved)
    }

    @Test("指せる手は全部、盤を壊さない（重ならない・はみ出さない）")
    func legalMovesKeepBoardValid() {
        for stage in 1...CatSlideStages.count {
            let board = CatSlideStages.board(stage)
            for move in board.legalMoves() {
                let next = board.applying(move)
                #expect(next?.occupancy() != nil, "ステージ \(stage) の手 \(move) で盤が壊れた")
            }
        }
    }
}

@Suite("ねこの通り道のソルバーとステージ")
struct CatSlideSolverTests {
    @Test("最短手順を返す（何マス滑らせても 1 手）")
    func solvesSmallBoard() throws {
        let board = try #require(CatSlideBoard.parse([
            "......",
            "......",
            "CC.B..",
            "...B..",
            "......",
            "......",
        ]))
        let moves = try #require(CatSlideSolver.solve(board))
        #expect(moves.count == 2, "こたつを下へ 2 マス、猫を右へ 4 マス")
        var state = board
        for move in moves { state = try #require(state.applying(move)) }
        #expect(state.isSolved)
    }

    @Test("出口がふさがったままの盤は解けない")
    func unsolvableBoard() throws {
        // 縦 3 の本棚が 3 列目を上から下まで 2 本でふさぐ（上下に逃げ場が無い）。
        let board = try #require(CatSlideBoard.parse([
            "...A..",
            "...A..",
            "CC.A..",
            "...B..",
            "...B..",
            "...B..",
        ]))
        #expect(CatSlideSolver.solve(board) == nil)
    }

    @Test("クリア済みの盤は 0 手")
    func alreadySolved() throws {
        let board = try #require(CatSlideBoard.parse(["......", "......", "....CC", "......", "......", "......"]))
        #expect(CatSlideSolver.minimumMoves(board) == 0)
    }

    @Test("ステージは 10 面、全部読めて、表の最短手数がソルバーの答えと一致する", arguments: 1...10)
    func stageIsSolvableWithDeclaredMinimum(stage: Int) throws {
        #expect(CatSlideStages.count == 10)
        let board = CatSlideStages.board(stage)
        #expect(!board.isSolved)
        let moves = try #require(CatSlideSolver.solve(board), "ステージ \(stage) が解けない")
        #expect(moves.count == CatSlideStages.minimumMoves(stage), "ステージ \(stage) の最短手数が表と違う")
        var state = board
        for move in moves { state = try #require(state.applying(move)) }
        #expect(state.isSolved)
    }

    @Test("ステージは易しい順（最短手数が単調に増える）")
    func stagesGetHarder() {
        let minimums = (1...CatSlideStages.count).map(CatSlideStages.minimumMoves)
        #expect(minimums == minimums.sorted() && Set(minimums).count == minimums.count, "\(minimums)")
        #expect(minimums.first! <= 3 && minimums.last! >= 20)
    }
}
