import Foundation

/// ねこの仕分けパズル（#3569・企画倉庫のモック）のエンジン。
///
/// 器（スタック）に柄つきの猫が積まれていて、動かせるのは一番上の同じ柄の連続だけ。
/// 遊び方は「ねこは液体」（4 案から残した 1 つ）。
/// ここは純粋ロジック（SwiftUI を持ち込まない）で、生成器・ソルバー・Model が同じ規則を使う。

/// 猫の柄。色だけでなく**柄の形**でも見分けられるように描く（`CatSortCatFace`）。
public enum CatCoat: Int, CaseIterable, Hashable, Sendable {
    /// ハチワレ（灰と白）。
    case hachiware
    /// 三毛。
    case mike
    /// 黒。
    case kuro
    /// 茶トラ。
    case chatora
    /// 白。
    case shiro
    /// サバトラ。
    case sabatora
}

/// 遊び方（4 案から残した 1 つ。ハブのカード 1 枚）。
public enum CatSortRule: String, CaseIterable, Hashable, Sendable {
    /// ねこは液体: 上にある同じ柄の連続を、入るだけまとめて注ぐ。
    case liquid
}

/// 盤面。`stacks[i]` は下から上（最後尾）の順。
public struct CatSortBoard: Hashable, Sendable {
    public var stacks: [[CatCoat]]
    /// 1 つの器に入る猫の数。
    public let capacity: Int

    public init(stacks: [[CatCoat]], capacity: Int) {
        self.stacks = stacks
        self.capacity = capacity
    }

    /// 同じ柄で満杯か。
    public func isComplete(_ index: Int) -> Bool {
        let stack = stacks[index]
        guard stack.count == capacity, let first = stack.first else { return false }
        return stack.allSatisfy { $0 == first }
    }

    /// 一番上から続く同じ柄の数。
    public func topRunLength(_ index: Int) -> Int {
        let stack = stacks[index]
        guard let top = stack.last else { return 0 }
        var count = 0
        for coat in stack.reversed() {
            guard coat == top else { break }
            count += 1
        }
        return count
    }
}

/// 動かせない理由（揺らして断るときの文言を選ぶ）。
public enum CatSortRejection: Error, Equatable, Sendable {
    /// 選んだ器に猫がいない。
    case emptySource
    /// 移動先がいっぱい。
    case full
    /// 移動先の一番上が違う柄。
    case mismatch
}

/// 1 手の結果。
public struct CatSortMoveResult: Equatable, Sendable {
    /// 手を指したあとの盤。
    public let board: CatSortBoard
    /// 動いた猫の数（2 匹以上のこともある）。
    public let count: Int
    /// この手で同じ柄にそろった器（演出用）。
    public let completedStack: Int?
}

public enum CatSortRules {
    /// `from` の一番上の同じ柄の連続を、入るだけ `to` へ注ぐ。動かせなければ理由を返す。
    public static func move(_ board: CatSortBoard, from: Int, to: Int, rule: CatSortRule)
        -> Result<CatSortMoveResult, CatSortRejection> {
        guard let top = board.stacks[from].last else { return .failure(.emptySource) }
        let target = board.stacks[to]
        guard target.count < board.capacity else { return .failure(.full) }
        if let targetTop = target.last {
            guard targetTop == top else { return .failure(.mismatch) }
        }

        let count = min(board.topRunLength(from), board.capacity - target.count)
        var next = board
        next.stacks[from].removeLast(count)
        next.stacks[to].append(contentsOf: Array(repeating: top, count: count))
        return .success(CatSortMoveResult(board: next, count: count, completedStack: next.isComplete(to) ? to : nil))
    }

    /// クリアしたか。
    public static func isSolved(_ board: CatSortBoard, rule: CatSortRule) -> Bool {
        board.stacks.indices.allSatisfy { board.stacks[$0].isEmpty || board.isComplete($0) }
    }
}
