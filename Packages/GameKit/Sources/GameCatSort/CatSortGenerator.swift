import Foundation
import CoreEngine

/// 液体ではない仕掛け（ステージが進むと 1 種ずつ増える）。
public enum CatSortGimmick: CaseIterable, Hashable, Sendable {
    /// 毛糸玉（とそれだけが入るかご）。
    case yarn
    /// 箱入り猫。
    case boxed
}

/// ステージの大きさ（毛色の数・器の定員・空きの器の数・仕掛けの数）。
public struct CatSortStageSpec: Equatable, Sendable {
    /// 毛色の数（= 最後にそろう器の数）。
    public let coats: Int
    /// 1 つの器に入る数。
    public let capacity: Int
    /// 最初から空いている器の数。
    public var empties: Int
    /// 毛糸玉の数（1 個以上ならかごを 1 つ置く。定員以下）。
    public var yarn: Int = 0
    /// 箱入り猫の数（毛色ごとの猫のうち何匹を箱に入れるか。全体の数）。
    public var boxed: Int = 0

    /// 最初に物が入っている器の数（毛糸玉のぶん、猫の器より 1 つ多いことがある）。
    public var filledStacks: Int { (coats * capacity + yarn + capacity - 1) / capacity }
    public var stackCount: Int { filledStacks + empties + (yarn > 0 ? 1 : 0) }

    public var gimmicks: Set<CatSortGimmick> {
        var out: Set<CatSortGimmick> = []
        if yarn > 0 { out.insert(.yarn) }
        if boxed > 0 { out.insert(.boxed) }
        return out
    }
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
    /// ステージの表（序盤 5 つは液体だけ。6 で毛糸玉、9 で箱入り猫が初めて出て、13 から両方が混ざる）。
    static let table: [CatSortStageSpec] = [
        CatSortStageSpec(coats: 3, capacity: 3, empties: 2),
        CatSortStageSpec(coats: 3, capacity: 4, empties: 2),
        CatSortStageSpec(coats: 4, capacity: 3, empties: 2),
        CatSortStageSpec(coats: 4, capacity: 4, empties: 2),
        CatSortStageSpec(coats: 4, capacity: 4, empties: 2),
        CatSortStageSpec(coats: 4, capacity: 4, empties: 2, yarn: 2),
        CatSortStageSpec(coats: 4, capacity: 4, empties: 2, yarn: 3),
        CatSortStageSpec(coats: 5, capacity: 4, empties: 2, yarn: 3),
        CatSortStageSpec(coats: 5, capacity: 4, empties: 2, boxed: 2),
        CatSortStageSpec(coats: 5, capacity: 4, empties: 2, boxed: 3),
        CatSortStageSpec(coats: 5, capacity: 4, empties: 2, boxed: 4),
        CatSortStageSpec(coats: 5, capacity: 4, empties: 2, yarn: 2, boxed: 2),
        CatSortStageSpec(coats: 5, capacity: 4, empties: 2, yarn: 3, boxed: 3),
        CatSortStageSpec(coats: 6, capacity: 4, empties: 2),
        CatSortStageSpec(coats: 6, capacity: 4, empties: 2, yarn: 3),
        CatSortStageSpec(coats: 6, capacity: 4, empties: 2, boxed: 4),
        CatSortStageSpec(coats: 6, capacity: 4, empties: 2, yarn: 3, boxed: 3),
        CatSortStageSpec(coats: 6, capacity: 4, empties: 2, yarn: 4, boxed: 4),
    ]

    public static var stageCount: Int { table.count }

    public static func spec(rule: CatSortRule, stage: Int) -> CatSortStageSpec {
        table[max(1, min(stageCount, stage)) - 1]
    }

    /// そのステージで初めて出る仕掛け（初登場のステージで 1 行の説明を出す）。
    public static func introducedGimmick(rule: CatSortRule, stage: Int) -> CatSortGimmick? {
        let now = spec(rule: rule, stage: stage).gimmicks
        let before = (1..<max(1, stage)).reduce(into: Set<CatSortGimmick>()) { $0.formUnion(spec(rule: rule, stage: $1).gimmicks) }
        return CatSortGimmick.allCases.first { now.contains($0) && !before.contains($0) }
    }

    /// 遊び方ごとの種の基点（遊び方が違えば同じステージでも別の問題）。
    static func baseSeed(_ rule: CatSortRule) -> UInt64 {
        switch rule {
        case .liquid: 0x4C49_5155_4944_0001
        }
    }

    /// そのステージの問題。`attemptLimit` 回配り直しても解ける盤が出なければ、空きの器を 1 つ足して作り直す。
    /// 既定の上限で作った問題は覚えておき、2 回目からは作り直さない（中身は種で決まるので同じ）。
    public static func puzzle(rule: CatSortRule, stage: Int, attemptLimit: Int = 200,
                              nodeLimit: Int = 60_000) -> CatSortPuzzle {
        let usesDefaults = attemptLimit == 200 && nodeLimit == 60_000
        let cacheKey = "\(rule.rawValue)#\(stage)"
        if usesDefaults, let cached = cache.value(cacheKey) { return cached }
        let made = make(rule: rule, stage: stage, attemptLimit: attemptLimit, nodeLimit: nodeLimit)
        if usesDefaults { cache.store(made, for: cacheKey) }
        return made
    }

    private static func make(rule: CatSortRule, stage: Int, attemptLimit: Int, nodeLimit: Int) -> CatSortPuzzle {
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
            spec.empties += 1
        }
    }

    /// 配る。各毛色ちょうど定員ぶんの猫（うち `boxed` 匹を箱入りに）と毛糸玉を混ぜ、先頭の器から定員まで詰める
    /// （最後の器は満杯でないことがある）。そのあとに空きの器、毛糸玉があれば最後にかご。
    static func deal(rule: CatSortRule, spec: CatSortStageSpec, rng: inout SplitMix64) -> CatSortBoard {
        let coats = Array(CatCoat.allCases.prefix(spec.coats))
        var cats = coats.flatMap { Array(repeating: $0, count: spec.capacity) }
        cats.shuffle(using: &rng)
        var items = cats.enumerated().map { index, coat in
            index < spec.boxed ? CatSortItem.boxed(coat) : .cat(coat)
        }
        items += Array(repeating: .yarn, count: spec.yarn)
        items.shuffle(using: &rng)
        var stacks: [[CatSortItem]] = stride(from: 0, to: items.count, by: spec.capacity).map { start in
            Array(items[start..<min(items.count, start + spec.capacity)])
        }
        stacks += Array(repeating: [], count: spec.empties)
        var vessels = Array(repeating: CatSortVessel.pot, count: stacks.count)
        if spec.yarn > 0 {
            stacks.append([])
            vessels.append(.basket)
        }
        return CatSortBoard(stacks: stacks, capacity: spec.capacity, vessels: vessels)
    }

    /// 最初からそろっている器が無いこと（遊ぶ前に片付いてしまわないように）。
    static func isFairStart(_ board: CatSortBoard, rule: CatSortRule) -> Bool {
        guard !CatSortRules.isSolved(board, rule: rule) else { return false }
        return board.stacks.indices.allSatisfy { index in
            guard !board.stacks[index].isEmpty else { return true }
            return !board.isComplete(index) && board.topRunLength(index) < board.capacity
        }
    }

    private static let cache = PuzzleCache()
}

/// 作った問題の置き場（テストが並列に引いても壊れないよう鍵をかける）。
private final class PuzzleCache: @unchecked Sendable {
    private let lock = NSLock()
    private var puzzles: [String: CatSortPuzzle] = [:]

    func value(_ key: String) -> CatSortPuzzle? {
        lock.lock(); defer { lock.unlock() }
        return puzzles[key]
    }

    func store(_ puzzle: CatSortPuzzle, for key: String) {
        lock.lock(); defer { lock.unlock() }
        puzzles[key] = puzzle
    }
}
