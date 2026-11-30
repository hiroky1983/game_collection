import Testing
@testable import GameCatSlide

@Suite("ねこの通り道の進行（滑らせる・取り消し・やり直し・ステージ・★）")
@MainActor
struct CatSlideModelTests {
    @Test("動ける手は 1 手と数え、元に戻すで盤と手数が戻る")
    func slideAndUndo() throws {
        let model = CatSlideModel(stage: 3)
        let start = model.board
        let move = try #require(CatSlideSolver.solve(start)?.first)
        #expect(model.slide(move.piece, by: move.delta))
        #expect(model.moves == 1)
        #expect(model.board != start)
        #expect(model.canUndo && model.hasProgressToLose)
        model.undo()
        #expect(model.board == start)
        #expect(model.moves == 0)
        #expect(!model.canUndo)
    }

    @Test("動けない手は盤も手数も変えない")
    func rejectsIllegalSlide() {
        let model = CatSlideModel(stage: 1)
        let start = model.board
        let range = start.slideRange(CatSlideBoard.catIndex)
        #expect(!model.slide(CatSlideBoard.catIndex, by: range.upperBound + 1))
        #expect(!model.slide(CatSlideBoard.catIndex, by: 0))
        #expect(model.board == start && model.moves == 0)
    }

    @Test("最短手順どおりに解くとクリアで ★3、クリア後は動かせない")
    func solveWithOptimalPathGivesThreeStars() throws {
        let model = CatSlideModel(stage: 2)
        let path = try #require(CatSlideSolver.solve(model.board))
        for move in path { #expect(model.slide(move.piece, by: move.delta)) }
        #expect(model.isSolved)
        #expect(model.moves == model.minimumMoves)
        #expect(model.stars == 3)
        #expect(!model.canUndo && !model.hasProgressToLose)
        let solvedBoard = model.board
        #expect(!model.slide(CatSlideBoard.catIndex, by: -1))
        #expect(model.board == solvedBoard)
    }

    @Test("やり直しで最初の盤へ、ステージの移動は 1〜10 に収める")
    func restartAndStageChange() throws {
        let model = CatSlideModel(stage: 1)
        let start = model.board
        let move = try #require(start.legalMoves().first)
        model.slide(move.piece, by: move.delta)
        model.restart()
        #expect(model.board == start && model.moves == 0)
        model.startStage(0)
        #expect(model.stage == 1)
        model.startStage(99)
        #expect(model.stage == CatSlideStages.count && !model.hasNextStage)
        #expect(model.board == CatSlideStages.board(CatSlideStages.count))
        #expect(model.minimumMoves == CatSlideStages.minimumMoves(CatSlideStages.count))
    }

    @Test("★は最短手数との比較で決まる")
    func rating() {
        #expect(CatSlideRating.stars(moves: 10, minimum: 10) == 3)
        #expect(CatSlideRating.stars(moves: 15, minimum: 10) == 2)
        #expect(CatSlideRating.stars(moves: 16, minimum: 10) == 1)
        #expect(CatSlideRating.stars(moves: 4, minimum: 2) == 2)
        #expect(CatSlideRating.stars(moves: 5, minimum: 2) == 1)
    }
}
