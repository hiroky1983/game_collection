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

    /// 試す価値のある手（明らかに無駄な手を落とし、同じ柄の上に置く手を先に試す）。
    static func candidateMoves(_ board: CatSortBoard, rule: CatSortRule) -> [Step] {
        var onto: [Step] = []
        var intoEmpty: [Step] = []
        for from in board.stacks.indices {
            let source = board.stacks[from]
            guard let top = source.last, !board.isComplete(from) else { continue }
            // 迷子の子猫: 母猫の上から同じ柄だけが続く寝床は、もう動かす必要が無い。
            if rule == .mother, let mother = board.mothers[from], source.allSatisfy({ $0 == mother }) { continue }
            let isUniform = source.allSatisfy { $0 == top }
            var triedEmptyCushion = false
            for to in board.stacks.indices where to != from {
                let target = board.stacks[to]
                guard target.count < board.capacity else { continue }
                if let targetTop = target.last {
                    if targetTop == top { onto.append(Step(from: from, to: to)) }
                    continue
                }
                if rule == .mother, let mother = board.mothers[to] {
                    if mother == top { onto.append(Step(from: from, to: to)) }
                    continue
                }
                // 空の器（入れ替え可能）: 1 つ試せば十分。同じ柄だけの器を空の器へ移すのは無駄。
                if triedEmptyCushion { continue }
                triedEmptyCushion = true
                let sourceIsMovableUniform = isUniform && (rule != .mother || board.mothers[from] == nil)
                if sourceIsMovableUniform { continue }
                intoEmpty.append(Step(from: from, to: to))
            }
        }
        return onto + intoEmpty
    }

    /// 訪問済みの判定に使う鍵。入れ替え可能な器は中身で並べ替えて、並びの違いを同じ局面とみなす。
    static func key(_ board: CatSortBoard, rule: CatSortRule) -> [UInt8] {
        func encode(_ stack: [CatCoat]) -> [UInt8] { stack.map { UInt8($0.rawValue) } }
        let separator: UInt8 = 255
        var fixed: [[UInt8]] = []
        var free: [[UInt8]] = []
        for index in board.stacks.indices {
            if rule.stacksAreInterchangeable || board.mothers[index] == nil {
                free.append(encode(board.stacks[index]))
            } else {
                fixed.append(encode(board.stacks[index]))
            }
        }
        free.sort { $0.lexicographicallyPrecedes($1) }
        var out: [UInt8] = []
        for stack in fixed + [[]] + free {
            out.append(contentsOf: stack)
            out.append(separator)
        }
        return out
    }
}
