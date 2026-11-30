import Foundation

/// 幅優先探索（BFS）で最短手数と、その手順を求める。状態は猫と段ボールの位置。
/// 盤は 9×9 以下・段ボール 2 個までなので、全部の状態を調べても一瞬で終わる。
enum CatIceSolver {
    struct Solution: Sendable {
        let moves: [CatIceDirection]
        /// 調べた状態の数（テストで探索が空振りしていないかを見る）。
        let explored: Int
    }

    /// 解けなければ nil。何も変わらない手は数えない。
    static func solve(_ stage: CatIceStage, from start: CatIceState? = nil) -> Solution? {
        let origin = start ?? stage.start
        if CatIceRules.isCleared(origin, in: stage) { return Solution(moves: [], explored: 1) }
        var parent: [CatIceState: (CatIceState, CatIceDirection)] = [:]
        var visited: Set<CatIceState> = [origin]
        var queue: [CatIceState] = [origin]
        var head = 0
        while head < queue.count {
            let state = queue[head]
            head += 1
            for direction in CatIceDirection.allCases {
                let slide = CatIceRules.slide(state, direction, in: stage)
                guard !slide.isNoOp, visited.insert(slide.state).inserted else { continue }
                parent[slide.state] = (state, direction)
                if CatIceRules.isCleared(slide.state, in: stage) {
                    var path: [CatIceDirection] = []
                    var cursor = slide.state
                    while let (prev, dir) = parent[cursor] {
                        path.append(dir)
                        cursor = prev
                    }
                    return Solution(moves: path.reversed(), explored: visited.count)
                }
                queue.append(slide.state)
            }
        }
        return nil
    }
}
