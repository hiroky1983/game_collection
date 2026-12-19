import Testing
import Foundation
import Core
import CoreTestSupport
@testable import GameCatJam

/// 使い捨ての記録の置き場。テストのあとに消す。
@MainActor
private final class Fixture {
    let store = MemorySnapshotStore()
    let suite = "CatJamModelTests.\(UUID().uuidString)"
    let defaults: UserDefaults
    lazy var services = GameServices(snapshots: store, ads: NoopAdService())

    init() {
        defaults = UserDefaults(suiteName: suite)!
    }

    deinit { UserDefaults().removePersistentDomain(forName: suite) }

    /// 時計は手で進める。本物の時計だと、CI が混んで待たされた間に制限時間が切れてしまう。
    let clock = ManualClock()

    func model(stage: Int? = nil) -> CatJamModel {
        let model = CatJamModel(services: services, defaults: defaults, stage: stage)
        model.clockNow = clock.now
        return model
    }
}

/// 面を最短手順で解く。
@MainActor
private func solve(_ model: CatJamModel) throws {
    let path = try #require(CatJamSolver.solve(model.board))
    for move in path { #expect(model.move(move.cat, move.direction, distance: move.distance)) }
}

/// 外へ出る最初の手（演出の確かめ用）。手順を指し進めて、初めて猫が外へ出る手の直前まで進める。
@MainActor
private func playUntilExit(_ model: CatJamModel) throws -> CatJamMove {
    let path = try #require(CatJamSolver.solve(model.board))
    for move in path {
        let reach = try #require(model.board.occupancy().map { model.board.reach(move.cat, move.direction, grid: $0) })
        if move.distance > reach { return move }
        model.move(move.cat, move.direction, distance: move.distance)
    }
    Issue.record("外へ出る手が無い")
    return path[0]
}

@Suite("ねこのおでかけの Model")
@MainActor
struct CatJamModelTests {
    @Test("初めて開くと 1 面から。手数 0・解けていない")
    func initialState() {
        let fixture = Fixture()
        let model = fixture.model()
        #expect(model.stage == 1)
        #expect(model.moves == 0)
        #expect(!model.isSolved)
        #expect(!model.hasProgressToLose)
        #expect(!model.canUndo)
        #expect(model.unlockedStage == CatJamStages.count, "5 面とも最初から遊べる")
        #expect(model.timeLimit == CatJamStages.stage(1).timeLimit)
        #expect(model.remainingSeconds == model.timeLimit)
        #expect(model.minimumMoves == CatJamStages.stage(1).minimumMoves)
        #expect(model.board == CatJamStages.stage(1).board)
    }

    @Test("1 面を解くとタイムが記録に残り、次に開くと 2 面から")
    func clearOpensNextStage() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        let manual = ManualClock()
        model.clockNow = manual.now
        model.resumeTimerIfNeeded()
        manual.advance(by: .seconds(12))
        try solve(model)
        #expect(model.isSolved)
        #expect(!model.isTimedOut)
        #expect(model.moves == model.minimumMoves)
        #expect(model.elapsedSeconds == 12, "最後の 1 手の時点までの秒を取り込む")
        #expect(model.improvedBest)
        #expect(model.bestSeconds(for: 1) == 12)
        #expect(model.clearedCount == 1)
        #expect(model.departures.count == model.board.cats.count, "出た猫は全部、出た向きを覚えている")
        #expect(fixture.store.load(CatJamSnapshot.self, for: CatJamModel.gameID) == nil, "解いたら中断データは消す")
        #expect(fixture.model().stage == 2, "次に開くと続きの面から")
    }

    @Test("滑らせると 1 手。指せない手（動かない・壁の外・知らない猫）は手数を増やさない")
    func moveCountsOnce() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        let move = try #require(model.board.legalMoves().first)
        #expect(model.move(move.cat, move.direction, distance: move.distance))
        #expect(model.moves == 1)
        #expect(!model.move(99, .up, distance: 1))
        #expect(!model.move(move.cat, move.direction, distance: 40))
        #expect(model.moves == 1)
    }

    @Test("のれんから出ると、出た向きと壁際の置き場所を覚える（歩いて去る演出用）。戻すと猫も部屋へ戻る")
    func departureIsRecordedAndUndone() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        let exit = try playUntilExit(model)
        let origin = try #require(model.board.positions[exit.cat])
        let before = model.moves
        #expect(model.move(exit.cat, exit.direction, distance: exit.distance))
        let departure = try #require(model.departures[exit.cat])
        #expect(departure.direction == exit.direction)
        #expect(departure.origin == origin.moved(exit.direction, by: exit.distance - 1), "壁際の置き場所から外へ")
        #expect(model.lastDeparture?.cat == exit.cat)
        #expect(model.board.positions[exit.cat] == nil)
        #expect(model.moves == before + 1)
        model.undo()
        #expect(model.departures[exit.cat] == nil)
        #expect(model.lastDeparture == nil)
        #expect(model.board.positions[exit.cat] == origin)
    }

    @Test("ぶつかるまで滑らせる操作（読み上げ用）は、のれんが合えば外へ出す")
    func slideAllExits() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        let exit = try playUntilExit(model)
        #expect(model.slideAll(exit.cat, exit.direction))
        #expect(model.board.positions[exit.cat] == nil)
        #expect(!model.slideAll(exit.cat, exit.direction.opposite), "出た猫は動かせない")
    }

    @Test("動けない向きに引くと、揺らす合図だけで手数は増えない")
    func bumpDoesNotCount() {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        model.bump(0)
        #expect(model.bumpCount == 1)
        #expect(model.lastBumper == 0)
        #expect(model.moves == 0)
    }

    @Test("戻すと 1 手前の置き場所へ。最初まで戻すと中断データも消える")
    func undoClearsSnapshotAtStart() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 2)
        let move = try #require(model.board.legalMoves().first)
        model.move(move.cat, move.direction, distance: move.distance)
        #expect(fixture.store.load(CatJamSnapshot.self, for: CatJamModel.gameID) != nil, "1 手で保存する")
        model.undo()
        #expect(model.moves == 0)
        #expect(model.board == CatJamStages.stage(2).board)
        #expect(!model.canUndo)
        #expect(fixture.store.load(CatJamSnapshot.self, for: CatJamModel.gameID) == nil)
    }

    @Test("途中で閉じても、同じ置き場所・手数から続き、出た猫は外のまま")
    func resumesFromSnapshot() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        let exit = try playUntilExit(model)
        model.move(exit.cat, exit.direction, distance: exit.distance)
        let board = model.board
        let moves = model.moves
        #expect(CatJamModule().hasResumableSnapshot(in: fixture.store))
        let resumed = fixture.model()
        #expect(resumed.stage == 1)
        #expect(resumed.board == board)
        #expect(resumed.moves == moves)
        #expect(resumed.board.positions[exit.cat] == nil)
        #expect(resumed.canUndo)
        resumed.undo()
        #expect(resumed.board.positions[exit.cat] != nil, "続きからでも戻せる")
    }

    @Test("はじめからで最初の置き場所に戻る")
    func restartResets() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 2)
        let move = try #require(model.board.legalMoves().first)
        model.move(move.cat, move.direction, distance: move.distance)
        #expect(model.hasProgressToLose)
        model.restart()
        #expect(model.board == CatJamStages.stage(2).board && model.moves == 0)
        #expect(model.departures.isEmpty)
        #expect(!CatJamModule().hasResumableSnapshot(in: fixture.store))
    }

    @Test("5 面とも最初から選べる。範囲の外は端の面に寄せる")
    func allStagesOpen() {
        let fixture = Fixture()
        let model = fixture.model()
        model.startStage(CatJamStages.count)
        #expect(model.stage == CatJamStages.count)
        #expect(model.board == CatJamStages.stage(CatJamStages.count).board)
        model.startStage(30)
        #expect(model.stage == CatJamStages.count)
        model.startStage(-1)
        #expect(model.stage == 1)
    }

    @Test("時計は面を開いたときから動き、制限時間を使い切ると時間切れで盤が止まる")
    func timeLimit() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        let manual = ManualClock()
        model.clockNow = manual.now
        model.resumeTimerIfNeeded()
        #expect(model.isCounting, "1 手目を待たずに数える")
        let move = try #require(model.board.legalMoves().first)
        model.move(move.cat, move.direction, distance: move.distance)
        manual.advance(by: .seconds(model.timeLimit - 5))
        model.syncElapsed()
        #expect(model.remainingSeconds == 5)
        #expect(!model.isTimedOut)
        manual.advance(by: .seconds(60))
        model.syncElapsed()
        #expect(model.isTimedOut)
        #expect(model.isFinished)
        #expect(model.remainingSeconds == 0)
        #expect(model.elapsedSeconds == model.timeLimit, "制限時間より先へは数えない")
        #expect(!model.isCounting)
        #expect(!model.canUndo && !model.hasProgressToLose)
        let next = try #require(model.board.legalMoves().first)
        #expect(!model.move(next.cat, next.direction, distance: next.distance), "時間切れのあとは動かせない")
        #expect(fixture.store.load(CatJamSnapshot.self, for: CatJamModel.gameID) == nil, "時間切れの盤は続きにしない")
        #expect(model.bestSeconds(for: 1) == nil, "時間切れは記録しない")

        model.restart()
        #expect(!model.isTimedOut)
        #expect(model.elapsedSeconds == 0 && model.moves == 0)
        #expect(model.isCounting, "もう一回で時計は 0 から動き出す")
    }

    @Test("ベストはいちばん速いタイムだけ更新する")
    func bestTimeKeepsFastest() throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        let manual = ManualClock()
        model.clockNow = manual.now
        model.resumeTimerIfNeeded()
        manual.advance(by: .seconds(20))
        try solve(model)
        #expect(model.improvedBest && model.bestSeconds(for: 1) == 20)
        model.restart()
        manual.advance(by: .seconds(30))
        try solve(model)
        #expect(!model.improvedBest, "遅いタイムでは更新しない")
        #expect(model.bestSeconds(for: 1) == 20)
        model.restart()
        manual.advance(by: .seconds(9))
        try solve(model)
        #expect(model.improvedBest && model.bestSeconds(for: 1) == 9)
    }

    @Test("ヒントは 1 面に 1 回無料。最短手順の 1 手目を光らせ、使い切ったら広告で足す")
    func hints() async throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        #expect(model.hintsRemaining == 1)
        #expect(!model.needsAdForHint)
        await model.findHint()
        let hint = try #require(model.hint)
        #expect(hint == CatJamSolver.nextMove(model.board))
        #expect(!model.hintFailed)
        #expect(model.hintsRemaining == 0)
        #expect(model.needsAdForHint)
        await model.findHint()
        #expect(model.hintsUsed == 1, "残りが無いと使えない")
        #expect(!model.grantAdHint(forGame: model.stageSerial + 1), "見ている間に面が替わったら足さない")
        #expect(model.adHints == 0)
        model.move(hint.cat, hint.direction, distance: hint.distance)
        #expect(model.hint == nil, "動かしたらヒントは消える")
    }

    @Test("ヒントを探している間に盤が動いたら、出さずに回数も減らさない")
    func staleHintIsDropped() async throws {
        let fixture = Fixture()
        let model = fixture.model(stage: 1)
        let move = try #require(model.board.legalMoves().first)
        let search = Task { await model.findHint() }
        model.move(move.cat, move.direction, distance: move.distance)
        await search.value
        // 探し始める前に動いたなら普通にヒントが出る。探している最中に動いたなら出ない。どちらでも数は合う。
        // CI が止まって実時間で制限時間（面 1 は 60 秒）を過ぎると、出したヒントが時間切れで消えるので、そのときは見ない。
        guard !model.isTimedOut else { return }
        #expect(model.hintsUsed == (model.hint == nil ? 0 : 1))
    }
}

@Suite("ねこのおでかけの記録")
struct CatJamProgressTests {
    @Test("面ごとのいちばん速い秒を残し、クリアした面の数を出す。面は全部開いている")
    func record() throws {
        let suite = "CatJamProgressTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let progress = CatJamProgress(defaults: defaults)
        #expect(progress.unlockedStage == CatJamStages.count)
        #expect(progress.clearedCount == 0)
        #expect(progress.record(stage: 1, seconds: 50))
        #expect(!progress.record(stage: 1, seconds: 51), "遅いタイムでは更新しない")
        #expect(!progress.record(stage: 1, seconds: 50), "同じタイムでは更新しない")
        #expect(progress.record(stage: 1, seconds: 31))
        #expect(progress.bestSeconds[1] == 31)
        #expect(progress.record(stage: 4, seconds: 120))
        #expect(progress.clearedCount == 2)
        #expect(progress.bestSeconds[2] == nil)
    }

    @Test("制限時間は最短手数 × 4 秒 + 20 秒を 10 秒単位に切り上げる")
    func timeLimits() {
        #expect(CatJamTimeLimit.seconds(minimumMoves: 10) == 60)
        #expect(CatJamTimeLimit.seconds(minimumMoves: 18) == 100)
        #expect(CatJamTimeLimit.seconds(minimumMoves: 43) == 200)
        #expect(CatJamStages.all.map(\.timeLimit) == CatJamStages.all.map(\.timeLimit).sorted(), "後の面ほど長い")
        #expect(CatJamClock.text(65) == "1:05")
        #expect(CatJamClock.text(0) == "0:00")
        #expect(CatJamStages.stage(1).sizeText == "4×4")
        #expect(CatJamStages.stage(5).sizeText == "8×8")
    }

    @Test("登録口の ID は catjam")
    @MainActor
    func moduleID() {
        #expect(CatJamModule().id == "catjam")
    }
}

@Suite("ねこのおでかけの中断データ")
struct CatJamSnapshotTests {
    @Test("1 手も動かしていない・面が無い・形が壊れた保存は続きにしない")
    func rejectsBrokenSnapshots() throws {
        let start = CatJamStages.stage(2).board
        let move = try #require(start.legalMoves().first)
        let next = try #require(start.applying(move))
        let ok = CatJamSnapshot(stage: 2, positions: CatJamSnapshot.encode(next), history: [CatJamSnapshot.encode(start)],
                                moves: 1, elapsedSeconds: 3, hintsUsed: 0, adHints: 0)
        #expect(CatJamSnapshot.isResumable(ok))
        var untouched = ok
        untouched.moves = 0
        #expect(!CatJamSnapshot.isResumable(untouched))
        var noStage = ok
        noStage.stage = CatJamStages.count + 1
        #expect(!CatJamSnapshot.isResumable(noStage))
        var broken = ok
        broken.positions = Array(repeating: 0, count: broken.positions.count)
        #expect(!CatJamSnapshot.isResumable(broken))
        var badHistory = ok
        badHistory.history = [[99]]
        #expect(!CatJamSnapshot.isResumable(badHistory))
        var cleared = ok
        cleared.positions = Array(repeating: -1, count: cleared.positions.count)
        #expect(!CatJamSnapshot.isResumable(cleared))        // 面の表を作り直して同じ番号の盤が替わった（目印が合わない）保存と、目印の無い古い保存は続きにしない。
        var otherBoard = ok
        otherBoard.boardID = CatJamStages.stage(3).fingerprint
        #expect(!CatJamSnapshot.isResumable(otherBoard))
        var legacy = ok
        legacy.boardID = nil
        #expect(!CatJamSnapshot.isResumable(legacy))
        var outOfTime = ok
        outOfTime.elapsedSeconds = CatJamStages.stage(2).timeLimit
        #expect(!CatJamSnapshot.isResumable(outOfTime), "制限時間を使い切った保存は続きにしない")
        #expect(CatJamStages.all.map(\.fingerprint).count == Set(CatJamStages.all.map(\.fingerprint)).count, "盤ごとに目印が違う")
    }
}
