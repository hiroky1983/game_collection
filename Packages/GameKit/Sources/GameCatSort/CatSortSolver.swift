import Foundation

/// 盤が解けるかを確かめる深さ優先探索（#3569）。生成器が「解ける問題だけを出す」ために使う。
///
/// 同じ局面を二度調べないよう、器の並びを正規化した鍵で訪問済みを持つ（入れ替え可能な器は並びを無視する）。
/// 最短手順は求めない（解けることの確認と、テストで手順を再生して本当にクリアできることの確認に使う）。
public enum CatSortSolver {
    public struct Step: Equatable, Sendable {
        public let from: Int
        public let to: Int
    }

    /// 解ければ手順、`nodeLimit` 個の局面を調べても見つからなければ nil。
    public static func solve(_ board: CatSortBoard, rule: CatSortRule, nodeLimit: Int = 200_000) -> [Step]? {
        if CatSortRules.isSolved(board, rule: rule) { return [] }
        var visited: Set<[UInt8]> = [key(board, rule: rule)]
        // 明示的なスタック（局面・その局面での候補手・次に試す候補の位置）。
        var frames: [(board: CatSortBoard, moves: [Step], next: Int)] = [(board, candidateMoves(board, rule: rule), 0)]
        var path: [Step] = []
        var nodes = 0
        while let last = frames.last {
            if last.next >= last.moves.count {
                frames.removeLast()
                if !path.isEmpty { path.removeLast() }
                continue
            }
            let step = last.moves[last.next]
            frames[frames.count - 1].next += 1
            guard case .success(let result) = CatSortRules.move(last.board, from: step.from, to: step.to, rule: rule) else {
                continue
            }
            let next = result.board
            guard visited.insert(key(next, rule: rule)).inserted else { continue }
            nodes += 1
            if nodes > nodeLimit { return nil }
            path.append(step)
            if CatSortRules.isSolved(next, rule: rule) { return path }
            frames.append((next, candidateMoves(next, rule: rule), 0))
        }
        return nil
    }

    /// 試す価値のある手（明らかに無駄な手を落とし、同じ毛色の上に置く手を先に試す）。
    ///
    /// 毛糸玉をかごへ入れる手は、指せるならそれだけを試す（かごには毛糸玉しか入らず、かごは全部の毛糸玉が入る大きさ
    /// なので、入れて損をすることがない）。同じ理由で、かごから出す手は試さない。
    static func candidateMoves(_ board: CatSortBoard, rule: CatSortRule) -> [Step] {
        var onto: [Step] = []
        var intoEmpty: [Step] = []
        for from in board.stacks.indices where !board.isBasket(from) {
            let source = board.stacks[from]
            guard let top = source.last, !board.isComplete(from) else { continue }
            if top == .yarn, let basket = board.stacks.indices.first(where: {
                board.isBasket($0) && board.stacks[$0].count < board.capacity($0)
            }) {
                return [Step(from: from, to: basket)]
            }
            // 同じ毛色の液体の猫だけの器か（箱入り・毛糸玉は 1 個ずつしか動かず、器ごと移せないので含めない）。
            let isUniform = source.allSatisfy { $0 == top } && top.isLiquid
            var triedEmptyCapacities: Set<Int> = []
            for to in board.stacks.indices where to != from && !board.isBasket(to) {
                let target = board.stacks[to]
                guard target.count < board.capacity(to) else { continue }
                if let targetTop = target.last {
                    if top.stacks(on: targetTop) { onto.append(Step(from: from, to: to)) }
                    continue
                }
                // 空の器（同じ大きさどうしは入れ替え可能）: 大きさごとに 1 つ試せば十分。
                guard triedEmptyCapacities.insert(board.capacity(to)).inserted else { continue }
                // 同じ物だけの器を同じ大きさの空の器へ移すのは無駄（大きさが違えば、ちょうど満杯にできることがある）。
                if isUniform, board.capacity(to) == board.capacity(from) { continue }
                intoEmpty.append(Step(from: from, to: to))
            }
        }
        return onto + intoEmpty
    }

    /// 訪問済みの判定に使う鍵。ふつうの器は（大きさ, 中身）で並べ替えて並びの違いを同じ局面とみなし、かごは後ろに並べる
    /// （大きさの違う器は入れ替えられないので、大きさも鍵に入れる）。
    static func key(_ board: CatSortBoard, rule: CatSortRule) -> [UInt8] {
        func code(_ item: CatSortItem) -> UInt8 {
            switch item {
            case .cat(let coat): UInt8(coat.rawValue)
            case .boxed(let coat): 16 + UInt8(coat.rawValue)
            case .yarn: 32
            }
        }
        let separator: UInt8 = 255
        let pots = board.stacks.indices.filter { !board.isBasket($0) }
            .map { [200 + UInt8(min(50, board.capacity($0)))] + board.stacks[$0].map(code) }
            .sorted { $0.lexicographicallyPrecedes($1) }
        let baskets = board.stacks.indices.filter { board.isBasket($0) }.map { board.stacks[$0].map(code) }
        var out: [UInt8] = []
        for stack in pots + [[254]] + baskets {
            out.append(contentsOf: stack)
            out.append(separator)
        }
        return out
    }
}
