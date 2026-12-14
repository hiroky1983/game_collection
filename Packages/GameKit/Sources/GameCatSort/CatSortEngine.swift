import Foundation

/// ねこの仕分けパズル（#3569・企画倉庫のモック）のエンジン。
///
/// 器（スタック）に毛色の違う猫が積まれていて、動かせるのは一番上の同じ毛色の連続だけ。
/// 遊び方は「ねこは液体」（4 案から残した 1 つ）。ステージが進むと液体ではない物（毛糸玉・箱入り猫）が混ざる。
/// ここは純粋ロジック（SwiftUI を持ち込まない）で、生成器・ソルバー・Model が同じ規則を使う。

/// 猫の毛色。絵は会長の猫（CoreCatArt）の色違い（`CatSortCatArt`）。毛色の数だけ首輪の色と
/// 首輪のチャームの形も変えて、**色だけでなく形でも**見分けられるようにする。
/// 並び順は序盤のステージに出る順。前半 4 色（サバ白・黒・クリーム・チョコ）は明暗で見分けられる組み合わせで、
/// 5 色目からは首輪の目印（チャームの形）も出す。
public enum CatCoat: Int, CaseIterable, Hashable, Sendable {
    /// サバ白（会長の猫そのままの毛色）。
    case gray
    /// 黒。
    case kuro
    /// クリーム。
    case cream
    /// チョコ。
    case choco
    /// 茶トラ（5 色目。ここから首輪の目印を出す）。
    case chatora
    /// ブルー（6 色目。ロシアンブルー風の青みがかった灰色）。
    case blue
}

/// 器に入っている物 1 つ。
public enum CatSortItem: Hashable, Sendable {
    /// ふつうの猫（液体）。上の同じ毛色の連続をまとめて注げる。
    case cat(CatCoat)
    /// 段ボール箱に入った猫（固体）。1 匹ずつしか動かないが、そろえる判定では同じ毛色の猫と同じ扱い。
    case boxed(CatCoat)
    /// 毛糸玉（固体・猫ではない）。1 個ずつ動き、空の器・毛糸玉の上・かごにだけ置ける。
    case yarn

    /// 猫なら毛色（箱入りも同じ）。毛糸玉は nil。
    public var coat: CatCoat? {
        switch self {
        case .cat(let coat), .boxed(let coat): coat
        case .yarn: nil
        }
    }

    /// 注げる（液体の）猫か。
    public var isLiquid: Bool {
        if case .cat = self { return true }
        return false
    }

    /// `other` の上に置けるか（猫どうしは箱入りかどうかを問わず毛色が同じなら置ける。毛糸玉は毛糸玉の上だけ）。
    public func stacks(on other: CatSortItem) -> Bool {
        switch (self, other) {
        case (.yarn, .yarn): true
        case (.yarn, _), (_, .yarn): false
        default: coat == other.coat
        }
    }
}

/// 器の種類。
public enum CatSortVessel: Hashable, Sendable {
    /// ふつうの器（猫も毛糸玉も入る）。
    case pot
    /// 毛糸玉のかご（毛糸玉だけ入る）。
    case basket
}

/// 遊び方（4 案から残した 1 つ。ハブのカード 1 枚）。
public enum CatSortRule: String, CaseIterable, Hashable, Sendable {
    /// ねこは液体: 上にある同じ毛色の連続を、入るだけまとめて注ぐ。
    case liquid
}

/// 盤面。`stacks[i]` は下から上（最後尾）の順。
public struct CatSortBoard: Hashable, Sendable {
    public var stacks: [[CatSortItem]]
    /// 器ごとに入る数（`stacks` と同じ長さ。かごも同じ）。器の大きさが違う盤では、同じ毛色でも満杯でなければそろっていない。
    public let capacities: [Int]
    /// 器ごとの種類（`stacks` と同じ長さ）。
    public let vessels: [CatSortVessel]

    /// 器ごとの大きさを指定する。`vessels` を省くと全部ふつうの器。
    public init(stacks: [[CatSortItem]], capacities: [Int], vessels: [CatSortVessel]? = nil) {
        self.stacks = stacks
        self.capacities = capacities
        self.vessels = vessels ?? Array(repeating: .pot, count: stacks.count)
        precondition(self.vessels.count == stacks.count, "器の種類の数が器の数と違う")
        precondition(capacities.count == stacks.count, "器の大きさの数が器の数と違う")
    }

    /// 全部の器が同じ大きさの盤。
    public init(stacks: [[CatSortItem]], capacity: Int, vessels: [CatSortVessel]? = nil) {
        self.init(stacks: stacks, capacities: Array(repeating: capacity, count: stacks.count), vessels: vessels)
    }

    /// 液体の猫だけの盤（テスト・序盤のステージ用）。
    public init(coats: [[CatCoat]], capacity: Int) {
        self.init(stacks: coats.map { $0.map(CatSortItem.cat) }, capacity: capacity)
    }

    public func isBasket(_ index: Int) -> Bool { vessels[index] == .basket }

    /// その器に入る数。
    public func capacity(_ index: Int) -> Int { capacities[index] }

    /// ふつうの器が、同じ毛色の猫（箱入りを含む）で満杯か。
    public func isComplete(_ index: Int) -> Bool {
        guard !isBasket(index) else { return false }
        let stack = stacks[index]
        guard stack.count == capacities[index], let coat = stack.first?.coat else { return false }
        return stack.allSatisfy { $0.coat == coat }
    }

    /// 一番上から一度に動く数（液体の猫は同じ毛色の液体の連続。毛糸玉・箱入りは 1）。
    public func topRunLength(_ index: Int) -> Int {
        let stack = stacks[index]
        guard let top = stack.last else { return 0 }
        guard top.isLiquid else { return 1 }
        var count = 0
        for item in stack.reversed() {
            guard item == top else { break }
            count += 1
        }
        return count
    }
}

/// 動かせない理由（揺らして断るときの文言を選ぶ）。
public enum CatSortRejection: Error, Equatable, Sendable {
    /// 選んだ器に何も入っていない。
    case emptySource
    /// 移動先がいっぱい。
    case full
    /// 移動先の一番上が違う毛色（か毛糸玉）。
    case mismatch
    /// 毛糸玉を猫の上に置こうとした。
    case yarnMismatch
    /// かごに猫を入れようとした。
    case basketOnlyYarn
}

/// 1 手の結果。
public struct CatSortMoveResult: Equatable, Sendable {
    /// 手を指したあとの盤。
    public let board: CatSortBoard
    /// 動いた数（液体の猫は 2 匹以上のこともある）。
    public let count: Int
    /// この手で同じ毛色にそろった器（演出用）。
    public let completedStack: Int?
}

public enum CatSortRules {
    /// `from` の一番上を `to` へ動かす（液体の猫は同じ毛色の連続を入るだけ注ぐ）。動かせなければ理由を返す。
    public static func move(_ board: CatSortBoard, from: Int, to: Int, rule: CatSortRule)
        -> Result<CatSortMoveResult, CatSortRejection> {
        guard let top = board.stacks[from].last else { return .failure(.emptySource) }
        if board.isBasket(to), top != .yarn { return .failure(.basketOnlyYarn) }
        let target = board.stacks[to]
        let capacity = board.capacity(to)
        guard target.count < capacity else { return .failure(.full) }
        if let targetTop = target.last, !top.stacks(on: targetTop) {
            return .failure(top == .yarn ? .yarnMismatch : .mismatch)
        }

        let count = min(board.topRunLength(from), capacity - target.count)
        var next = board
        next.stacks[from].removeLast(count)
        next.stacks[to].append(contentsOf: Array(repeating: top, count: count))
        return .success(CatSortMoveResult(board: next, count: count, completedStack: next.isComplete(to) ? to : nil))
    }

    /// クリアしたか（ふつうの器は空か、同じ毛色でその器の大きさちょうどに満杯。毛糸玉はかごにしか入れないので、器に残っていればクリアではない）。
    public static func isSolved(_ board: CatSortBoard, rule: CatSortRule) -> Bool {
        board.stacks.indices.allSatisfy { index in
            board.isBasket(index) || board.stacks[index].isEmpty || board.isComplete(index)
        }
    }
}
