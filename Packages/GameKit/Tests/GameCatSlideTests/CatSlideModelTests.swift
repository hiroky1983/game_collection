import Testing
import Foundation
import Core
import CoreTestSupport
@testable import GameCatSlide

/// 使い捨ての記録の置き場。テストのあとに消す。
@MainActor
private final class Fixture {
    let store = MemorySnapshotStore()
    let suite = "CatSlideModelTests.\(UUID().uuidString)"
    let defaults: UserDefaults
    lazy var services = GameServices(snapshots: store, ads: NoopAdService())

    init() {
        defaults = UserDefaults(suiteName: suite)!
    }

    deinit { UserDefaults().removePersistentDomain(forName: suite) }

    func model(stage: Int? = nil) -> CatSlideModel {
        CatSlideModel(services: services, defaults: defaults, stage: stage)
    }
}

/// 面を最短手順で解く。
@MainActor
private func solve(_ model: CatSlideModel) throws {
    let path = try #require(CatSlideSolver.solve(model.board))
    for move in path { model.slide(move.piece, by: move.delta) }
}

@Suite("ねこの通り道の Model")
@MainActor
struct CatSlideModelTests {
    @Test("初めて開くと 1 面から。手数 0・解けていない")
    func initialState() {
        let fixture = Fixture()
        let model = fixture.model()
        #expect(model.stage == 1)
        #expect(model.moves == 0)
        #expect(!model.isSolved)
        #expect(!model.hasProgressToLose)
        #expect(!model.canUndo)
        #expect(model.unlockedStage == 1)
        #expect(model.minimumMoves == CatSlideStages.stage(1).minimumMoves)
    }

    @Test("1 面を解くと★3・記録が残り、次の面が開いて、次に開くと 2 面から")
    func clearOpensNextStage() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        try solve(model)
        #expect(model.isSolved)
        #expect(model.moves == model.minimumMoves)
        #expect(model.stars == 3)
        #expect(model.improvedBest)
        #expect(model.bestMoves(for: 1) == model.minimumMoves)
        #expect(model.bestStars(for: 1) == 3)
        #expect(model.totalStars == 3)
        #expect(model.unlockedStage == 2)
        #expect(model.canOpenNextStage)
        #expect(fixture.store.load(CatSlideSnapshot.self, for: CatSlideModel.gameID) == nil, "解いたら中断データは消す")
        #expect(fixture.model().stage == 2, "次に開くと続きの面から")
    }

    @Test("押しすぎた分は当たったところで止まり、1 手と数える。動けない向きは手数を増やさない")
    func slideClampsAndBumps() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 2)
        let board = model.board
        let movable = try #require(board.pieces.indices.first { index in
            !board.pieces[index].kind.isFixed && board.slideRange(index).upperBound > 0
        })
        let range = board.slideRange(movable)
        #expect(model.slide(movable, by: range.upperBound + 3))
        #expect(model.moves == 1)
        #expect(model.bumpCount == 1, "押しすぎたので当たった")
        #expect(model.board.positions[movable] == board.positions[movable] + range.upperBound)

        let stuck = model.board.slideRange(movable)
        #expect(stuck.upperBound == 0)
        #expect(!model.slide(movable, by: 1))
        #expect(model.moves == 1)
        #expect(model.bumpCount == 2)
    }

    @Test("戻すと 1 手前の置き場所へ。最初まで戻すと中断データも消える")
    func undo() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 2)
        let start = model.board.positions
        let move = try #require(CatSlideSolver.nextMove(model.board))
        model.slide(move.piece, by: move.delta)
        #expect(model.canUndo)
        #expect(fixture.store.load(CatSlideSnapshot.self, for: CatSlideModel.gameID) != nil, "1 手で保存する")
        model.undo()
        #expect(model.board.positions == start)
        #expect(model.moves == 0)
        #expect(!model.canUndo)
        #expect(fixture.store.load(CatSlideSnapshot.self, for: CatSlideModel.gameID) == nil)
    }

    @Test("途中で閉じても、同じ置き場所・手数から続く")
    func resumesFromSnapshot() throws {
        let fixture = Fixture()
        let first = fixture.model(stage: 2)
        let move = try #require(CatSlideSolver.nextMove(first.board))
        first.slide(move.piece, by: move.delta)
        let reopened = fixture.model()
        #expect(reopened.stage == 2)
        #expect(reopened.moves == 1)
        #expect(reopened.board.positions == first.board.positions)
        #expect(reopened.canUndo)
        #expect(CatSlideModule().hasResumableSnapshot(in: fixture.store))
    }

    @Test("はじめからで最初の置き場所に戻る（解く前は同じプレイのまま）")
    func restart() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 2)
        let start = model.board.positions
        let move = try #require(CatSlideSolver.nextMove(model.board))
        model.slide(move.piece, by: move.delta)
        model.restart()
        #expect(model.board.positions == start)
        #expect(model.moves == 0)
        #expect(!CatSlideModule().hasResumableSnapshot(in: fixture.store))
    }

    @Test("開いていない面は選べない（いちばん先の開いた面になる）")
    func startStageIsClampedToUnlocked() {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        let serial = model.stageSerial
        model.startStage(30)
        #expect(model.stage == 1)
        #expect(model.stageSerial == serial + 1)
    }

    @Test("ヒントは 1 面に 1 回無料。最短手順の 1 手目を光らせ、使い切ったら広告で足す")
    func hints() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 2)
        #expect(model.hintsRemaining == 1)
        #expect(!model.needsAdForHint)
        model.useHint()
        let hint = try #require(model.hint)
        #expect(hint == CatSlideSolver.nextMove(model.board))
        #expect(model.hintsRemaining == 0)
        #expect(model.needsAdForHint)
        model.useHint()
        #expect(model.hintsUsed == 1, "残りが無いと使えない")

        #expect(!model.grantAdHint(forStage: model.stageSerial + 1), "見ている間に面が替わったら足さない")
        #expect(model.grantAdHint(forStage: model.stageSerial))
        #expect(model.hintsUsed == 2)
        #expect(model.adHints == 0, "足した 1 回はすぐ使う")
        #expect(model.hint != nil)

        model.slide(hint.piece, by: hint.delta)
        #expect(model.hint == nil, "動かしたらヒントは消える")
    }

    @Test("解けない形でないうちは行き止まりと言わない")
    func deadEndCheck() {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        #expect(!model.checkDeadEnd())
        #expect(!model.isDeadEnd)
    }
}

@Suite("ねこの通り道の記録")
struct CatSlideProgressTests {
    @Test("面ごとのいちばん少ない手数を残し、★の合計と開いた面を出す")
    func record() throws {
        let suite = "CatSlideProgressTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let progress = CatSlideProgress(defaults: defaults)
        let minimum = CatSlideStages.stage(1).minimumMoves
        #expect(progress.unlockedStage == 1)
        #expect(progress.record(stage: 1, moves: minimum + 5))
        #expect(progress.stars(for: 1) == 1)
        #expect(!progress.record(stage: 1, moves: minimum + 6), "悪い手数では更新しない")
        #expect(progress.record(stage: 1, moves: minimum))
        #expect(progress.stars(for: 1) == 3)
        #expect(progress.totalStars == 3)
        #expect(progress.unlockedStage == 2)
        #expect(progress.stars(for: 2) == 0)
    }
}

@Suite("ねこの通り道の中断データ")
struct CatSlideSnapshotTests {
    @Test("1 手も動かしていない・面が無い・形が壊れた保存は続きにしない")
    func rejectsBrokenSnapshots() {
        let start = CatSlideStages.stage(2).board.positions
        let ok = CatSlideSnapshot(stage: 2, positions: start, history: [start], moves: 1,
                                  elapsedSeconds: 3, hintsUsed: 0, adHints: 0)
        #expect(CatSlideSnapshot.isResumable(ok))
        var untouched = ok
        untouched.moves = 0
        #expect(!CatSlideSnapshot.isResumable(untouched))
        var noStage = ok
        noStage.stage = CatSlideStages.count + 1
        #expect(!CatSlideSnapshot.isResumable(noStage))
        var broken = ok
        broken.positions = Array(repeating: 0, count: start.count)
        #expect(!CatSlideSnapshot.isResumable(broken))
        var badHistory = ok
        badHistory.history = [[99]]
        #expect(!CatSlideSnapshot.isResumable(badHistory))
    }
}
