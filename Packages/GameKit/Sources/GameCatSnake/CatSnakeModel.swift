import Foundation
import Observation

/// のびーるねこ（企画倉庫のモック）の進行。
///
/// 1 スワイプ（または矢印ボタン）で頭が 1 マス進む。進めない向きは `bump` を立てて揺らす（盤は変えない）。
/// 元に戻す・やり直し・ステージの切り替えを持つ。広告・解析の送信・中断データの保存は持たない（モック）。
@MainActor
@Observable
final class CatSnakeModel {
    private(set) var stage: Int
    private(set) var room: CatSnakeStage
    private(set) var state: CatSnakeState
    private(set) var moves = 0
    /// 直前の手の前の胴（進むアニメーションの出発点）。元に戻す・やり直しでは今の胴と同じにして動かさない。
    private(set) var previousBody: [Int]
    /// 進んだ回数（アニメーションの合図）。元に戻す・やり直しでは増やさない。
    private(set) var stepCount = 0
    /// 直前の手で食べたおやつ。
    private(set) var lastAte: CatSnakeTreat?
    /// 進めなかった理由。`bumpCount` が変わるたびに揺らす（同じ理由が続いても揺れるように）。
    private(set) var bump: CatSnakeBump?
    private(set) var bumpCount = 0

    private var history: [CatSnakeState] = []

    /// `room` はテストで決まった部屋から始めるときだけ渡す（ふだんはステージの盤）。
    init(stage: Int = 1, room: CatSnakeStage? = nil) {
        let clamped = max(1, min(CatSnakeStageBank.stageCount, stage))
        let room = room ?? CatSnakeStageBank.stage(clamped)
        self.stage = clamped
        self.room = room
        self.state = room.initialState
        self.previousBody = room.body
    }

    var isSolved: Bool { CatSnakeRules.isCleared(state) }
    /// どこへも進めない（元に戻すかやり直しを促す）。
    var isStuck: Bool { CatSnakeRules.isStuck(state, in: room) }
    var canUndo: Bool { !history.isEmpty && !isSolved }
    var hasProgressToLose: Bool { moves > 0 && !isSolved }
    var hasNextStage: Bool { stage < CatSnakeStageBank.stageCount }
    var treatsLeft: Int { state.treats.count }
    var legalMoves: [CatSnakeDirection] { CatSnakeRules.legalMoves(state, in: room) }

    // MARK: - 操作

    func move(_ direction: CatSnakeDirection) {
        guard !isSolved else { return }
        switch CatSnakeRules.move(state, direction, in: room) {
        case .failure(let reason):
            bump = reason
            bumpCount += 1
        case .success(let next):
            history.append(state)
            lastAte = state.treats[next.head]
            previousBody = state.body
            state = next
            moves += 1
            stepCount += 1
            bump = nil
        }
    }

    func undo() {
        guard canUndo, let last = history.popLast() else { return }
        state = last
        previousBody = last.body
        moves -= 1
        lastAte = nil
        bump = nil
    }

    /// このステージを最初から。
    func restart() {
        history.removeAll()
        state = room.initialState
        previousBody = room.body
        moves = 0
        lastAte = nil
        bump = nil
    }

    func startStage(_ newStage: Int) {
        stage = max(1, min(CatSnakeStageBank.stageCount, newStage))
        room = CatSnakeStageBank.stage(stage)
        restart()
    }
}
