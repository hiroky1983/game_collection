import Testing
@testable import GameCatSort

@Suite("ねこの仕分けの進行（選ぶ・動かす・断る・取り消し）")
@MainActor
struct CatSortModelTests {
    /// 最初に指せる合法手（ソルバーの手順の 1 手目）。
    private func firstStep(_ model: CatSortModel) -> CatSortSolver.Step {
        CatSortGenerator.puzzle(rule: model.rule, stage: model.stage).solution[0]
    }

    @Test("選んでから移動先をタップすると動き、元に戻すで盤も猫の番号も戻る", arguments: CatSortRule.allCases)
    func moveAndUndo(rule: CatSortRule) {
        let model = CatSortModel(rule: rule)
        let start = model.board
        let startPieces = model.pieces
        let step = firstStep(model)
        model.tap(step.from)
        #expect(model.selected == step.from)
        model.tap(step.to)
        #expect(model.selected == nil)
        #expect(model.moves == 1)
        #expect(model.board != start)
        #expect(model.pieces.map { $0.map(\.item) } == model.board.stacks, "猫の番号つきの並びが盤とずれている")
        #expect(model.canUndo)
        model.undo()
        #expect(model.board == start)
        #expect(model.pieces == startPieces)
        #expect(model.moves == 0)
        #expect(!model.canUndo)
    }

    @Test("できない手は盤を変えず、断った器と理由を出す（揺らす合図が増える）")
    func rejectsIllegalMove() {
        // 器 4 つ: [三毛, ハチワレ] / [黒] / 空 / 同じ柄で満杯。
        let board = CatSortBoard(coats: [[.mike, .hachiware], [.kuro], [], [.shiro, .shiro, .shiro]], capacity: 3)
        let model = CatSortModel(rule: .liquid, board: board)
        // 空の器を選ぶと、その場で断る。
        model.tap(2)
        #expect(model.rejection == .emptySource)
        #expect(model.rejectedStack == 2)
        #expect(model.rejectionCount == 1)
        #expect(model.selected == nil)
        // 違う柄の上には置けない。
        model.tap(0)
        #expect(model.selected == 0)
        model.tap(1)
        #expect(model.rejection == .mismatch)
        #expect(model.rejectedStack == 1)
        #expect(model.rejectionCount == 2)
        #expect(model.selected == nil)
        #expect(model.board == board)
        #expect(model.moves == 0)
        // 同じ器をもう一度タップすると選び直し（断らない）。
        model.tap(0)
        model.tap(0)
        #expect(model.selected == nil)
        #expect(model.rejectionCount == 2)
    }

    @Test("手順どおりに指すとクリアになり、次のステージへ進める", arguments: CatSortRule.allCases)
    func solveAndAdvance(rule: CatSortRule) {
        let model = CatSortModel(rule: rule)
        for step in CatSortGenerator.puzzle(rule: rule, stage: 1).solution {
            model.tap(step.from)
            model.tap(step.to)
        }
        #expect(model.isSolved)
        #expect(!model.canUndo, "クリア後は取り消さない")
        #expect(!model.hasProgressToLose)
        model.tap(0)
        #expect(model.selected == nil, "クリア後は操作を受けない")
        model.startStage(model.stage + 1)
        #expect(model.stage == 2)
        #expect(model.moves == 0)
        #expect(!model.isSolved)
        #expect(model.board == CatSortGenerator.puzzle(rule: rule, stage: 2).board)
    }

    @Test("やり直しでステージの最初の盤に戻る")
    func restartReturnsToStart() {
        let model = CatSortModel(rule: .liquid, stage: 3)
        let start = model.board
        let step = firstStep(model)
        model.tap(step.from)
        model.tap(step.to)
        #expect(model.hasProgressToLose)
        model.restart()
        #expect(model.board == start)
        #expect(model.moves == 0)
        #expect(!model.canUndo)
    }
}
