import Foundation
import Observation

/// ねこのお散歩（一筆書き・企画倉庫のモック）の進行。
///
/// 道は寝床から始まるマスの並びで、先頭に猫がいる。指でなぞると上下左右の隣へ 1 マスずつ歩き、
/// 通ってきたマスへなぞり戻す（または触れる）と、そこまで巻き戻す。
/// 元に戻す（なぞり 1 回ぶん）・やり直し・ステージ移動を持つ。中断データの保存・解析の送信は持たない（モック）。
@MainActor
@Observable
final class CatWalkModel {
    private(set) var stage: Int
    private(set) var puzzle: CatWalkPuzzle
    /// 寝床から猫までの道（最後が猫のいるマス）。
    private(set) var path: [Int]
    /// 歩けなかったマスと理由。`rejectionCount` が変わるたびに読み上げる（同じ理由が続いても読むように）。
    private(set) var rejection: CatWalkRejection?
    private(set) var rejectionCount = 0
    /// 猫の向き（横に歩いた最後の向き。右なら true）。絵を左右反転するのに使う。
    private(set) var facesRight = false

    /// なぞりの始まる前の道（元に戻すの単位は「なぞり 1 回」）。
    private var history: [[Int]] = []
    /// いまのなぞりが始まったときの道。なぞりの最中だけ持つ。
    private var strokeOrigin: [Int]?

    /// `puzzle` はテストで決まった盤から始めるときだけ渡す（ふだんはステージの盤）。
    init(stage: Int = 1, puzzle: CatWalkPuzzle? = nil) {
        let clamped = max(1, min(CatWalkStageBank.stageCount, stage))
        self.stage = clamped
        let puzzle = puzzle ?? CatWalkStageBank.puzzle(stage: clamped)
        self.puzzle = puzzle
        self.path = [puzzle.start]
    }

    var head: Int { path.last ?? puzzle.start }
    var isSolved: Bool { CatWalkRules.isSolved(puzzle, path: path) }
    /// 残りのマスの数。
    var remaining: Int { puzzle.freeCount - path.count }
    var canUndo: Bool { !history.isEmpty && !isSolved }
    var hasProgressToLose: Bool { path.count > 1 && !isSolved }
    var hasNextStage: Bool { stage < CatWalkStageBank.stageCount }

    // MARK: - なぞり

    /// 指が置かれた。猫のマスか道の途中なら、そこからなぞる（途中ならそこまで巻き戻す）。猫の隣なら 1 歩進む。
    func beginStroke(at cell: Int) {
        // 指を離した知らせが来ずに終わった前のなぞりがあれば、ここで締める。
        endStroke()
        guard !isSolved, puzzle.contains(cell) else { return }
        strokeOrigin = path
        if let index = path.firstIndex(of: cell) {
            rewind(to: index)
        } else if !step(to: cell) {
            // 歩けないマスから始めたなぞりは、指を離すまで無視する。
            strokeOrigin = nil
        }
    }

    /// 指が動いた。道の上のマスならそこまで巻き戻し、そうでなければ猫のマスから指のマスへ向かって 1 歩ずつ進む
    /// （速くなぞってマスを飛ばしても追いつく）。
    func extendStroke(to cell: Int) {
        guard strokeOrigin != nil, !isSolved, puzzle.contains(cell) else { return }
        if let index = path.firstIndex(of: cell) {
            rewind(to: index)
            return
        }
        var guardCount = 0
        while head != cell, guardCount < puzzle.width + puzzle.height {
            guardCount += 1
            // 行き先が塞がっているときは黙って止める（なぞりの最中に毎回読み上げない）。
            guard let next = stepToward(cell) else { break }
            append(next)
        }
    }

    /// 指が離れた。道が変わっていれば元に戻すの履歴に積む。
    func endStroke() {
        guard let origin = strokeOrigin else { return }
        strokeOrigin = nil
        if origin != path { history.append(origin) }
    }

    /// タップ 1 回（VoiceOver の代替操作）。猫の隣なら 1 歩、道の途中ならそこまで巻き戻す。
    func tap(_ cell: Int) {
        beginStroke(at: cell)
        endStroke()
    }

    // MARK: - ボタン

    /// なぞり 1 回ぶん戻す。
    func undo() {
        guard canUndo, let last = history.popLast() else { return }
        path = last
        rejection = nil
    }

    /// このステージを最初から。
    func restart() {
        path = [puzzle.start]
        history.removeAll()
        strokeOrigin = nil
        rejection = nil
        facesRight = false
    }

    func startStage(_ newStage: Int) {
        let clamped = max(1, min(CatWalkStageBank.stageCount, newStage))
        stage = clamped
        puzzle = CatWalkStageBank.puzzle(stage: clamped)
        restart()
    }

    // MARK: - 内部

    /// 1 歩進む。歩けなければ理由を立てて false。
    @discardableResult
    private func step(to cell: Int) -> Bool {
        if let reason = CatWalkRules.rejection(puzzle, path: path, to: cell) {
            rejection = reason
            rejectionCount += 1
            return false
        }
        append(cell)
        return true
    }

    private func append(_ cell: Int) {
        let from = head
        if puzzle.row(from) == puzzle.row(cell) { facesRight = cell > from }
        path.append(cell)
        rejection = nil
    }

    private func rewind(to index: Int) {
        guard index < path.count - 1 else { return }
        path.removeSubrange((index + 1)...)
        rejection = nil
    }

    /// 猫のマスから `target` へ向かって歩ける隣のマス（縦横の差の大きい向きを先に試す）。無ければ nil。
    private func stepToward(_ target: Int) -> Int? {
        let dr = puzzle.row(target) - puzzle.row(head)
        let dc = puzzle.col(target) - puzzle.col(head)
        let vertical = dr == 0 ? nil : head + (dr > 0 ? puzzle.width : -puzzle.width)
        let horizontal = dc == 0 ? nil : head + (dc > 0 ? 1 : -1)
        let candidates = (abs(dr) >= abs(dc) ? [vertical, horizontal] : [horizontal, vertical]).compactMap { $0 }
        return candidates.first { CatWalkRules.canStep(puzzle, path: path, to: $0) }
    }
}
