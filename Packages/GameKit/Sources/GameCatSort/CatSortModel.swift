import Foundation
import Observation

/// 盤の上の物 1 つ（見た目の動きを追うための番号つき）。ルールの判定は中身だけを見る（`CatSortBoard`）。
struct CatSortPiece: Identifiable, Hashable, Sendable {
    let id: Int
    let item: CatSortItem
}

/// 直前の 1 手（注ぐ・跳ねる演出に使う）。
struct CatSortLastMove: Equatable, Sendable {
    let from: Int
    let to: Int
    /// 動いた数。
    let count: Int
    let item: CatSortItem
}

/// ねこの仕分けパズル（#3569・モック）の進行（遊び方は「ねこは液体」。4 案から残した 1 つ）。
///
/// 器をタップで選び、移動先をタップで動かす。できない手は `rejection` を立てて揺らす（盤は変えない）。
/// 元に戻す・やり直し・次のステージを持つ。ライフ制・中断データの保存・解析の送信は持たない（モック）。
@MainActor
@Observable
final class CatSortModel {
    let rule: CatSortRule
    private(set) var stage: Int
    private(set) var board: CatSortBoard
    /// 器ごとの物（下から上）。`board.stacks` と常に同じ並び。
    private(set) var pieces: [[CatSortPiece]]
    private(set) var selected: Int?
    private(set) var moves = 0
    /// 断った器と理由。`rejectionCount` が変わるたびに揺らす（同じ器が続けて断られても揺れるように）。
    private(set) var rejectedStack: Int?
    private(set) var rejection: CatSortRejection?
    private(set) var rejectionCount = 0
    /// 直前の手（ねこは液体の「伸びて流れる」演出用）。取り消し・やり直しで消える。
    private(set) var lastMove: CatSortLastMove?
    private(set) var moveCount = 0
    /// 直前の手でそろった器（演出用）。
    private(set) var completedStack: Int?

    private var initialBoard: CatSortBoard
    private var initialPieces: [[CatSortPiece]]
    private var history: [(board: CatSortBoard, pieces: [[CatSortPiece]])] = []

    /// `board` はテストで決まった盤から始めるときだけ渡す（ふだんはステージの生成器の盤）。
    init(rule: CatSortRule, stage: Int = 1, board: CatSortBoard? = nil) {
        self.rule = rule
        let stage = max(1, min(CatSortGenerator.stageCount, stage))
        self.stage = stage
        let board = board ?? CatSortGenerator.puzzle(rule: rule, stage: stage).board
        let pieces = Self.numbered(board)
        self.board = board
        self.pieces = pieces
        self.initialBoard = board
        self.initialPieces = pieces
    }

    var isSolved: Bool { CatSortRules.isSolved(board, rule: rule) }
    var canUndo: Bool { !history.isEmpty && !isSolved }
    var hasProgressToLose: Bool { moves > 0 && !isSolved }
    var hasNextStage: Bool { stage < CatSortGenerator.stageCount }
    /// このステージで初めて出る仕掛け（1 行の説明を出す）。
    var introducedGimmick: CatSortGimmick? { CatSortGenerator.introducedGimmick(rule: rule, stage: stage) }

    // MARK: - 操作

    func tap(_ index: Int) {
        guard !isSolved, board.stacks.indices.contains(index) else { return }
        guard let from = selected else {
            // 選ぶ前に、動かせない器（空の器）はその場で断る。
            if board.stacks[index].isEmpty {
                reject(index, .emptySource)
            } else {
                selected = index
                rejection = nil
            }
            return
        }
        if from == index {
            selected = nil
            return
        }
        switch CatSortRules.move(board, from: from, to: index, rule: rule) {
        case .failure(let reason):
            selected = nil
            reject(index, reason)
        case .success(let result):
            history.append((board, pieces))
            apply(result, from: from, to: index)
        }
    }

    func undo() {
        guard canUndo, let last = history.popLast() else { return }
        board = last.board
        pieces = last.pieces
        moves -= 1
        selected = nil
        rejection = nil
        lastMove = nil
        completedStack = nil
    }

    /// このステージを最初から。
    func restart() {
        board = initialBoard
        pieces = initialPieces
        resetProgress()
    }

    func startStage(_ newStage: Int) {
        let clamped = max(1, min(CatSortGenerator.stageCount, newStage))
        stage = clamped
        let next = CatSortGenerator.puzzle(rule: rule, stage: clamped).board
        initialBoard = next
        initialPieces = Self.numbered(next)
        restart()
    }

    // MARK: - 内部

    private func apply(_ result: CatSortMoveResult, from: Int, to: Int) {
        var next = pieces
        let moved = Array(next[from].suffix(result.count))
        next[from].removeLast(result.count)
        next[to].append(contentsOf: moved)
        board = result.board
        pieces = next
        moves += 1
        selected = nil
        rejection = nil
        lastMove = CatSortLastMove(from: from, to: to, count: result.count, item: moved[0].item)
        moveCount += 1
        completedStack = result.completedStack
    }

    private func reject(_ index: Int, _ reason: CatSortRejection) {
        rejectedStack = index
        rejection = reason
        rejectionCount += 1
    }

    private func resetProgress() {
        history.removeAll()
        moves = 0
        selected = nil
        rejection = nil
        rejectedStack = nil
        lastMove = nil
        completedStack = nil
    }

    private static func numbered(_ board: CatSortBoard) -> [[CatSortPiece]] {
        var next = 0
        return board.stacks.map { stack in
            stack.map { item in
                defer { next += 1 }
                return CatSortPiece(id: next, item: item)
            }
        }
    }
}
