import Foundation
import Observation
import Core

/// 手番の中の段階。
public enum LudoPhase: Int, Codable, Sendable {
    /// サイコロを振る前。
    case roll = 0
    /// 振った目で動かす駒を選ぶ。
    case move = 1
    /// 振ったが動かせる駒が無い（または 3 回続けて 6）。少し見せてから手番を進める。
    case pass = 2
}

/// 直前に起きたこと（状況の 1 行・読み上げ）。永続化しない。
public enum LudoEvent: Equatable, Sendable {
    case moved(LudoMove)
    case noMove(seat: LudoSeat, die: Int)
    case threeSixes(seat: LudoSeat)
}

/// 中断データ。あとから足す鍵は optional にする（規約「1局=1RuleSet」の 2 と同じ理由）。
struct LudoSnapshot: Codable {
    let progress: [[Int]]
    let currentSeat: Int
    let phase: Int
    let die: Int?
    let sixesInRow: Int
    let aiLevel: Int
    let turnID: Int
    let startedAt: Date
}

/// ルドー（1 人 対 CPU 3 人・#3376・企画倉庫）。人間は赤（左下）で、手番は赤 → 緑 → 黄 → 青。
///
/// 人間は「振る」でサイコロを振り、光った駒をタップして動かす。CPU の手番と、動かせる駒が無いときの
/// パスは、オセロと同じ `withAITurnGuard` の定石で 1 段ずつ進める（#531。View の `.task(id:)` が
/// 手番の鍵 `aiTurnKey` の変化で起こす）。運のゲームなので「待った」とヒントは持たない。
@MainActor
@Observable
public final class LudoModel: AITurnGuarded {
    /// `GameModule.id` と同じ値。`LudoModuleTests` が一致を確かめる。
    public static let gameID = "ludo"
    /// 人間は常に赤。
    public static let human = LudoSeat.red

    public private(set) var board: LudoBoard
    public private(set) var currentSeat: LudoSeat
    public private(set) var phase: LudoPhase
    /// いまの手番で最後に振った目。振る前は nil。
    public private(set) var die: Int?
    /// この手番で続けて出た 6 の数。
    public private(set) var sixesInRow: Int
    public private(set) var aiLevel: Int
    public private(set) var winner: LudoSeat?
    public private(set) var isThinking = false
    public private(set) var turnID: Int
    /// 新規対局のたびに増える通し番号（CPU 起動トリガー用。永続化しない）。
    public private(set) var gameSerial = 0
    public private(set) var lastEvent: LudoEvent?
    /// CPU が動いた（またはパスした）直後の `aiTurnKey`。View はこれと一致するときだけ読み上げる（#3062）。
    public private(set) var lastCPUMoveKey: AITurnKey?
    /// 直近の決着で確定した自己ベスト（#115）。リザルトに 1 行出す。
    public private(set) var recordResult: RecordResult?

    private let services: GameServices?
    public let gameID: String = LudoModel.gameID
    public var humanSeat: LudoSeat { Self.human }
    /// CPU が 1 段（振る・動かす）進めるまでの間合い。テストは `.zero`。
    private let cpuDelay: Duration
    private var rng: SplitMix64
    /// 入門の無作為選択の種（テスト用。nil なら毎回変わる）。
    private let engineSeed: UInt64?
    private var startedAt: Date
    /// 人間がこの局で 1 回でも駒を動かしたか。動かすまでは保存しない（開いて振っただけの局は「続き」ではない）。
    private var humanHasMoved: Bool
    /// 投了で終わった局か（結果カードで「4 つゴールした」と言わないため）。
    public private(set) var didResign = false
    /// 思考タスクの待ち合わせ点（テスト専用）。
    @ObservationIgnored var thinkingGate: (@MainActor () async -> Void)?
    #if DEBUG
    private var isPreviewCapture = false
    #endif

    public var gameOver: Bool { winner != nil }
    public var isAITurn: Bool { !gameOver && currentSeat != humanSeat }
    public var reviewOutcome: GameOutcome { winner == humanSeat ? .win : .loss }
    public var aiTurnKey: AITurnKey { AITurnKey(gameSerial: gameSerial, ply: turnID) }
    /// View の `.task(id:)` が自動で進める段か（CPU の手番か、人間のパスの見せ時間）。
    public var needsAutoStep: Bool { !gameOver && (isAITurn || phase == .pass) }
    /// 人間がいま「振る」を押せるか。
    public var canRoll: Bool { !gameOver && !isAITurn && phase == .roll }
    /// 人間がいま動かせる手。
    public var legalMoves: [LudoMove] {
        guard !gameOver, !isAITurn, phase == .move, let die else { return [] }
        return LudoRules.legalMoves(board: board, seat: humanSeat, die: die)
    }
    /// 光らせる駒（人間の動かせる駒の番号）。
    public var movablePieces: Set<Int> { Set(legalMoves.map(\.piece)) }
    /// 「新規対局」で失われる進行があるか（人間が 1 回でも動かした未決着の局）。
    public var hasProgressToLose: Bool { !gameOver && humanHasMoved }

    public init(
        services: GameServices? = nil,
        cpuDelay: Duration = .milliseconds(600),
        seed: UInt64? = nil
    ) {
        self.services = services
        self.cpuDelay = cpuDelay
        engineSeed = seed
        rng = SplitMix64(seed: seed ?? UInt64.random(in: 0...UInt64.max))
        if let snap = services?.snapshots.load(LudoSnapshot.self, for: Self.gameID),
           let seat = LudoSeat(rawValue: snap.currentSeat),
           let phase = LudoPhase(rawValue: snap.phase),
           LudoRules.isConsistent(LudoBoard(progress: snap.progress)),
           LudoRules.winner(of: LudoBoard(progress: snap.progress)) == nil,
           phase == .roll || snap.die.map({ (1...6).contains($0) }) == true,
           (0...LudoRules.maxSixesInRow).contains(snap.sixesInRow),
           // 「動かす」で保存された盤に動かせる駒が無いと、振ることも駒を選ぶこともできず止まるので捨てる。
           phase != .move || !LudoRules.legalMoves(board: LudoBoard(progress: snap.progress),
                                                   seat: seat, die: snap.die ?? 0).isEmpty {
            board         = LudoBoard(progress: snap.progress)
            currentSeat   = seat
            self.phase    = phase
            die           = snap.die
            sixesInRow    = snap.sixesInRow
            aiLevel       = snap.aiLevel
            turnID        = snap.turnID
            startedAt     = snap.startedAt
            humanHasMoved = true
        } else {
            // 壊れた・終局済みの中断データは読まずに捨てる（開くたびに同じ盤で詰まらないように）。
            services?.snapshots.clear(for: Self.gameID)
            board         = LudoBoard()
            currentSeat   = Self.human
            phase         = .roll
            die           = nil
            sixesInRow    = 0
            // 開始シートの初期値は最後に選んだ強さ（#3224）。初回・読めないときは標準。
            aiLevel       = CPUStrength.strength(
                for: services?.playLog?.lastStart(Int.self, gameID: Self.gameID) ?? CPUStrength.standard.rawValue
            ).rawValue
            turnID        = 0
            startedAt     = Date()
            humanHasMoved = false
            // 中断からの復元は「新しいプレイ」ではないので解析の開始は数えない（#158）。
            // 開始シートは通らないので `level` は載せない（バックギャモンと同じ）。
            services?.gameDidStart(gameID: gameID)
        }
    }

    // MARK: - 操作

    /// 人間が「振る」を押した。
    public func roll() {
        guard canRoll else { return }
        services?.feedback.impact(.light)
        performRoll(rollDie())
    }

    /// 人間が駒をタップした。動かせない駒なら警告の触覚だけ。
    public func tap(piece: Int) {
        guard !gameOver, !isAITurn, phase == .move else { return }
        guard let move = legalMoves.first(where: { $0.piece == piece }) else {
            services?.feedback.notify(.warning)
            return
        }
        play(move)
    }

    /// 盤のマス（外周・直線・陣地の駒）をタップした。そこにいる人間の動かせる駒を動かす。
    /// 重なっている駒はどれを動かしても同じ結果なので、番号の小さい駒を選ぶ。
    public func tap(atGrid point: CGPoint) {
        guard let piece = Self.piece(at: point, board: board, seat: humanSeat, among: movablePieces) else {
            if !gameOver, !isAITurn, phase == .move { services?.feedback.notify(.warning) }
            return
        }
        tap(piece: piece)
    }

    /// マス単位の座標 → そこに描かれている `seat` の駒（`among` に含まれるものだけ）。一番近い駒を返す。
    nonisolated static func piece(at point: CGPoint, board: LudoBoard, seat: LudoSeat, among pieces: Set<Int>) -> Int? {
        var best: (piece: Int, distance: CGFloat)?
        for piece in pieces.sorted() {
            let c = LudoGeometry.center(seat: seat, piece: piece, progress: board.position(seat, piece))
            let d: CGFloat = hypot(c.x - point.x, c.y - point.y)
            // 陣地の置き場は 2 マス間隔なので、1 マス弱の半径で拾う。
            guard d <= 0.95 else { continue }
            if best == nil || d < best!.distance { best = (piece, d) }
        }
        return best?.piece
    }

    public func resign() {
        guard !gameOver else { return }
        didResign = true
        finish(winner: humanSeat.next)
    }

    /// CPU の 1 段（振る・動かす）と、パスの見せ時間を進める。View の `.task(id:)` から呼ぶ。
    public func performAIMoveIfNeeded() async {
        guard needsAutoStep, !isThinking else { return }
        if phase == .pass {
            await withAITurnGuard(key: \.aiTurnKey, thinking: \.isThinking) {
                try? await Task.sleep(for: cpuDelay * 2)
            } commit: { _ in
                guard !gameOver, phase == .pass else { return }
                finishPass()
            }
            return
        }
        switch phase {
        case .roll:
            await withAITurnGuard(key: \.aiTurnKey, thinking: \.isThinking) {
                try? await Task.sleep(for: cpuDelay)
            } commit: { _ in
                guard isAITurn, phase == .roll else { return }
                performRoll(rollDie())
            }
        case .move:
            await withAITurnGuard(key: \.aiTurnKey, thinking: \.isThinking) {
                let b = board, s = currentSeat, d = die ?? 0, lvl = aiLevel
                let seed = engineSeed.map { $0 &+ UInt64(turnID) }
                await thinkingGate?()
                let move = LudoEngine(level: lvl, seed: seed).bestMove(board: b, seat: s, die: d)
                try? await Task.sleep(for: cpuDelay)
                return move
            } commit: { move in
                guard isAITurn, phase == .move, let move, let die else { return }
                // 旧局面で選んだ手をそのまま指さない。いまの合法手に含まれるときだけ進める。
                guard LudoRules.legalMoves(board: board, seat: currentSeat, die: die).contains(move) else { return }
                play(move)
            }
        case .pass:
            break
        }
    }

    public func newGame(aiLevel: Int = CPUStrength.standard.rawValue) {
        self.aiLevel = aiLevel
        services?.playLog?.saveLastStart(aiLevel, gameID: gameID)
        board = LudoBoard()
        currentSeat = humanSeat
        phase = .roll
        die = nil
        sixesInRow = 0
        winner = nil
        didResign = false
        lastEvent = nil
        lastCPUMoveKey = nil
        recordResult = nil
        humanHasMoved = false
        startedAt = Date()
        turnID = 0
        gameSerial += 1
        isThinking = false
        // まだ 1 回も動かしていない局は `persist()` が保存しないので、前の対局の中断データはここで消す。
        services?.snapshots.clear(for: gameID)
        services?.gameDidRestart(gameID: gameID, level: CPUStrength.analyticsLevel(forLevel: aiLevel))
    }

    public func clearSnapshot() { services?.snapshots.clear(for: gameID) }

    // MARK: - 進行

    private func rollDie() -> Int { Int(rng.next() % 6) + 1 }

    /// 目を確定する。動かせる駒が無い・3 回続けて 6 ならパスの段へ。
    private func performRoll(_ value: Int) {
        die = value
        sixesInRow = value == 6 ? sixesInRow + 1 : 0
        if sixesInRow >= LudoRules.maxSixesInRow {
            phase = .pass
            lastEvent = .threeSixes(seat: currentSeat)
        } else if LudoRules.legalMoves(board: board, seat: currentSeat, die: value).isEmpty {
            phase = .pass
            lastEvent = .noMove(seat: currentSeat, die: value)
        } else {
            phase = .move
        }
        turnID += 1
        persist()
    }

    /// パスの見せ時間が終わった。6 で動かせなかっただけなら同じ席がもう 1 回振る。
    private func finishPass() {
        let mover = currentSeat
        if let die, LudoRules.grantsExtraRoll(die: die, sixesInRow: sixesInRow) {
            phase = .roll
        } else {
            advanceSeat()
        }
        turnID += 1
        if mover != humanSeat { lastCPUMoveKey = aiTurnKey }
        persist()
    }

    private func play(_ move: LudoMove) {
        let mover = currentSeat
        if mover == humanSeat {
            // 人間が駒を動かした = 捨てたら途中離脱として数える盤面（#500）。冪等。
            humanHasMoved = true
            services?.gameDidProgress(gameID: gameID)
        }
        board = LudoRules.apply(move, to: board)
        lastEvent = .moved(move)
        if let w = LudoRules.winner(of: board) {
            turnID += 1
            if mover != humanSeat { lastCPUMoveKey = aiTurnKey }
            finish(winner: w)
            return
        }
        if mover == humanSeat {
            services?.feedback.impact(move.captures.isEmpty ? .medium : .rigid)
        }
        if let die, LudoRules.grantsExtraRoll(die: die, sixesInRow: sixesInRow) {
            phase = .roll
        } else {
            advanceSeat()
        }
        turnID += 1
        if mover != humanSeat { lastCPUMoveKey = aiTurnKey }
        persist()
    }

    private func advanceSeat() {
        currentSeat = currentSeat.next
        phase = .roll
        die = nil
        sixesInRow = 0
    }

    private func finish(winner seat: LudoSeat) {
        winner = seat
        phase = .roll
        services?.feedback.notify(seat == humanSeat ? .success : .error)
        #if DEBUG
        // 撮影用の勝ちは実際の成績・保存対局に触れない（PR #3572 の指摘）。
        if isPreviewCapture { return }
        #endif
        recordResult = services?.gameDidFinish(gameID: gameID, outcome: reviewOutcome, score: GameScore(metric: .winLoss))
        persist()
    }

    private func persist() {
        #if DEBUG
        if isPreviewCapture { return }
        #endif
        guard !gameOver else {
            services?.snapshots.clear(for: gameID)
            return
        }
        // 人間が 1 回も駒を動かしていない局は保存しない（#240）。振っただけ・CPU が動いただけでは「続き」ではない。
        guard humanHasMoved else { return }
        let snap = LudoSnapshot(
            progress: board.progress, currentSeat: currentSeat.rawValue, phase: phase.rawValue,
            die: die, sixesInRow: sixesInRow, aiLevel: aiLevel, turnID: turnID, startedAt: startedAt
        )
        services?.snapshots.saveReportingFailure(snap, for: gameID)
    }

    // MARK: - テスト・撮影用

    #if DEBUG
    /// 任意の局面を作る（テスト・撮影用）。`die` を渡すとその目を振った直後にする。
    /// 中断データには流さない（保存対局を壊さない・PR #367 の指摘と同じ）。
    public func configureForTesting(board: LudoBoard, seat: LudoSeat = LudoModel.human, die: Int? = nil, sixesInRow: Int = 0) {
        isPreviewCapture = true
        defer { isPreviewCapture = false }
        precondition(LudoRules.isConsistent(board), "駒の数・位置が壊れている")
        self.board = board
        currentSeat = seat
        winner = nil
        didResign = false
        lastEvent = nil
        lastCPUMoveKey = nil
        recordResult = nil
        gameSerial += 1
        isThinking = false
        phase = .roll
        self.die = nil
        self.sixesInRow = sixesInRow
        if let die { performRoll(die) } else { turnID += 1 }
    }

    /// 目を指定して振る（テスト用）。人間でも CPU でも、振る前の段でだけ効く。
    public func rollForTesting(_ value: Int) {
        guard !gameOver, phase == .roll else { return }
        performRoll(value)
    }

    /// 撮影用（`-ludoScenario <名前>`）: 見せたい局面へ差し替える。
    public func applyDebugScenario(_ name: String) {
        switch name {
        case "midgame":
            // 赤が 4 を出し、緑の駒を取れる・★へ逃げられる・直線へ入れる駒がある局面。
            configureForTesting(board: LudoBoard(progress: [
                [3, 9, 48, -1],       // 赤
                [46, 20, -1, -1],     // 緑（46 は赤から見て 7 の位置 = 赤の 3 から 4 先）
                [30, 5, 56, -1],      // 黄
                [12, -1, -1, -1],     // 青
            ]), die: 4)
        case "endgame":
            configureForTesting(board: LudoBoard(progress: [
                [56, 56, 56, 53],
                [56, 40, 22, -1],
                [56, 56, 50, 10],
                [44, 30, -1, -1],
            ]), die: 3)
        case "won":
            // 結果の撮影用: 終盤の局面から、赤の最後の駒をちょうど 3 でゴールさせて勝ちで終える。
            applyDebugScenario("endgame")
            isPreviewCapture = true
            defer { isPreviewCapture = false }
            tap(piece: 3)
        default:
            break
        }
    }
    #endif
}
