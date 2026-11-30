import Foundation

/// ねこの仕分けパズル（#3569・企画倉庫のモック）の共通エンジン。
///
/// 器（スタック）に柄つきの猫が積まれていて、動かせるのは一番上（行列では最後尾）だけ。
/// 4 つの遊び方（`CatSortRule`）は、何匹まとめて動くか・どこに置けるか・そろった器がどうなるかの差分だけを持つ。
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

/// 4 つの遊び方（それぞれハブのカード 1 枚）。
public enum CatSortRule: String, CaseIterable, Hashable, Sendable {
    /// ねこは液体: 上にある同じ柄の連続を、入るだけまとめて注ぐ。
    case liquid
    /// ごはん待ちの行列: 最後尾の 1 匹だけ動く。同じ柄で満員の列はごはんをもらって消える。
    case queue
    /// 迷子の子猫: 寝床の一番下に動かない母猫。子猫は同じ柄の上か、空き座布団へ。
    case mother
    /// ねこ団子: こたつに 1 匹ずつ出入り。同じ柄で満杯のこたつは丸くなって固定。
    case dango

    /// 器どうしが入れ替え可能か（ソルバーの重複判定で並びを無視してよいか）。
    /// 迷子の子猫は寝床ごとに母猫が違うので、入れ替えられるのは空き座布団だけ。
    var stacksAreInterchangeable: Bool { self != .mother }
}

/// 盤面。`stacks[i]` は下（行列では先頭）から上（最後尾）の順。
public struct CatSortBoard: Hashable, Sendable {
    public var stacks: [[CatCoat]]
    /// 迷子の子猫の母猫（寝床ごと）。nil は空き座布団。他の遊び方では全部 nil。
    public var mothers: [CatCoat?]
    /// 1 つの器に入る猫の数（母猫は数えない）。
    public let capacity: Int

    public init(stacks: [[CatCoat]], mothers: [CatCoat?]? = nil, capacity: Int) {
        self.stacks = stacks
        self.mothers = mothers ?? Array(repeating: nil, count: stacks.count)
        self.capacity = capacity
    }

    /// 同じ柄で満杯か（母猫がいるなら母猫と同じ柄であること）。
    public func isComplete(_ index: Int) -> Bool {
        let stack = stacks[index]
        guard stack.count == capacity, let first = stack.first else { return false }
        if let mother = mothers[index], mother != first { return false }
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
    /// 母猫は動かない（子猫のいない寝床を選んだ）。
    case motherStays
    /// そろって固定されたこたつ。
    case locked
    /// 移動先がいっぱい。
    case full
    /// 移動先の一番上が違う柄。
    case mismatch
}

/// 1 手の結果。
public struct CatSortMoveResult: Equatable, Sendable {
    /// 手を指したあとの盤（行列が消えたあとまで反映済み）。
    public let board: CatSortBoard
    /// 動いた猫の数（ねこは液体では 2 匹以上のこともある）。
    public let count: Int
    /// ごはんをもらって消えた列（ごはん待ちの行列だけ）。
    public let clearedStack: Int?
    /// この手で同じ柄にそろった器（液体・こたつ・寝床の演出用）。
    public let completedStack: Int?
}

public enum CatSortRules {
    /// `from` の一番上を `to` へ動かす。動かせなければ理由を返す。
    public static func move(_ board: CatSortBoard, from: Int, to: Int, rule: CatSortRule)
        -> Result<CatSortMoveResult, CatSortRejection> {
        let source = board.stacks[from]
        guard let top = source.last else {
            return .failure(rule == .mother && board.mothers[from] != nil ? .motherStays : .emptySource)
        }
        if rule == .dango && board.isComplete(from) { return .failure(.locked) }
        let target = board.stacks[to]
        guard target.count < board.capacity else { return .failure(.full) }
        if let targetTop = target.last {
            guard targetTop == top else { return .failure(.mismatch) }
        } else if rule == .mother, let mother = board.mothers[to], mother != top {
            // 子猫のいない寝床は、母猫と同じ柄の子猫だけ受け入れる。
            return .failure(.mismatch)
        }

        let count = rule == .liquid ? min(board.topRunLength(from), board.capacity - target.count) : 1
        var next = board
        next.stacks[from].removeLast(count)
        next.stacks[to].append(contentsOf: Array(repeating: top, count: count))

        var cleared: Int?
        var completed: Int?
        if next.isComplete(to) {
            if rule == .queue {
                next.stacks[to].removeAll()
                cleared = to
            } else if rule != .mother || next.mothers[to] != nil {
                // 空き座布団がそろっても「完成」とは言わない（座布団は最後に空にする場所）。
                completed = to
            }
        }
        return .success(CatSortMoveResult(board: next, count: count, clearedStack: cleared, completedStack: completed))
    }

    /// クリアしたか。
    public static func isSolved(_ board: CatSortBoard, rule: CatSortRule) -> Bool {
        switch rule {
        case .queue:
            return board.stacks.allSatisfy(\.isEmpty)
        case .mother:
            return board.stacks.indices.allSatisfy { index in
                board.mothers[index] == nil ? board.stacks[index].isEmpty : board.isComplete(index)
            }
        case .liquid, .dango:
            return board.stacks.indices.allSatisfy { board.stacks[$0].isEmpty || board.isComplete($0) }
        }
    }
}
