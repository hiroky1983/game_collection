import Foundation
import Observation

/// 盤の上の猫 1 匹（見た目の動きを追うための番号つき）。ルールの判定は柄だけを見る（`CatSortBoard`）。
struct CatSortCat: Identifiable, Hashable, Sendable {
    let id: Int
    let coat: CatCoat
}

/// ねこの仕分けパズル（#3569・モック）の進行。4 つの遊び方で共有し、ルールの差分は `CatSortRules` が持つ。
///
/// 器をタップで選び、移動先をタップで動かす。できない手は `rejection` を立てて揺らす（盤は変えない）。
/// 元に戻す・やり直し・次のステージを持つ。ライフ制・中断データの保存・解析の送信は持たない（モック）。
@MainActor
@Observable
final class CatSortModel {
    let rule: CatSortRule
    private(set) var stage: Int
    private(set) var board: CatSortBoard
    /// 器ごとの猫（下から上）。`board.stacks` と常に同じ柄の並び。
    private(set) var cats: [[CatSortCat]]
    private(set) var selected: Int?
    private(set) var moves = 0
    /// 断った器と理由。`rejectionCount` が変わるたびに揺らす（同じ器が続けて断られても揺れるように）。
    private(set) var rejectedStack: Int?
    private(set) var rejection: CatSortRejection?
    private(set) var rejectionCount = 0
    /// 直前の手で動いた猫（ねこは液体の「伸びて流れる」演出用）。
    private(set) var lastMovedIDs: Set<Int> = []
    private(set) var moveCount = 0
    /// ごはんをもらって消えた列と、その猫（行列の演出用）。
    private(set) var fed: (lane: Int, cats: [CatSortCat])?
    private(set) var fedCount = 0
    /// 直前の手でそろった器（こたつで丸くなる・寝床の演出用）。
    private(set) var completedStack: Int?

    private var initialBoard: CatSortBoard
    private var initialCats: [[CatSortCat]]
    private var history: [(board: CatSortBoard, cats: [[CatSortCat]])] = []

    /// `board` はテストで決まった盤から始めるときだけ渡す（ふだんはステージの生成器の盤）。
    init(rule: CatSortRule, stage: Int = 1, board: CatSortBoard? = nil) {
        self.rule = rule
        self.stage = stage
        let board = board ?? CatSortGenerator.puzzle(rule: rule, stage: stage).board
        let cats = Self.numbered(board)
        self.board = board
        self.cats = cats
        self.initialBoard = board
        self.initialCats = cats
    }

    var isSolved: Bool { CatSortRules.isSolved(board, rule: rule) }
    var canUndo: Bool { !history.isEmpty && !isSolved }
    var hasProgressToLose: Bool { moves > 0 && !isSolved }
    var hasNextStage: Bool { stage < CatSortGenerator.stageCount }

    // MARK: - 操作

    func tap(_ index: Int) {
        guard !isSolved, board.stacks.indices.contains(index) else { return }
        guard let from = selected else {
            // 選ぶ前に、動かせない器はその場で断る（空の器・母猫だけの寝床・固定されたこたつ）。
            if board.stacks[index].isEmpty {
                reject(index, rule == .mother && board.mothers[index] != nil ? .motherStays : .emptySource)
            } else if rule == .dango && board.isComplete(index) {
                reject(index, .locked)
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
            history.append((board, cats))
            apply(result, from: from, to: index)
        }
    }

    func undo() {
        guard canUndo, let last = history.popLast() else { return }
        board = last.board
        cats = last.cats
        moves -= 1
        selected = nil
        rejection = nil
        lastMovedIDs = []
        completedStack = nil
        // 消えた列を戻したので、ごはんの演出は打ち切る（戻った猫と演出の猫が二重に出ないように）。
        fed = nil
    }

    /// このステージを最初から。
    func restart() {
        board = initialBoard
        cats = initialCats
        resetProgress()
    }

    func startStage(_ newStage: Int) {
        let clamped = max(1, min(CatSortGenerator.stageCount, newStage))
        stage = clamped
        let next = CatSortGenerator.puzzle(rule: rule, stage: clamped).board
        initialBoard = next
        initialCats = Self.numbered(next)
        restart()
    }

    // MARK: - 内部

    private func apply(_ result: CatSortMoveResult, from: Int, to: Int) {
        var nextCats = cats
        let movedCats = Array(nextCats[from].suffix(result.count))
        nextCats[from].removeLast(result.count)
        nextCats[to].append(contentsOf: movedCats)
        if let lane = result.clearedStack {
            fed = (lane, nextCats[lane])
            fedCount += 1
            nextCats[lane].removeAll()
        }
        board = result.board
        cats = nextCats
        moves += 1
        selected = nil
        rejection = nil
        lastMovedIDs = Set(movedCats.map(\.id))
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
        lastMovedIDs = []
        completedStack = nil
        fed = nil
    }

    private static func numbered(_ board: CatSortBoard) -> [[CatSortCat]] {
        var next = 0
        return board.stacks.map { stack in
            stack.map { coat in
                defer { next += 1 }
                return CatSortCat(id: next, coat: coat)
            }
        }
    }
}
