import Testing
@testable import GameCatSnake

@Suite("のびーるねこの進行")
@MainActor
struct CatSnakeModelTests {
    private let room = CatSnakeStage(rows: [
        "#o##",
        "CBA.",
        "...o",
    ])!

    @Test("進むと手数が増え、進めない向きは盤を変えずに理由を立てる")
    func moveAndBump() {
        let model = CatSnakeModel(room: room)
        model.move(.left)   // 胴
        #expect(model.bump == .body)
        #expect(model.bumpCount == 1)
        #expect(model.moves == 0)
        #expect(model.state == room.initialState)
        model.move(.up)     // 家具
        #expect(model.bump == .furniture)
        #expect(model.bumpCount == 2)
        model.move(.right)
        #expect(model.moves == 1)
        #expect(model.stepCount == 1)
        #expect(model.bump == nil)
        #expect(model.previousBody == room.body)
        model.move(.right)  // 壁
        #expect(model.bump == .wall)
    }

    @Test("食べたおやつを覚え、全部食べるとクリアで、クリア後は動かず戻せない")
    func eatAndClear() {
        let model = CatSnakeModel(room: room)
        for direction in catSnakeMoves("RD") { model.move(direction) }
        #expect(model.lastAte == .niboshi || model.lastAte == .pouch)
        #expect(model.treatsLeft == 1)
        #expect(model.state.body.count == 4)
        for direction in catSnakeMoves("LLUU") { model.move(direction) }
        #expect(model.isSolved)
        #expect(!model.canUndo)
        #expect(!model.hasProgressToLose)
        let solved = model.state
        model.move(.right)
        #expect(model.state == solved)
    }

    @Test("詰んだら知らせ、元に戻すと詰みが解ける")
    func stuckAndUndo() {
        let model = CatSnakeModel(room: room)
        for direction in catSnakeMoves("DLUU") { model.move(direction) }
        #expect(model.isStuck)
        #expect(model.legalMoves.isEmpty)
        #expect(model.canUndo)
        model.undo()
        #expect(!model.isStuck)
        #expect(model.moves == 3)
        #expect(model.treatsLeft == 2)
        #expect(model.previousBody == model.state.body, "元に戻すときは動きを付けない")
    }

    @Test("やり直しで最初の盤に戻り、ステージの切り替えは端で止まる")
    func restartAndStages() {
        let model = CatSnakeModel()
        #expect(model.stage == 1)
        model.move(catSnakeMoves(CatSnakeStageBank.entry(1).solution)[0])
        #expect(model.hasProgressToLose)
        model.restart()
        #expect(model.moves == 0)
        #expect(!model.canUndo)
        #expect(model.state == CatSnakeStageBank.stage(1).initialState)
        model.startStage(0)
        #expect(model.stage == 1)
        model.startStage(99)
        #expect(model.stage == CatSnakeStageBank.stageCount)
        #expect(!model.hasNextStage)
        #expect(model.room == CatSnakeStageBank.stage(CatSnakeStageBank.stageCount))
    }

    @Test("ステージ 1 を書いてある手順で遊ぶとクリアになる")
    func playStageOne() {
        let model = CatSnakeModel(stage: 1)
        for direction in catSnakeMoves(CatSnakeStageBank.entry(1).solution) { model.move(direction) }
        #expect(model.isSolved)
        #expect(model.moves == CatSnakeStageBank.entry(1).solution.count)
    }
}
