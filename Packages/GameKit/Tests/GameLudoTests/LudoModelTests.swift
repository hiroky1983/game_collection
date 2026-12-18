import Testing
import Foundation
import Core
import CoreEngine
import CoreTestSupport
@testable import GameLudo

@MainActor
private func makeServices() -> (GameServices, MemorySnapshotStore) {
    let store = MemorySnapshotStore()
    return (GameServices(snapshots: store, ads: NoopAdService()), store)
}

/// 自動で進む段（CPU の手番・パスの見せ時間）が続くあいだ進める。
@MainActor
private func runAutoSteps(_ model: LudoModel, limit: Int = 400) async {
    var count = 0
    while model.needsAutoStep, count < limit {
        count += 1
        await model.performAIMoveIfNeeded()
    }
}

@Suite("ルドーの Model")
@MainActor
struct LudoModelTests {
    @Test("開いた直後は人間（赤）の番で、まず振る")
    func initialState() {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 1)
        #expect(model.currentSeat == .red)
        #expect(model.phase == .roll)
        #expect(model.canRoll)
        #expect(model.die == nil)
        #expect(model.legalMoves.isEmpty)
        #expect(!model.needsAutoStep)
    }

    @Test("6 以外では陣地から出せずパス。見せ時間のあと緑の番になる")
    func passWithoutSix() async {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 1)
        model.rollForTesting(3)
        #expect(model.phase == .pass)
        #expect(model.lastEvent == .noMove(seat: .red, die: 3))
        #expect(model.needsAutoStep)
        await model.performAIMoveIfNeeded()
        #expect(model.currentSeat == .green)
        #expect(model.phase == .roll)
        #expect(model.die == nil)
    }

    @Test("6 で駒を出すと、もう 1 回振れる")
    func sixGivesExtraRoll() {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 1)
        model.rollForTesting(6)
        #expect(model.phase == .move)
        #expect(model.movablePieces == [0, 1, 2, 3])
        model.tap(piece: 2)
        #expect(model.board.position(.red, 2) == 0)
        #expect(model.currentSeat == .red)
        #expect(model.phase == .roll)
        #expect(model.sixesInRow == 1)
        model.rollForTesting(4)
        model.tap(piece: 2)
        #expect(model.board.position(.red, 2) == 4)
        #expect(model.currentSeat == .green, "6 以外なら交代")
    }

    @Test("6 が 3 回続くと 3 回目は使えずに交代")
    func threeSixes() async {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 1)
        model.rollForTesting(6); model.tap(piece: 0)
        model.rollForTesting(6); model.tap(piece: 0)
        let before = model.board
        model.rollForTesting(6)
        #expect(model.phase == .pass)
        #expect(model.lastEvent == .threeSixes(seat: .red))
        #expect(model.legalMoves.isEmpty)
        await model.performAIMoveIfNeeded()
        #expect(model.board == before)
        #expect(model.currentSeat == .green)
    }

    @Test("6 を出したが動かせる駒が無いときは、パスのあと同じ席がもう 1 回振る")
    func sixWithoutMoveRollsAgain() async {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 1)
        // 全駒ゴール手前でどれも 6 では動けない（陣地も空）。
        model.configureForTesting(board: ludoBoard([.red: [56, 56, 55, 54]]), die: 6)
        #expect(model.phase == .pass)
        await model.performAIMoveIfNeeded()
        #expect(model.currentSeat == .red)
        #expect(model.phase == .roll)
    }

    @Test("動かせない駒をタップしても何も起きない")
    func tapIllegalPiece() {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 1)
        model.configureForTesting(board: ludoBoard([.red: [5, 53]]), die: 4)
        #expect(model.movablePieces == [0])
        let before = model.board
        model.tap(piece: 1)
        model.tap(piece: 3)
        #expect(model.board == before)
        #expect(model.phase == .move)
    }

    @Test("盤のタップは、その位置の動かせる駒を動かす")
    func tapAtGrid() {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 1)
        model.configureForTesting(board: ludoBoard([.red: [5, 20]]), die: 2)
        let c = LudoGeometry.center(seat: .red, piece: 1, progress: 20)
        model.tap(atGrid: CGPoint(x: c.x + 0.3, y: c.y - 0.2))
        #expect(model.board.position(.red, 1) == 22)
        #expect(model.board.position(.red, 0) == 5)
    }

    @Test("相手の駒に止まると陣地へ戻す")
    func captureByTap() {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 1)
        model.configureForTesting(board: ludoBoard([.red: [3], .green: [ludoProgress(of: .green, atTrack: 46)]]), die: 4)
        model.tap(piece: 0)
        #expect(model.board.position(.green, 0) == LudoBoard.yard)
        if case let .moved(m) = model.lastEvent {
            #expect(m.captures.count == 1)
        } else {
            Issue.record("直前の出来事が移動になっていない")
        }
    }

    @Test("4 つ目をゴールに入れたら勝ち。中断データは消える")
    func humanWins() {
        let (services, store) = makeServices()
        let model = LudoModel(services: services, cpuDelay: .zero, seed: 1)
        model.applyDebugScenario("endgame")
        #expect(model.movablePieces == [3])
        model.tap(piece: 3)
        #expect(model.gameOver)
        #expect(model.winner == .red)
        #expect(model.reviewOutcome == .win)
        #expect(!model.canRoll && !model.needsAutoStep)
        #expect(!store.exists(for: LudoModel.gameID))
    }

    @Test("CPU の手番は振る → 動かすを自動で進め、人間の番に戻る")
    func cpuTurnsRunToHuman() async {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 3)
        model.rollForTesting(2)   // 赤はパス
        await runAutoSteps(model)
        #expect(model.gameOver || (model.currentSeat == .red && model.phase == .roll))
        #expect(LudoRules.isConsistent(model.board))
    }

    @Test("人間が最初の駒を選ぶだけの対局を最後まで進めても止まらず、誰かが勝つ")
    func fullGameTerminates() async {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 11)
        var steps = 0
        while !model.gameOver, steps < 20_000 {
            steps += 1
            if model.needsAutoStep {
                await model.performAIMoveIfNeeded()
            } else if model.canRoll {
                model.roll()
            } else if let piece = model.movablePieces.min() {
                model.tap(piece: piece)
            } else {
                Issue.record("人間の番で操作が無い: \(model.phase)")
                break
            }
        }
        #expect(model.gameOver, "\(steps) 段で決着しなかった")
        #expect(model.winner != nil)
    }

    @Test("投了は負け。中断データを消す")
    func resign() {
        let (services, store) = makeServices()
        let model = LudoModel(services: services, cpuDelay: .zero, seed: 1)
        model.rollForTesting(6); model.tap(piece: 0)
        #expect(store.exists(for: LudoModel.gameID))
        model.resign()
        #expect(model.gameOver)
        #expect(model.reviewOutcome == .loss)
        #expect(!store.exists(for: LudoModel.gameID))
    }

    @Test("人間が駒を動かすまでは保存しない。動かしたら保存し、開き直すと同じ局面から続く")
    func snapshotRoundTrip() {
        let (services, store) = makeServices()
        let model = LudoModel(services: services, cpuDelay: .zero, seed: 1)
        model.rollForTesting(6)
        #expect(!store.exists(for: LudoModel.gameID), "振っただけでは保存しない")
        #expect(!model.hasProgressToLose)
        model.tap(piece: 1)
        model.rollForTesting(5)
        #expect(store.exists(for: LudoModel.gameID))
        #expect(model.hasProgressToLose)

        let restored = LudoModel(services: services, cpuDelay: .zero, seed: 99)
        #expect(restored.board == model.board)
        #expect(restored.currentSeat == model.currentSeat)
        #expect(restored.phase == .move)
        #expect(restored.die == 5)
        #expect(restored.sixesInRow == 0)
        #expect(restored.movablePieces == [1])
    }

    @Test("壊れた中断データは捨てて新しい局を始める")
    func corruptSnapshotIsDiscarded() {
        let (services, store) = makeServices()
        let bad = LudoSnapshot(progress: [[99, 0, 0, 0]], currentSeat: 0, phase: 1, die: 3, sixesInRow: 0,
                               aiLevel: 1, turnID: 4, startedAt: Date())
        try? store.save(bad, for: LudoModel.gameID)
        let model = LudoModel(services: services, cpuDelay: .zero, seed: 1)
        #expect(model.board == LudoBoard())
        #expect(!store.exists(for: LudoModel.gameID))
    }

    @Test("新規対局は盤・手番・強さを入れ替え、前の中断データを消す")
    func newGame() {
        let (services, store) = makeServices()
        let model = LudoModel(services: services, cpuDelay: .zero, seed: 1)
        model.rollForTesting(6); model.tap(piece: 0)
        let serial = model.gameSerial
        model.newGame(aiLevel: CPUStrength.hard.rawValue)
        #expect(model.board == LudoBoard())
        #expect(model.currentSeat == .red && model.phase == .roll)
        #expect(model.aiLevel == CPUStrength.hard.rawValue)
        #expect(model.gameSerial == serial + 1)
        #expect(!store.exists(for: LudoModel.gameID))
    }

    @Test("CPU の読み上げは CPU が動いた・パスしたときの鍵にだけ付く")
    func cpuAnnouncementKey() async {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 5)
        model.rollForTesting(1)
        await model.performAIMoveIfNeeded()   // 人間のパス
        #expect(model.lastCPUMoveKey == nil)
        await model.performAIMoveIfNeeded()   // 緑が振る
        await model.performAIMoveIfNeeded()   // 緑が動かす or パス
        #expect(model.lastCPUMoveKey == model.aiTurnKey)
        #expect(LudoAccessibility.cpuAnnouncement(event: model.lastEvent) != nil)
    }
}

/// 最後に選んだ強さ（#3224）。
@MainActor
@Suite("最後に選んだ開始条件（#3224）・GameLudo")
struct LudoLastStartTests {
    @Test("強さを変えて始めると、次のモデルの初期値がその強さになる。記録が無ければ標準")
    func remembersLevel() {
        let name = "asobiba.laststart.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let store = MemorySnapshotStore()
        let services = GameServices(snapshots: store, ads: NoopAdService(), playLog: PlayLog(defaults: defaults))
        let first = LudoModel(services: services, cpuDelay: .zero, seed: 1)
        #expect(first.aiLevel == CPUStrength.standard.rawValue)
        first.newGame(aiLevel: CPUStrength.novice.rawValue)
        let next = LudoModel(services: services, cpuDelay: .zero, seed: 1)
        #expect(next.aiLevel == CPUStrength.novice.rawValue)
    }
}
