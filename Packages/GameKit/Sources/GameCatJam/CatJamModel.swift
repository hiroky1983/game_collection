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

/// ねこのおでかけのゲーム状態。面・盤・手数・経過秒・ヒントを持ち、中断データと面ごとの記録を書く。
///
/// 猫を上下左右に滑らせ（何マス動かしても 1 手）、同じ毛色ののれんへ体の幅をぴったり合わせて押し込むと外へ出る。
/// 全員出たらクリア。「戻す」は何度でも無料。ヒントは 1 面につき 1 回無料、使い切ったら広告を見て 1 回ずつ足せる。
@MainActor
@Observable
public final class CatJamModel {
    nonisolated public static let gameID = "catjam"
    /// 計時中に保存し直す間隔（秒）。他の計時のあるゲームと同じ幅。
    static let persistInterval = 10
    /// 1 面ごとの無料のヒント。
    static let freeHintsPerStage = 1

    public private(set) var stage: Int
    private(set) var board: CatJamBoard
    public private(set) var moves = 0
    /// 1 手目を動かしてからの経過秒。
    public private(set) var elapsedSeconds = 0
    public private(set) var isSolved = false
    /// この面で使ったヒント（無料・広告の合計）。
    public private(set) var hintsUsed = 0
    /// 広告で足した、まだ使っていないヒント。
    public private(set) var adHints = 0
    /// いま出しているヒント（次に動かす猫と向き・距離）。盤が動いたら消える。
    private(set) var hint: CatJamMove?
    /// ヒントを探しきれなかった（ふつうは起きない。残りは減らさない）。
    public private(set) var hintFailed = false
    /// ヒントを探している最中（ボタンを押せなくする・考え中の印を出す）。
    public private(set) var isFindingHint = false
    /// 外へ出た猫（猫の番号 → 出たときの様子）。
    private(set) var departures: [Int: CatJamDeparture] = [:]
    /// 裏で走っているヒントの探索（画面を離れたら取り消す）。
    @ObservationIgnored private var hintSearch: Task<Void, Never>?
    /// いちばん最近外へ出た猫（のれんの前のお祝いの演出用）。
    private(set) var lastDeparture: (cat: Int, departure: CatJamDeparture)?
    /// 動かそうとして壁・家具・猫に当たった・寝ていて動かなかった回数（View が揺らし・音に使う）。
    public private(set) var bumpCount = 0
    /// 最後に当たった猫。
    private(set) var lastBumper: Int?
    /// 直近のクリアで確定した自己ベスト（★の合計）。
    public private(set) var recordResult: RecordResult?
    /// 直近のクリアで面の手数を更新したか（初クリアも含む）。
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
            hintsUsed = max(0, snap.hintsUsed)
            adHints = max(0, snap.adHints)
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

    /// いまの手数で解けたときの★（遊んでいる間は「このまま行けば」の目安）。
    var stars: Int { CatJamRating.stars(moves: moves, minimum: minimumMoves) }

    /// 遊べるいちばん先の面。
    var unlockedStage: Int { progress.unlockedStage }
    var totalStars: Int { progress.totalStars }
    func bestStars(for number: Int) -> Int { progress.stars(for: number) }
    func bestMoves(for number: Int) -> Int? { progress.bestMoves[number] }

    public var hasNextStage: Bool { stage < CatJamStages.count }

    /// 「＋」・面の切り替えで失われる進行があるか。
    public var hasProgressToLose: Bool { moves > 0 && !isSolved }
    public var canUndo: Bool { !history.isEmpty && !isSolved }

    /// 無料・広告のぶんを合わせて、いま使えるヒント。
    var hintsRemaining: Int { max(0, Self.freeHintsPerStage - hintsUsed) + adHints }
    var needsAdForHint: Bool { hintsRemaining == 0 }

    /// 盤に 2 色以上いる（首輪の目印を出す）。
    var showsCharms: Bool { board.coatCount >= CatJamArt.charmCoatThreshold }

    // MARK: - 操作

    /// `cat` を `direction` へ `distance` マス滑らせる（ぶつかるまでの距離 + 1 なら外へ出る）。指せない手なら何もしないで false。
    @discardableResult
    func move(_ cat: Int, _ direction: CatJamDirection, distance: Int) -> Bool {
        guard !isSolved, board.positions.indices.contains(cat), let origin = board.positions[cat],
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
        hint = nil
        hintFailed = false
        if moves == 1 { startTimer() }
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
        guard !isSolved, board.positions.indices.contains(cat) else { return }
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
        hint = nil
        hintFailed = false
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
        resetBoard()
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
        resetBoard()
        elapsedSeconds = 0
        isSolved = false
        hintsUsed = 0
        adHints = 0
        recordResult = nil
        improvedBest = false
        stageSerial += 1
        progress.currentStage = target
        services?.snapshots.clear(for: Self.gameID)
        services?.gameDidRestart(gameID: Self.gameID, level: .stage(target))
    }

    private func resetBoard() {
        board = currentStage.board
        history = []
        moves = 0
        hint = nil
        hintFailed = false
        departures = [:]
        lastDeparture = nil
    }

    // MARK: - ヒント

    /// ヒントを 1 回使う（残りがあるときだけ）。次の一手を探して `hint` に出す。
    /// 大きな盤では探すのに少しかかるので、画面を止めないよう裏で探す（`findHint` を待つ）。
    func useHint() {
        hintSearch?.cancel()
        hintSearch = Task { [weak self] in await self?.findHint() }
    }

    /// 画面を離れるとき、探している途中のヒントを捨てる。開き直した新しい画面が同じ面を進めたあとに、
    /// 古い画面の探索が終わって古い盤を保存し直さないように。
    public func cancelHintSearch() {
        hintSearch?.cancel()
        hintSearch = nil
    }

    /// 次の一手を裏で探して `hint` に出す。探している間に盤が動いたら、出さずに残りも減らさない。
    /// 探しきれなければ残りは減らさず `hintFailed`。
    func findHint() async {
        guard !isSolved, hintsRemaining > 0, !isFindingHint else { return }
        isFindingHint = true
        defer { isFindingHint = false }
        let searched = board
        let serial = stageSerial
        let move = await Task.detached(priority: .userInitiated) { CatJamSolver.nextMove(searched) }.value
        guard !Task.isCancelled, serial == stageSerial, board == searched, !isSolved else { return }
        guard let move else {
            hintFailed = true
            hint = nil
            return
        }
        if hintsUsed >= Self.freeHintsPerStage { adHints = max(0, adHints - 1) }
        hintsUsed += 1
        hint = move
        hintFailed = false
        services?.gameDidUseHint(gameID: Self.gameID)
        persist()
    }

    /// 広告を見終えたので 1 回足してすぐ使う。見ている間に面が替わっていたら足さない（false → 「出せませんでした」）。
    @discardableResult
    func grantAdHint(forGame serial: Int) -> Bool {
        guard serial == stageSerial, !isSolved else { return false }
        adHints += 1
        useHint()
        return true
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
        services?.feedback.impact(.cat(.clear))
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
        let snapshot = CatJamSnapshot(stage: stage, positions: CatJamSnapshot.encode(board),
                                      history: history.map(CatJamSnapshot.encode), moves: moves,
                                      elapsedSeconds: elapsedSeconds, hintsUsed: hintsUsed, adHints: adHints)
        services?.snapshots.saveReportingFailure(snapshot, for: Self.gameID)
    }
}
