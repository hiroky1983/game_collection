import Foundation
import CoreEngine

/// ステージにある仕掛け（ステージが進むと 1 種ずつ増える。初登場のステージで 1 行の説明を出す）。
public enum CatSortGimmick: CaseIterable, Hashable, Sendable {
    /// 大きさの違う器（型 B・型 C）。
    case sizes
    /// 毛糸玉（とそれだけが入るかご）。
    case yarn
    /// 箱入り猫。
    case boxed
}

/// 器の大きさの組み方。
public enum CatSortStageKind: Equatable, Sendable {
    /// 全部 4 匹の器。
    case standard
    /// 型 C: 空きの器のうち 1 つだけ大きさが違う（洗濯かご 5 なら切り札、土鍋 3 なら狭い逃げ場）。
    case odd(Int)
    /// 型 B: 毛色ごとに匹数が違い、その数ちょうどの器がある（匹数の多い順。空きの器は 4）。
    case mixed([Int])
}

/// ステージの大きさ（毛色の数・器の組み方・空きの器の数・仕掛けの数）。
public struct CatSortStageSpec: Equatable, Sendable {
    /// ふつうの器の大きさ。
    public static let baseCapacity = 4
    /// 1 枚の盤に置く器の上限（棚 2 段 × 4。実機サイズで猫 1 匹の幅 40pt 以上を保つ上限）。
    public static let maxStacks = 8

    /// 毛色の数（型 B では `kind` の匹数の数）。
    public let coats: Int
    /// 最初から空いている器の数。
    public var empties: Int
    /// 毛糸玉の数（1 個以上ならかごを 1 つ置く。4 個まで）。
    public var yarn: Int = 0
    /// 箱入り猫の数（全体の数）。
    public var boxed: Int = 0
    public var kind: CatSortStageKind = .standard

    public init(coats: Int, empties: Int, yarn: Int = 0, boxed: Int = 0, kind: CatSortStageKind = .standard) {
        if case .mixed(let counts) = kind { self.coats = counts.count } else { self.coats = coats }
        self.empties = empties
        self.yarn = yarn
        self.boxed = boxed
        self.kind = kind
    }

    /// 型 B の盤（毛色ごとの匹数）。
    public static func mixed(_ counts: [Int], empties: Int) -> CatSortStageSpec {
        CatSortStageSpec(coats: counts.count, empties: empties, kind: .mixed(counts))
    }

    /// 毛色ごとの匹数（`CatCoat` の並び順）。
    public var counts: [Int] {
        if case .mixed(let counts) = kind { return counts }
        return Array(repeating: Self.baseCapacity, count: coats)
    }

    /// 最初に物が入っている器の大きさ（型 B は毛色の匹数と同じ大きさの器。毛糸玉のぶん、器が 1 つ多いことがある）。
    public var filledCapacities: [Int] {
        if case .mixed(let counts) = kind { return counts }
        let items = coats * Self.baseCapacity + yarn
        return Array(repeating: Self.baseCapacity, count: (items + Self.baseCapacity - 1) / Self.baseCapacity)
    }

    /// 最初から空いている器の大きさ（型 C は最後の 1 つだけ大きさが違う）。
    public var emptyCapacities: [Int] {
        var out = Array(repeating: Self.baseCapacity, count: empties)
        if case .odd(let capacity) = kind, !out.isEmpty { out[out.count - 1] = capacity }
        return out
    }

    public var stackCount: Int { filledCapacities.count + empties + (yarn > 0 ? 1 : 0) }

    public var gimmicks: Set<CatSortGimmick> {
        var out: Set<CatSortGimmick> = []
        if kind != .standard { out.insert(.sizes) }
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
    /// 山場のステージ（大きい盤・空き 1）と、ひと息つく谷のステージ（毛糸玉）。
    static let peaks: Set<Int> = [6, 10, 14, 17, 20]
    static let valleys: Set<Int> = [7, 11, 15, 18]

    /// ステージの表（20 面）。基本は 1 器 4 匹。型 B（毛色ごとに匹数が違う）・型 C（空きの 1 つだけ大きさが違う）を
    /// 数面ずつ混ぜる。毛糸玉は谷、箱入り猫は空き 1 の山に置く。5 色目（6 面）から首輪の目印が出る。
    static let table: [CatSortStageSpec] = [
        CatSortStageSpec(coats: 3, empties: 2),                         // 1
        CatSortStageSpec(coats: 4, empties: 2),                         // 2
        CatSortStageSpec(coats: 4, empties: 2),                         // 3
        .mixed([5, 4, 3], empties: 2),                                  // 4 型 B（大きさの違う器が初登場）
        CatSortStageSpec(coats: 4, empties: 2, kind: .odd(5)),          // 5 型 C（切り札の洗濯かご）
        CatSortStageSpec(coats: 5, empties: 2),                         // 6 山
        CatSortStageSpec(coats: 3, empties: 2, yarn: 2),                // 7 谷（毛糸玉が初登場）
        .mixed([6, 5, 4, 3], empties: 2),                               // 8 型 B（紙袋）
        CatSortStageSpec(coats: 5, empties: 2, kind: .odd(5)),          // 9 型 C
        CatSortStageSpec(coats: 5, empties: 1, boxed: 2),               // 10 山（箱入り猫が初登場・空き 1）
        CatSortStageSpec(coats: 4, empties: 2, yarn: 2),                // 11 谷
        .mixed([6, 5, 4, 3, 2], empties: 2),                            // 12 型 B（茶碗）
        CatSortStageSpec(coats: 5, empties: 2),                         // 13
        .mixed([6, 5, 4, 4, 3, 2], empties: 2),                         // 14 山 型 B
        CatSortStageSpec(coats: 4, empties: 2, yarn: 3),                // 15 谷
        CatSortStageSpec(coats: 6, empties: 2, kind: .odd(3)),          // 16 型 C（狭い土鍋）
        CatSortStageSpec(coats: 6, empties: 1, boxed: 3),               // 17 山（空き 1）
        CatSortStageSpec(coats: 4, empties: 2, yarn: 4),                // 18 谷
        .mixed([5, 5, 4, 4, 3, 3], empties: 2),                         // 19 型 B
        CatSortStageSpec(coats: 6, empties: 1, boxed: 3, kind: .odd(5)), // 20 山（空きは切り札の洗濯かご 1 つ）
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

    /// 配る。毛色ごとに表の匹数の猫（うち `boxed` 匹を箱入りに）と毛糸玉を混ぜ、物の入る器へ先頭から大きさまで詰める
    /// （毛糸玉のある盤では最後の器が満杯でないことがある）。そのあとに空きの器、毛糸玉があれば最後にかご（4 個入る）。
    /// 型 B の器は匹数の多い順に並べ、背の高い器を上の段にまとめる（段の高さが低い器に引きずられないように）。
    static func deal(rule: CatSortRule, spec: CatSortStageSpec, rng: inout SplitMix64) -> CatSortBoard {
        let coats = Array(CatCoat.allCases.prefix(spec.coats))
        var cats = zip(coats, spec.counts).flatMap { coat, count in Array(repeating: coat, count: count) }
        cats.shuffle(using: &rng)
        var items = cats.enumerated().map { index, coat in
            index < spec.boxed ? CatSortItem.boxed(coat) : .cat(coat)
        }
        items += Array(repeating: .yarn, count: spec.yarn)
        items.shuffle(using: &rng)
        var stacks: [[CatSortItem]] = []
        var capacities: [Int] = []
        var start = 0
        for capacity in spec.filledCapacities {
            stacks.append(Array(items[start..<min(items.count, start + capacity)]))
            capacities.append(capacity)
            start += capacity
        }
        stacks += Array(repeating: [], count: spec.empties)
        capacities += spec.emptyCapacities
        var vessels = Array(repeating: CatSortVessel.pot, count: stacks.count)
        if spec.yarn > 0 {
            stacks.append([])
            capacities.append(CatSortStageSpec.baseCapacity)
            vessels.append(.basket)
        }
        return CatSortBoard(stacks: stacks, capacities: capacities, vessels: vessels)
    }

    /// 最初からそろっている器が無いこと（遊ぶ前に片付いてしまわないように）。
    static func isFairStart(_ board: CatSortBoard, rule: CatSortRule) -> Bool {
        guard !CatSortRules.isSolved(board, rule: rule) else { return false }
        return board.stacks.indices.allSatisfy { index in
            guard !board.stacks[index].isEmpty else { return true }
            return !board.isComplete(index) && board.topRunLength(index) < board.capacity(index)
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
