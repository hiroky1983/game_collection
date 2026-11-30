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
        let startCats = model.cats
        let step = firstStep(model)
        model.tap(step.from)
        #expect(model.selected == step.from)
        model.tap(step.to)
        #expect(model.selected == nil)
        #expect(model.moves == 1)
        #expect(model.board != start)
        #expect(model.cats.map { $0.map(\.coat) } == model.board.stacks, "猫の番号つきの並びが盤とずれている")
        #expect(model.canUndo)
        model.undo()
        #expect(model.board == start)
        #expect(model.cats == startCats)
        #expect(model.moves == 0)
        #expect(!model.canUndo)
    }

    @Test("できない手は盤を変えず、断った器と理由を出す（揺らす合図が増える）")
    func rejectsIllegalMove() {
        // こたつ 4 つ: [三毛, ハチワレ] / [黒] / 空 / 同じ柄で満杯（固定）。
        let board = CatSortBoard(stacks: [[.mike, .hachiware], [.kuro], [], [.shiro, .shiro, .shiro]], capacity: 3)
        let model = CatSortModel(rule: .dango, board: board)
        // 空のこたつを選ぶと、その場で断る。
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
        // そろって丸くなったこたつは選べない。
        model.tap(3)
        #expect(model.rejection == .locked)
        #expect(model.rejectionCount == 3)
        #expect(model.board == board)
        #expect(model.moves == 0)
        // 同じ器をもう一度タップすると選び直し（断らない）。
        model.tap(0)
        model.tap(0)
        #expect(model.selected == nil)
        #expect(model.rejectionCount == 3)
    }

    @Test("迷子の子猫: 子猫のいない寝床（母猫だけ）を選ぶと「母猫は動かない」で断る")
    func motherCannotBePicked() {
        let board = CatSortBoard(stacks: [[], [.hachiware], []], mothers: [.hachiware, .kuro, nil], capacity: 2)
        let model = CatSortModel(rule: .mother, board: board)
        model.tap(0)
        #expect(model.rejection == .motherStays)
        #expect(model.selected == nil)
        // 子猫を空き座布団へ移すと、黒の寝床も母猫だけになり、選べなくなる。
        model.tap(1)
        model.tap(2)
        #expect(model.board.stacks == [[], [], [.hachiware]])
        model.tap(1)
        #expect(model.rejection == .motherStays)
        // 座布団のハチワレの子猫は、ハチワレの母猫の寝床へ帰れる（黒の寝床へは断る）。
        model.tap(2)
        model.tap(1)
        #expect(model.rejection == .mismatch)
        model.tap(2)
        model.tap(0)
        #expect(model.board.stacks == [[.hachiware], [], []])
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

    @Test("行列: 列が消えると、消えた猫をごはんの演出に渡す")
    func queueReportsFedLane() {
        let model = CatSortModel(rule: .queue)
        var fedLanes = 0
        for step in CatSortGenerator.puzzle(rule: .queue, stage: 1).solution {
            let before = model.fedCount
            model.tap(step.from)
            model.tap(step.to)
            if model.fedCount > before {
                fedLanes += 1
                #expect(model.fed?.cats.count == model.board.capacity)
                #expect(model.board.stacks[model.fed!.lane].isEmpty)
                if fedLanes == 1 {
                    // 消した手を取り消すと猫が列に戻り、演出の猫は手放す（二重に出さない）。
                    let lane = model.fed!.lane
                    model.undo()
                    #expect(model.fed == nil)
                    #expect(model.board.stacks[lane].count == model.board.capacity - 1)
                    model.tap(step.from)
                    model.tap(step.to)
                    #expect(model.fed?.lane == lane)
                }
            }
        }
        #expect(fedLanes == CatSortGenerator.spec(rule: .queue, stage: 1).coats, "柄の数だけ列が消える")
        #expect(model.isSolved)
    }
}
