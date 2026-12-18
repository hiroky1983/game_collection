import Foundation
import Core
import Observation

/// ねこの通り道のゲーム状態。面・盤・手数・経過秒・ヒントを持ち、中断データと面ごとの記録を書く。
///
/// 1 手 = 1 つを自分の向きに何マスか滑らせること。猫が右端（窓辺）に着いたらクリア。
/// 「戻す」は何度でも無料（おそうじロボは逆に進めないので、戻すのは置き場所ごと）。
/// ヒントは 1 面につき 1 回無料、使い切ったら広告を見て 1 回ずつ足せる。
@MainActor
@Observable
public final class CatSlideModel {
    nonisolated public static let gameID = "catslide"
    /// 計時中に保存し直す間隔（秒）。他の計時のあるゲームと同じ幅。
    static let persistInterval = 10
    /// 1 面ごとの無料のヒント。
    static let freeHintsPerStage = 1

    public private(set) var stage: Int
    public private(set) var board: CatSlideBoard
    public private(set) var moves = 0
    /// 1 手目を動かしてからの経過秒。
    public private(set) var elapsedSeconds = 0
    public private(set) var isSolved = false
    /// この面で使ったヒント（無料・広告の合計）。
    public private(set) var hintsUsed = 0
    /// 広告で足した、まだ使っていないヒント。
    public private(set) var adHints = 0
    /// いま出しているヒント（次に動かすものと向き）。盤が動いたら消える。
    public private(set) var hint: CatSlideMove?
    /// ヒントを押したが、おそうじロボが戻れない形で解けなくなっていた（戻すかやり直しを案内する）。
    public private(set) var isDeadEnd = false
    /// 動かそうとして壁や家具に当たった回数（View が揺らし・音・猫ののぞき見に使う）。
    public private(set) var bumpCount = 0
    /// 最後に当たったもの（当たられた側の家具。壁なら nil）。
    public private(set) var lastBumped: Int?
    /// 最後に当てたもの。
    public private(set) var lastBumper: Int?
    /// 直近のクリアで確定した自己ベスト（★の合計）。
    public private(set) var recordResult: RecordResult?
    /// 直近のクリアで面の手数を更新したか（初クリアも含む）。
    public private(set) var improvedBest = false
    /// 面が替わるたびに増える（View が演出の待ちを捨てる・広告の照合に使う）。
    public private(set) var stageSerial = 0

    private var history: [[Int]] = []
    private let services: GameServices?
    private let progress: CatSlideProgress
    private let stopwatch = GameStopwatch(persistInterval: CatSlideModel.persistInterval)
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
        progress = CatSlideProgress(defaults: defaults)
        if requested == nil,
           let snap = services?.snapshots.load(CatSlideSnapshot.self, for: Self.gameID),
           let restored = snap.restoredBoard {
            stage = snap.stage
            board = restored
            history = snap.history
            moves = snap.moves
            elapsedSeconds = max(0, snap.elapsedSeconds)
            hintsUsed = max(0, snap.hintsUsed)
            adHints = max(0, snap.adHints)
        } else {
            let number = min(max(requested ?? progress.currentStage, 1), CatSlideStages.count)
            stage = number
            board = CatSlideStages.stage(number).board
            services?.snapshots.clear(for: Self.gameID)
            // 中断からの復元は「新しいプレイ」ではないので開始は数えない。
            services?.gameDidStart(gameID: Self.gameID, level: .stage(number))
        }
        progress.currentStage = stage
    }

    // MARK: - 表に出す値

    var currentStage: CatSlideStage { CatSlideStages.stage(stage) }
    public var minimumMoves: Int { currentStage.minimumMoves }
    var room: CatSlideRoom { currentStage.room }

    /// いまの手数で解けたときの★（遊んでいる間は「このまま行けば」の目安）。
    var stars: Int { CatSlideRating.stars(moves: moves, minimum: minimumMoves) }

    /// 遊べるいちばん先の面。
    var unlockedStage: Int { progress.unlockedStage }
    var totalStars: Int { progress.totalStars }
    func bestStars(for number: Int) -> Int { progress.stars(for: number) }
    func bestMoves(for number: Int) -> Int? { progress.bestMoves[number] }

    public var hasNextStage: Bool { stage < CatSlideStages.count }
    var canOpenNextStage: Bool { hasNextStage && stage + 1 <= unlockedStage }

    /// 「＋」・面の切り替えで失われる進行があるか。
    public var hasProgressToLose: Bool { moves > 0 && !isSolved }
    public var canUndo: Bool { !history.isEmpty && !isSolved }

    /// 無料・広告のぶんを合わせて、いま使えるヒント。
    var hintsRemaining: Int { max(0, Self.freeHintsPerStage - hintsUsed) + adHints }
    var needsAdForHint: Bool { hintsRemaining == 0 }

    // MARK: - 操作

    /// `index` を `delta` マス滑らせる。動けた幅だけ動かし（足りなければ当たったところで止める）、動いたら true。
    @discardableResult
    public func slide(_ index: Int, by delta: Int) -> Bool {
        guard !isSolved, board.pieces.indices.contains(index), delta != 0 else { return false }
        let range = board.slideRange(index)
        let clamped = min(max(delta, range.lowerBound), range.upperBound)
        if clamped != delta { bump(index, towardPositive: delta > 0) }
        guard clamped != 0, let next = board.applying(CatSlideMove(piece: index, delta: clamped)) else { return false }
        history.append(board.positions)
        board = next
        moves += 1
        hint = nil
        isDeadEnd = false
        if moves == 1 { startTimer() }
        services?.gameDidProgress(gameID: Self.gameID)
        if board.isSolved {
            finish()
        } else {
            // 家具は木の駒の音、猫が動いたら小さく鳴く。
            services?.feedback.impact(index == CatSlideBoard.catIndex ? .cat(.meow(at: moves)) : .board(.chessPiece))
            persist()
        }
        return true
    }

    /// 動かせない向きへ引いた（指は動いたが 1 マスも進めない）。当たった相手を覚えて View に知らせる。
    func bump(_ index: Int, towardPositive: Bool) {
        guard !isSolved, board.pieces.indices.contains(index) else { return }
        lastBumper = index
        lastBumped = board.blocker(of: index, towardPositive: towardPositive)
        bumpCount += 1
        services?.feedback.impact(.rigid)
    }

    /// 1 手戻す。
    public func undo() {
        guard canUndo, let previous = history.popLast(), let restored = board.with(positions: previous) else { return }
        board = restored
        moves = max(0, moves - 1)
        hint = nil
        isDeadEnd = false
        if history.isEmpty {
            // 手つかずに戻った。捨てても途中離脱に数えない盤。
            services?.gameDidUndoToStart(gameID: Self.gameID)
            services?.snapshots.clear(for: Self.gameID)
        } else {
            persist()
        }
    }

    /// 同じ面を最初から（経過秒とヒントの残りはそのまま）。
    public func restart() {
        guard moves > 0 || isSolved else { return }
        let wasSolved = isSolved
        stopwatch.stop()
        board = currentStage.board
        history = []
        moves = 0
        hint = nil
        isDeadEnd = false
        if wasSolved {
            // 解いた面のやり直しは新しいプレイ。
            elapsedSeconds = 0
            hintsUsed = 0
            adHints = 0
            isSolved = false
            recordResult = nil
            stageSerial += 1
            services?.gameDidRestart(gameID: Self.gameID, level: .stage(stage))
        } else {
            services?.gameDidUndoToStart(gameID: Self.gameID)
        }
        services?.snapshots.clear(for: Self.gameID)
    }

    /// `number` の面を始める（開いていない面は開かない）。
    public func startStage(_ number: Int) {
        let target = min(max(number, 1), unlockedStage)
        stopwatch.stop()
        stage = target
        board = CatSlideStages.stage(target).board
        history = []
        moves = 0
        elapsedSeconds = 0
        isSolved = false
        hintsUsed = 0
        adHints = 0
        hint = nil
        isDeadEnd = false
        recordResult = nil
        improvedBest = false
        stageSerial += 1
        progress.currentStage = target
        services?.snapshots.clear(for: Self.gameID)
        services?.gameDidRestart(gameID: Self.gameID, level: .stage(target))
    }

    // MARK: - ヒント

    /// ヒントを 1 回使う（残りがあるときだけ）。次の一手を `hint` に出す。解けない形なら残りは減らさず `isDeadEnd`。
    func useHint() {
        guard !isSolved, hintsRemaining > 0 else { return }
        guard let move = CatSlideSolver.nextMove(board) else {
            isDeadEnd = true
            hint = nil
            return
        }
        if hintsUsed >= Self.freeHintsPerStage { adHints = max(0, adHints - 1) }
        hintsUsed += 1
        hint = move
        isDeadEnd = false
        services?.gameDidUseHint(gameID: Self.gameID)
        persist()
    }

    /// 広告を見終えたので 1 回足してすぐ使う。見ている間に面が替わっていたら足さない（false → 「出せませんでした」）。
    func grantAdHint(forStage serial: Int) -> Bool {
        guard serial == stageSerial, !isSolved else { return false }
        adHints += 1
        useHint()
        return true
    }

    /// ヒントを押す前に、解けない形になっていないか（なっていれば広告を出さずに案内する）。
    func checkDeadEnd() -> Bool {
        guard !isSolved else { return false }
        isDeadEnd = CatSlideSolver.nextMove(board) == nil
        return isDeadEnd
    }

    // MARK: - 計時

    public func resumeTimerIfNeeded() {
        guard moves > 0, !isSolved, !stopwatch.isRunning else { return }
        startTimer()
    }

    public func pauseTimer() {
        syncElapsed()
        persist()
        stopwatch.stop()
    }

    public var isCounting: Bool { stopwatch.isRunning }

    func syncElapsed() {
        guard let advanced = stopwatch.advance(from: elapsedSeconds) else { return }
        elapsedSeconds = advanced.seconds
        if advanced.crossedPersistBoundary { persist() }
    }

    private func startTimer() {
        stopwatch.start(base: elapsedSeconds) { [weak self] in self?.syncElapsed() }
    }

    // MARK: - 決着・保存

    private func finish() {
        syncElapsed()
        stopwatch.stop()
        isSolved = true
        hint = nil
        services?.feedback.notify(.success)
        improvedBest = progress.record(stage: stage, moves: moves)
        if hasNextStage { progress.currentStage = min(stage + 1, progress.unlockedStage) }
        // 記録は★の合計（面を進める・★を集めるほど伸びる。区分は持たない）。
        recordResult = services?.gameDidFinish(
            gameID: Self.gameID,
            outcome: .win,
            score: GameScore(metric: .points, points: progress.totalStars, seconds: elapsedSeconds, moves: moves)
        )
        services?.snapshots.clear(for: Self.gameID)
    }

    private func persist() {
        guard moves > 0, !isSolved else { return }
        let snapshot = CatSlideSnapshot(stage: stage, positions: board.positions, history: history, moves: moves,
                                        elapsedSeconds: elapsedSeconds, hintsUsed: hintsUsed, adHints: adHints)
        services?.snapshots.saveReportingFailure(snapshot, for: Self.gameID)
    }
}
