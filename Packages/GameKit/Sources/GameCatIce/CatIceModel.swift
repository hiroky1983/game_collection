import Foundation
import Observation

/// 「つるつるフローリング」（企画倉庫のデモ）の進行。
///
/// 向きを受け取って `CatIceRules` で 1 手進め、元に戻す・やり直し・ステージの切り替えを持つ。
/// 何も変わらない手（壁に向かって押しただけ）は手数に数えず、`bumpCount` を増やして画面に「ごつん」と伝える。
/// 広告・解析・中断データの保存はつながない（モック）。★は画面を開いているあいだだけ覚える。
@MainActor
@Observable
final class CatIceModel {
    private(set) var stageNumber: Int
    private(set) var stage: CatIceStage
    private(set) var state: CatIceState
    private(set) var moves = 0
    /// 直前の手（滑るアニメーションの長さと猫の向きに使う）。
    private(set) var lastSlide: CatIceSlide?
    private(set) var lastDirection: CatIceDirection?
    /// 何も変わらない手を受けた回数（揺らす演出のきっかけ）。
    private(set) var bumpCount = 0
    /// クリアしたステージの一番よい★（このセッションだけ）。
    private(set) var bestStars: [Int: Int] = [:]

    /// 画面に出す段ボールの並び（押しても同じ番号のまま動かして、滑らかに動いて見えるように）。
    private(set) var boxes: [CatIcePoint]

    private var history: [(state: CatIceState, boxes: [CatIcePoint])] = []

    init(stage: Int = 1) {
        let number = max(1, min(CatIceStageBank.stageCount, stage))
        stageNumber = number
        let board = CatIceStageBank.stage(number)
        self.stage = board
        state = board.start
        boxes = board.start.boxes.sorted()
    }

    /// テスト用: 任意の盤から始める。
    init(board: CatIceStage) {
        stageNumber = 1
        stage = board
        state = board.start
        boxes = board.start.boxes.sorted()
    }

    var isCleared: Bool { CatIceRules.isCleared(state, in: stage) }
    var canUndo: Bool { !history.isEmpty && !isCleared }
    var hasProgressToLose: Bool { moves > 0 && !isCleared }
    var hasNextStage: Bool { stageNumber < CatIceStageBank.stageCount }
    var hasPreviousStage: Bool { stageNumber > 1 }
    var stars: Int { CatIceRules.stars(moves: moves, par: stage.par) }

    // MARK: - 操作

    /// 1 手滑らせる。盤が変わったら true。
    @discardableResult
    func slide(_ direction: CatIceDirection) -> Bool {
        guard !isCleared else { return false }
        let result = CatIceRules.slide(state, direction, in: stage)
        lastDirection = direction
        guard !result.isNoOp else {
            bumpCount += 1
            return false
        }
        history.append((state, boxes))
        state = result.state
        if let pushed = result.pushedBox, let index = boxes.firstIndex(of: pushed.from) {
            boxes[index] = pushed.to
        }
        moves += 1
        lastSlide = result
        if isCleared {
            bestStars[stageNumber] = max(bestStars[stageNumber] ?? 0, stars)
        }
        return true
    }

    func undo() {
        guard canUndo, let previous = history.popLast() else { return }
        state = previous.state
        boxes = previous.boxes
        moves -= 1
        lastSlide = nil
    }

    /// このステージを最初から。
    func restart() {
        state = stage.start
        boxes = stage.start.boxes.sorted()
        moves = 0
        history.removeAll()
        lastSlide = nil
        lastDirection = nil
    }

    func startStage(_ number: Int) {
        let clamped = max(1, min(CatIceStageBank.stageCount, number))
        stageNumber = clamped
        stage = CatIceStageBank.stage(clamped)
        restart()
    }
}
