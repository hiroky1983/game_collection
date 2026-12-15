import Testing
@testable import GameCatJam

@Suite("ねこのおでかけの進行")
@MainActor
struct CatJamModelTests {
    private func sample() -> CatJamBoard {
        CatJamBoard.parse([
            "...k",
            ".ggk",
            "#...",
            "....",
        ], doors: [
            CatJamDoor(.up, 1, width: 2, .gray),
            CatJamDoor(.right, 0, width: 2, .kuro),
        ])!
    }

    @Test("テストの盤から始めると、その場で最短手数を解く")
    func minimumForCustomBoard() {
        let model = CatJamModel(board: sample())
        #expect(model.minimumMoves == 2)
        #expect(model.moves == 0 && !model.isCleared && !model.canUndo)
    }

    @Test("滑らせると 1 手。指せない手は手数を増やさない")
    func moveCountsOnce() {
        let model = CatJamModel(board: sample())
        #expect(model.move(1, .down, distance: 2))
        #expect(model.moves == 1)
        #expect(!model.move(1, .down, distance: 1), "壁の外へは滑らない（ドアも無い）")
        #expect(!model.move(9, .up, distance: 1))
        #expect(model.moves == 1)
    }

    @Test("ドアから出ると、出た向きと壁際の置き場所を覚える（演出用）")
    func departureIsRecorded() throws {
        let model = CatJamModel(board: sample())
        #expect(model.move(1, .up, distance: 2))
        let departure = try #require(model.departures[1])
        #expect(departure.direction == .up)
        #expect(departure.origin == CatJamCell(row: 0, column: 1))
        #expect(model.lastDeparture?.cat == 1)
        #expect(model.board.remainingCats == 1)
    }

    @Test("ぶつかるまで滑らせる操作（読み上げ用）は、ドアが合えば外へ出す")
    func slideAllExits() {
        let model = CatJamModel(board: sample())
        #expect(model.slideAll(0, .right))
        #expect(model.board.positions[0] == nil)
        #expect(!model.slideAll(0, .left), "出た猫は動かせない")
        #expect(model.slideAll(1, .down))
        #expect(model.board.positions[1] == CatJamCell(row: 3, column: 1))
    }

    @Test("元に戻すと、出た猫も戻る。クリアしたら戻せない")
    func undoRestoresDeparture() {
        let model = CatJamModel(board: sample())
        model.move(1, .up, distance: 2)
        model.undo()
        #expect(model.departures.isEmpty && model.moves == 0)
        #expect(model.board.positions[1] == CatJamCell(row: 1, column: 1))
        model.move(1, .up, distance: 2)
        model.move(0, .right, distance: 1)
        #expect(model.isCleared && model.stars == 3)
        #expect(!model.canUndo)
        #expect(!model.move(0, .left, distance: 1))
    }

    @Test("やり直し・ステージの切り替えで最初の盤に戻る")
    func restartAndStages() {
        let model = CatJamModel(stage: 2)
        #expect(model.minimumMoves == CatJamStages.minimumMoves(2))
        let first = model.board.legalMoves()[0]
        model.move(first.cat, first.direction, distance: first.distance)
        #expect(model.hasProgressToLose)
        model.restart()
        #expect(model.board == CatJamStages.board(2) && model.moves == 0)
        model.startStage(CatJamStages.count + 5)
        #expect(model.stage == CatJamStages.count && !model.hasNextStage)
        model.startStage(-1)
        #expect(model.stage == 1)
    }

    @Test("★は最短手数と比べる")
    func stars() {
        #expect(CatJamRating.stars(moves: 10, minimum: 10) == 3)
        #expect(CatJamRating.stars(moves: 15, minimum: 10) == 2)
        #expect(CatJamRating.stars(moves: 16, minimum: 10) == 1)
    }

    @Test("登録口の ID は catjam")
    func moduleID() {
        #expect(CatJamModule().id == "catjam")
    }
}
