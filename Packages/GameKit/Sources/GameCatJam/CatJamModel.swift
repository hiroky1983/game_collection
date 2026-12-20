import Foundation
import Core
import Observation

/// 外へ出た猫の、出る直前の置き場所と出た向き（出ていく演出に使う）。`serial` は出た順番、`date` は出た時刻
/// （お庭を歩いて去る演出の始まり）。
struct CatJamDeparture: Hashable, Sendable {
    let origin: CatJamCell
    let direction: CatJamDirection
    let serial: Int
    let date: Date
}

/// ねこのおでかけのゲーム状態。面・盤・手数・経過秒を持ち、中断データと面ごとの記録を書く。
///
/// 猫を上下左右に滑らせ（何マス動かしても 1 手）、同じ毛色ののれんへ、体がのれんの幅に収まるように押し込むと外へ出る。
/// 全員出たらクリア。「戻す」は何度でも無料。ヒントは無い（会長 2026-12-20: ヒントは要らない）。
@MainActor
@Observable
public final class CatJamModel {
    nonisolated public static let gameID = "catjam"
    /// 計時中に保存し直す間隔（秒）。他の計時のあるゲームと同じ幅。
    static let persistInterval = 10

    public private(set) var stage: Int
    private(set) var board: CatJamBoard
    public private(set) var moves = 0
    /// 面を開いてからの経過秒（制限時間と比べる）。
    public private(set) var elapsedSeconds = 0
    public private(set) var isSolved = false
    /// 制限時間を使い切った（盤は動かせない。「もう一回」でやり直す）。
    public private(set) var isTimedOut = false
    /// 外へ出た猫（猫の番号 → 出たときの様子）。
    private(set) var departures: [Int: CatJamDeparture] = [:]
    /// いちばん最近外へ出た猫（のれんの前のお祝いの演出用）。
    private(set) var lastDeparture: (cat: Int, departure: CatJamDeparture)?
    /// 動かそうとして壁・家具・猫に当たった・寝ていて動かなかった回数（View が揺らし・音に使う）。
    public private(set) var bumpCount = 0
    /// 最後に当たった猫。
    private(set) var lastBumper: Int?
    /// 直近のクリアで確定した自己ベスト（クリアした面の数）。
    public private(set) var recordResult: RecordResult?
    /// 直近のクリアで面のいちばん速い秒を更新したか（初クリアも含む）。
    public private(set) var improvedBest = false
    /// 面が替わるたびに増える（View が演出の待ちを捨てる・広告の照合に使う）。
    public private(set) var stageSerial = 0

    /// 1 手ごとの、指す前の盤（「戻す」用）。
    private var history: [CatJamBoard] = []
    private var departureSerial = 0
    private let services: GameServices?
    private let progress: CatJamProgress
    private let stopwatch = GameStopwatch(persistInterval: CatJamModel.persistInterval)
    /// 現在時刻の取り出し口（テストが時間を進めるために差し替える）。
    var clockNow: ElapsedClock.Now {
        get { stopwatch.now }
        set { stopwatch.now = newValue }
    }

    /// services を渡すと、中断データがあれば復元、無ければ最後に遊んでいた面から始める。
    public convenience init(services: GameServices? = nil) {
        self.init(services: services, defaults: .standard)
    }

    /// `defaults` は面ごとの記録の置き場（テストは使い捨ての領域を渡す）。`stage` を渡すとその面から始める。
    public init(services: GameServices?, defaults: UserDefaults, stage requested: Int? = nil) {
        self.services = services
        progress = CatJamProgress(defaults: defaults)
        if requested == nil,
           let snap = services?.snapshots.load(CatJamSnapshot.self, for: Self.gameID),
           let restored = snap.restoredBoard {
            let start = CatJamStages.stage(snap.stage).board
            stage = snap.stage
            board = restored
            history = snap.history.enumerated().compactMap { turn, entry in
                CatJamSnapshot.board(start, positions: entry, turn: turn)
            }
            moves = snap.moves
            elapsedSeconds = max(0, snap.elapsedSeconds)
        } else {
            let number = min(max(requested ?? progress.currentStage, 1), CatJamStages.count)
            stage = number
            board = CatJamStages.stage(number).board
            services?.snapshots.clear(for: Self.gameID)
            // 中断からの復元は「新しいプレイ」ではないので開始は数えない。
            services?.gameDidStart(gameID: Self.gameID, level: .stage(number))
        }
        progress.currentStage = stage
    }

    // MARK: - 表に出す値

    var currentStage: CatJamStage { CatJamStages.stage(stage) }
    public var minimumMoves: Int { currentStage.minimumMoves }
    var room: CatJamRoom { currentStage.room }

    /// この面の制限時間（秒）。
    public var timeLimit: Int { currentStage.timeLimit }
    /// 残りの秒。
    public var remainingSeconds: Int { max(0, timeLimit - elapsedSeconds) }

    /// 遊べるいちばん先の面（いまは全部）。
    var unlockedStage: Int { progress.unlockedStage }
    /// クリアした面の数。
    var clearedCount: Int { progress.clearedCount }
    /// 面のいちばん速いクリアの秒（まだクリアしていなければ nil）。
    func bestSeconds(for number: Int) -> Int? { progress.bestSeconds[number] }

    public var hasNextStage: Bool { stage < CatJamStages.count }

    /// 「＋」・面の切り替えで失われる進行があるか。
    public var hasProgressToLose: Bool { moves > 0 && !isSolved && !isTimedOut }
    public var canUndo: Bool { !history.isEmpty && !isSolved && !isTimedOut }
    /// 決着した（クリアか時間切れ）。
    public var isFinished: Bool { isSolved || isTimedOut }

    /// 盤に 2 色以上いる（首輪の目印を出す）。
    var showsCharms: Bool { board.coatCount >= CatJamArt.charmCoatThreshold }

    // MARK: - 操作

    /// `cat` を `direction` へ `distance` マス滑らせる（ぶつかるまでの距離 + 1 なら外へ出る）。指せない手なら何もしないで false。
    @discardableResult
    func move(_ cat: Int, _ direction: CatJamDirection, distance: Int) -> Bool {
        guard !isSolved, !isTimedOut, board.positions.indices.contains(cat), let origin = board.positions[cat],
              let next = board.applying(CatJamMove(cat: cat, direction: direction, distance: distance)) else { return false }
        history.append(board)
        let exits = next.positions[cat] == nil
        if exits {
            // 壁際まで滑ってから出ていく。演出はその壁際の置き場所から外へ動かす。
            departureSerial += 1
            let departure = CatJamDeparture(origin: origin.moved(direction, by: distance - 1), direction: direction,
                                            serial: departureSerial, date: Date())
            departures[cat] = departure
            lastDeparture = (cat, departure)
        }
        board = next
        moves += 1
        if !stopwatch.isRunning { startTimer() }
        services?.gameDidProgress(gameID: Self.gameID)
        if board.isCleared {
            finish()
        } else {
            // 外へ出たら鳴く。ふつうに滑らせたら軽い手ごたえだけ。
            services?.feedback.impact(exits ? .cat(.meow(at: departureSerial - 1)) : .light)
            persist()
        }
        return true
    }

    /// `cat` を `direction` へぶつかるまで滑らせる。そこに合うのれんがあれば外へ出る（読み上げの操作用）。
    @discardableResult
    func slideAll(_ cat: Int, _ direction: CatJamDirection) -> Bool {
        guard let grid = board.occupancy(), board.positions.indices.contains(cat), board.positions[cat] != nil else { return false }
        let reach = board.reach(cat, direction, grid: grid)
        if board.exitDoor(cat, direction, grid: grid) != nil {
            return move(cat, direction, distance: reach + 1)
        }
        return reach > 0 && move(cat, direction, distance: reach)
    }

    /// 動かせない向きへ引いた・寝ていて動かなかった。View が揺らして知らせる。
    func bump(_ cat: Int) {
        guard !isSolved, !isTimedOut, board.positions.indices.contains(cat) else { return }
        lastBumper = cat
        bumpCount += 1
        services?.feedback.impact(.rigid)
    }

    /// 1 手戻す（外へ出た猫も部屋へ戻る）。
    public func undo() {
        guard canUndo, let previous = history.popLast() else { return }
        for (cat, departure) in departures where previous.positions[cat] != nil {
            departures[cat] = nil
            if lastDeparture?.departure == departure { lastDeparture = nil }
        }
        board = previous
        moves = max(0, moves - 1)
        if history.isEmpty {
            // 手つかずに戻った。捨てても途中離脱に数えない盤。
            services?.gameDidUndoToStart(gameID: Self.gameID)
            services?.snapshots.clear(for: Self.gameID)
        } else {
            persist()
        }
    }

    /// 同じ面を最初から。時計も 0 からやり直す。
    public func restart() {
        guard moves > 0 || isSolved || isTimedOut else { return }
        let wasFinished = isFinished
        stopwatch.stop()
        resetBoard()
        elapsedSeconds = 0
        if wasFinished {
            // 解いた面・時間切れの面のやり直しは新しいプレイ。
            isSolved = false
            isTimedOut = false
            recordResult = nil
            improvedBest = false
            stageSerial += 1
            services?.gameDidRestart(gameID: Self.gameID, level: .stage(stage))
        } else {
            services?.gameDidUndoToStart(gameID: Self.gameID)
        }
        services?.snapshots.clear(for: Self.gameID)
        startTimer()
    }

    /// `number` の面を始める。時計は開いたときから動く。
    public func startStage(_ number: Int) {
        let target = min(max(number, 1), unlockedStage)
        stopwatch.stop()
        stage = target
        resetBoard()
        elapsedSeconds = 0
        isSolved = false
        isTimedOut = false
        recordResult = nil
        improvedBest = false
        stageSerial += 1
        progress.currentStage = target
        services?.snapshots.clear(for: Self.gameID)
        services?.gameDidRestart(gameID: Self.gameID, level: .stage(target))
        startTimer()
    }

    private func resetBoard() {
        board = currentStage.board
        history = []
        moves = 0
        departures = [:]
        lastDeparture = nil
    }

    // MARK: - 計時

    /// 画面が見えている間は時計を動かす（面を開いた時点から数える）。
    public func resumeTimerIfNeeded() {
        guard !isFinished, !stopwatch.isRunning else { return }
        startTimer()
    }

    public func pauseTimer() {
        syncElapsed()
        persist()
        stopwatch.stop()
    }

    public var isCounting: Bool { stopwatch.isRunning }

    func syncElapsed() {
        guard !isFinished, let advanced = stopwatch.advance(from: elapsedSeconds) else { return }
        elapsedSeconds = min(advanced.seconds, timeLimit)
        if elapsedSeconds >= timeLimit {
            timeOut()
        } else if advanced.crossedPersistBoundary {
            persist()
        }
    }

    private func startTimer() {
        stopwatch.start(base: elapsedSeconds) { [weak self] in self?.syncElapsed() }
    }

    // MARK: - 決着・保存

    private func finish() {
        // 最後の 1 手と同じ瞬間に時間が尽きていても、解けたほうを採る（時計を読んでから止める）。
        if let advanced = stopwatch.advance(from: elapsedSeconds) {
            elapsedSeconds = min(advanced.seconds, timeLimit)
        }
        stopwatch.stop()
        isSolved = true
        services?.feedback.impact(.cat(.clear))
        improvedBest = progress.record(stage: stage, seconds: elapsedSeconds)
        if hasNextStage { progress.currentStage = stage + 1 }
        // 記録はクリアした面の数（区分は持たない）。
        recordResult = services?.gameDidFinish(
            gameID: Self.gameID,
            outcome: .win,
            score: GameScore(metric: .points, points: progress.clearedCount, seconds: elapsedSeconds, moves: moves)
        )
        services?.snapshots.clear(for: Self.gameID)
    }

    /// 制限時間を使い切った。盤を止め、「もう一回」を待つ。
    private func timeOut() {
        stopwatch.stop()
        isTimedOut = true
        services?.feedback.impact(.rigid)
        _ = services?.gameDidFinish(
            gameID: Self.gameID,
            outcome: .loss,
            score: GameScore(metric: .points, points: progress.clearedCount, seconds: elapsedSeconds, moves: moves,
                             isLeaderboardEligible: false)
        )
        services?.snapshots.clear(for: Self.gameID)
    }

    private func persist() {
        guard moves > 0, !isFinished else { return }
        let snapshot = CatJamSnapshot(stage: stage, positions: CatJamSnapshot.encode(board),
                                      history: history.map(CatJamSnapshot.encode), moves: moves,
                                      elapsedSeconds: elapsedSeconds)
        services?.snapshots.saveReportingFailure(snapshot, for: Self.gameID)
    }
}
