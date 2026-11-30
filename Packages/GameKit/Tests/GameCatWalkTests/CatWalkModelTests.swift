import Testing
@testable import GameCatWalk

/// 3×3 の小さな盤（右下が家具・寝床は左上）。
///
///     S . .     0 1 2
///     . . .     3 4 5
///     . . #     6 7 8
@MainActor
private func makeModel() -> CatWalkModel {
    CatWalkModel(puzzle: CatWalkPuzzle(rows: ["S..", "...", "..#"])!)
}

@Suite("ねこのお散歩の進行（なぞり・巻き戻し・元に戻す）")
@MainActor
struct CatWalkModelTests {
    @Test("寝床から始まり、猫は寝床にいる")
    func startsOnBed() {
        let model = makeModel()
        #expect(model.path == [0])
        #expect(model.head == 0)
        #expect(model.remaining == 7)
        #expect(!model.canUndo)
        #expect(!model.hasProgressToLose)
    }

    @Test("猫からなぞると 1 マスずつ歩き、指を離すと元に戻すが 1 つ積まれる")
    func dragWalks() {
        let model = makeModel()
        model.beginStroke(at: 0)
        model.extendStroke(to: 1)
        model.extendStroke(to: 2)
        model.extendStroke(to: 5)
        model.endStroke()
        #expect(model.path == [0, 1, 2, 5])
        #expect(model.canUndo)
        #expect(model.hasProgressToLose)
    }

    @Test("マスを飛ばした速いなぞりでも、縦横に揃っていれば 1 歩ずつ追いつく")
    func fastDragCatchesUp() {
        let model = makeModel()
        model.beginStroke(at: 0)
        model.extendStroke(to: 2)
        model.endStroke()
        #expect(model.path == [0, 1, 2])
    }

    @Test("家具と毛糸のマスには歩けない（なぞりはそこで止まる）")
    func blockedStopsDrag() {
        let model = makeModel()
        model.beginStroke(at: 0)
        for cell in [1, 4, 7] { model.extendStroke(to: cell) }
        model.extendStroke(to: 8)   // 家具
        #expect(model.path == [0, 1, 4, 7])
        model.endStroke()
    }

    @Test("通ってきたマスへなぞり戻すと、そこまで巻き戻す")
    func dragBackRewinds() {
        let model = makeModel()
        model.beginStroke(at: 0)
        for cell in [1, 2, 5, 4] { model.extendStroke(to: cell) }
        model.extendStroke(to: 5)
        #expect(model.path == [0, 1, 2, 5])
        model.extendStroke(to: 1)
        #expect(model.path == [0, 1])
        model.endStroke()
    }

    @Test("道の途中のマスに触れると、そこまで巻き戻してから続きをなぞれる")
    func touchMiddleRewinds() {
        let model = makeModel()
        model.beginStroke(at: 0)
        for cell in [1, 2, 5, 4] { model.extendStroke(to: cell) }
        model.endStroke()
        model.beginStroke(at: 1)
        model.extendStroke(to: 4)
        model.endStroke()
        #expect(model.path == [0, 1, 4])
    }

    @Test("歩けないマスから始めたなぞりは無視し、理由を立てる")
    func strokeFromFarCellIsIgnored() {
        let model = makeModel()
        model.beginStroke(at: 4)
        #expect(model.rejection == .notAdjacent)
        model.extendStroke(to: 1)
        model.endStroke()
        #expect(model.path == [0])
        #expect(!model.canUndo)
    }

    @Test("タップ（VoiceOver の代替操作）で 1 マスずつ進み、家具・毛糸は理由つきで断る")
    func tapSteps() {
        let model = makeModel()
        model.tap(1)
        model.tap(4)
        #expect(model.path == [0, 1, 4])
        let before = model.rejectionCount
        model.tap(8)
        #expect(model.rejection == .furniture)
        model.tap(5)
        model.tap(2)
        model.tap(1)
        #expect(model.rejection == nil)   // 道の上のマスは巻き戻し（断らない）
        #expect(model.path == [0, 1])
        model.tap(2)
        model.tap(1)
        #expect(model.path == [0, 1])
        #expect(model.rejectionCount == before + 1)
    }

    @Test("元に戻すはなぞり 1 回ぶん戻す")
    func undoStroke() {
        let model = makeModel()
        model.beginStroke(at: 0)
        model.extendStroke(to: 1)
        model.extendStroke(to: 2)
        model.endStroke()
        model.beginStroke(at: 2)
        model.extendStroke(to: 5)
        model.extendStroke(to: 4)
        model.endStroke()
        model.undo()
        #expect(model.path == [0, 1, 2])
        model.undo()
        #expect(model.path == [0])
        #expect(!model.canUndo)
    }

    @Test("巻き戻しも元に戻せる")
    func undoRewind() {
        let model = makeModel()
        model.beginStroke(at: 0)
        for cell in [1, 2, 5] { model.extendStroke(to: cell) }
        model.endStroke()
        model.tap(0)
        #expect(model.path == [0])
        model.undo()
        #expect(model.path == [0, 1, 2, 5])
    }

    @Test("全マスを通るとクリア。クリア後はなぞっても変わらず、元に戻すも効かない")
    func solveAndFreeze() {
        let model = makeModel()
        model.beginStroke(at: 0)
        for cell in [1, 2, 5, 4, 3, 6, 7] { model.extendStroke(to: cell) }
        model.endStroke()
        #expect(model.isSolved)
        #expect(model.remaining == 0)
        #expect(!model.canUndo)
        #expect(!model.hasProgressToLose)
        model.tap(6)
        #expect(model.path.count == 8)
    }

    @Test("やり直しで寝床に戻り、履歴も消える")
    func restartClears() {
        let model = makeModel()
        model.tap(1)
        model.tap(2)
        model.restart()
        #expect(model.path == [0])
        #expect(!model.canUndo)
    }

    @Test("ステージ移動は範囲に丸め、寝床から始め直す")
    func stageNavigation() {
        let model = CatWalkModel()
        #expect(model.stage == 1)
        model.tap(model.puzzle.neighbors(model.head).first { model.puzzle.isFree($0) }!)
        model.startStage(2)
        #expect(model.stage == 2)
        #expect(model.path == [model.puzzle.start])
        model.startStage(0)
        #expect(model.stage == 1)
        model.startStage(CatWalkStageBank.stageCount + 5)
        #expect(model.stage == CatWalkStageBank.stageCount)
        #expect(!model.hasNextStage)
    }

    @Test("横に歩いた向きで猫の向きが変わる")
    func facing() {
        let model = makeModel()
        model.tap(1)
        #expect(model.facesRight)
        model.tap(4)
        #expect(model.facesRight)   // 縦に歩いても向きは変えない
        model.tap(3)
        #expect(!model.facesRight)
    }
}

@Suite("ねこのお散歩の進行（なぞりの取りこぼし）")
@MainActor
struct CatWalkStrokeInterruptTests {
    @Test("指を離した知らせが来ないまま次のなぞりが始まっても、前のなぞりは元に戻すの 1 回ぶんとして残る")
    func interruptedStrokeIsCommitted() {
        let model = makeModel()
        model.beginStroke(at: 0)
        model.extendStroke(to: 1)
        // endStroke が来ないまま次のなぞり。
        model.beginStroke(at: 1)
        model.extendStroke(to: 2)
        model.endStroke()
        #expect(model.path == [0, 1, 2])
        model.undo()
        #expect(model.path == [0, 1])
        model.undo()
        #expect(model.path == [0])
    }
}
