import Foundation
import CoreEngine

/// ステージの大きさ（柄の数・器の定員・空きの器の数）。
public struct CatSortStageSpec: Equatable, Sendable {
    /// 柄の数（= 猫で埋まった器の数。迷子の子猫では寝床 = 母猫の数）。
    public let coats: Int
    /// 1 つの器に入る猫の数（迷子の子猫では母猫を数えない子猫の数）。
    public let capacity: Int
    /// 最初から空いている器の数（迷子の子猫では空き座布団の数）。
    public let empties: Int

    public var stackCount: Int { coats + empties }
}

/// 生成した問題。
public struct CatSortPuzzle: Equatable, Sendable {
    public let stage: Int
    public let seed: UInt64
    public let board: CatSortBoard
    /// ソルバーが見つけた手順（解けることの裏付け。最短とは限らない）。
    public let solution: [CatSortSolver.Step]
}

/// 運の要素のない問題の自動生成（#3569）。猫を種つきの乱数で配り、ソルバーで解けると確かめたものだけを出す。
/// 同じ遊び方・同じステージなら毎回同じ問題になる（種は遊び方とステージから決まる）。
public enum CatSortGenerator {
    public static let stageCount = 10

    /// ステージが進むほど柄（= 器）が増え、器も深くなる。
    public static func spec(rule: CatSortRule, stage: Int) -> CatSortStageSpec {
        let index = max(1, min(stageCount, stage)) - 1
        let coats = [3, 3, 4, 4, 4, 5, 5, 6, 6, 6][index]
        let capacity = [3, 4, 3, 4, 4, 4, 4, 4, 4, 4][index]
        let empties: Int
        switch rule {
        // 行列は満員の列が消えて空き列が戻ってくるので、中盤からは空き列 1 本でも回る。
        case .queue: empties = index < 4 ? 2 : 1
        case .liquid, .mother, .dango: empties = 2
        }
        return CatSortStageSpec(coats: coats, capacity: capacity, empties: empties)
    }

    /// 遊び方ごとの種の基点（遊び方が違えば同じステージでも別の問題）。
    static func baseSeed(_ rule: CatSortRule) -> UInt64 {
        switch rule {
        case .liquid: 0x4C49_5155_4944_0001
        case .queue: 0x5155_4555_4500_0002
        case .mother: 0x4D4F_5448_4552_0003
        case .dango: 0x4441_4E47_4F00_0004
        }
    }

    /// そのステージの問題。`attemptLimit` 回配り直しても解ける盤が出なければ、空きの器を 1 つ足して作り直す。
    public static func puzzle(rule: CatSortRule, stage: Int, attemptLimit: Int = 200,
                              nodeLimit: Int = 60_000) -> CatSortPuzzle {
        var spec = spec(rule: rule, stage: stage)
        while true {
            for attempt in 0..<attemptLimit {
                let seed = baseSeed(rule) &+ UInt64(stage) &* 10_007 &+ UInt64(attempt) &* SplitMix64.goldenGamma
                var rng = SplitMix64(seed: seed)
                let board = deal(rule: rule, spec: spec, rng: &rng)
                guard isFairStart(board, rule: rule),
                      let solution = CatSortSolver.solve(board, rule: rule, nodeLimit: nodeLimit),
                      solution.count >= spec.coats else { continue }
                return CatSortPuzzle(stage: stage, seed: seed, board: board, solution: solution)
            }
            spec = CatSortStageSpec(coats: spec.coats, capacity: spec.capacity, empties: spec.empties + 1)
        }
    }

    /// 猫を配る。各柄ちょうど定員ぶんの猫を混ぜ、先頭の `coats` 個の器を満杯にする（残りは空き）。
    static func deal(rule: CatSortRule, spec: CatSortStageSpec, rng: inout SplitMix64) -> CatSortBoard {
        let coats = Array(CatCoat.allCases.prefix(spec.coats))
        var cats = coats.flatMap { Array(repeating: $0, count: spec.capacity) }
        cats.shuffle(using: &rng)
        var stacks: [[CatCoat]] = (0..<spec.coats).map { index in
            Array(cats[(index * spec.capacity)..<((index + 1) * spec.capacity)])
        }
        stacks += Array(repeating: [], count: spec.empties)
        var mothers: [CatCoat?]? = nil
        if rule == .mother {
            // 母猫の並びも混ぜる（左から同じ柄順にならないように）。空き座布団は右端。
            mothers = coats.shuffled(using: &rng).map { Optional($0) } + Array(repeating: nil, count: spec.empties)
        }
        return CatSortBoard(stacks: stacks, mothers: mothers, capacity: spec.capacity)
    }

    /// 最初からそろっている器が無いこと（そろった器は行列なら即消え、こたつなら即固定で、遊ぶ前に片付いてしまう）。
    static func isFairStart(_ board: CatSortBoard, rule: CatSortRule) -> Bool {
        guard !CatSortRules.isSolved(board, rule: rule) else { return false }
        return board.stacks.indices.allSatisfy { index in
            guard !board.stacks[index].isEmpty else { return true }
            return !board.isComplete(index) && board.topRunLength(index) < board.capacity
        }
    }
}
