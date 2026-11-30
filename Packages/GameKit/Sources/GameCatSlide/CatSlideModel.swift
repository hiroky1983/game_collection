import Foundation
import Observation

/// クリアの★（最短手数と比べる）。最短どおりで ★3、最短 + max(2, 最短の半分) 手までで ★2、それより多いと ★1。
enum CatSlideRating {
    static func stars(moves: Int, minimum: Int) -> Int {
        if moves <= minimum { return 3 }
        if moves <= minimum + max(2, minimum / 2) { return 2 }
        return 1
    }
}

/// ねこの通り道（企画倉庫のデモ）の進行。
///
/// 家具をドラッグで滑らせ（何マス動かしても 1 手）、猫が右端の窓辺に着いたらクリア。
/// 元に戻す・やり直し・ステージの切り替えを持つ。広告・解析の送信・中断データの保存は持たない（モック）。
@MainActor
@Observable
final class CatSlideModel {
    private(set) var stage: Int
    private(set) var board: CatSlideBoard
    private(set) var moves = 0
    /// 直前に動かしたもの（読み上げ・強調用）。
    private(set) var lastMoved: Int?
    /// このステージの最短手数（ステージ表の検証済みの値。テストで渡した盤ならその場で解く）。
    private(set) var minimumMoves: Int

    private var initialBoard: CatSlideBoard
    private var history: [CatSlideBoard] = []

    /// `board` はテストで決まった盤から始めるときだけ渡す（ふだんはステージの盤）。
    init(stage: Int = 1, board: CatSlideBoard? = nil) {
        let clamped = max(1, min(CatSlideStages.count, stage))
        self.stage = clamped
        let start = board ?? CatSlideStages.board(clamped)
        self.board = start
        self.initialBoard = start
        self.minimumMoves = board.map { CatSlideSolver.minimumMoves($0) ?? 0 } ?? CatSlideStages.minimumMoves(clamped)
    }

    var isSolved: Bool { board.isSolved }
    var canUndo: Bool { !history.isEmpty && !isSolved }
    var hasProgressToLose: Bool { moves > 0 && !isSolved }
    var hasNextStage: Bool { stage < CatSlideStages.count }
    var stars: Int { CatSlideRating.stars(moves: moves, minimum: minimumMoves) }

    // MARK: - 操作

    /// `piece` を `delta` マス滑らせる。動けない幅なら何もしないで false。
    @discardableResult
    func slide(_ piece: Int, by delta: Int) -> Bool {
        guard !isSolved, let next = board.applying(CatSlideMove(piece: piece, delta: delta)) else { return false }
        history.append(board)
        board = next
        moves += 1
        lastMoved = piece
        return true
    }

    func undo() {
        guard canUndo, let previous = history.popLast() else { return }
        board = previous
        moves -= 1
        lastMoved = nil
    }

    /// このステージを最初から。
    func restart() {
        board = initialBoard
        history.removeAll()
        moves = 0
        lastMoved = nil
    }

    func startStage(_ newStage: Int) {
        stage = max(1, min(CatSlideStages.count, newStage))
        initialBoard = CatSlideStages.board(stage)
        minimumMoves = CatSlideStages.minimumMoves(stage)
        restart()
    }
}
