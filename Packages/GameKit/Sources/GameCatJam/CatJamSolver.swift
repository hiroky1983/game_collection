import Foundation

/// 最短手順を探す（1 匹を何マス滑らせても 1 手・外へ出るのも 1 手）。ステージの検証（テスト）と、
/// 動作確認の自動再生（次の一手）とテストに使う。面の表は `Scripts/catjam/` の生成器（同じ規則の Python 版）が書く。
///
/// 猫が上下左右に自由に滑るので、幅優先だと 6×6 の盤でも状態が数百万になる。そこで A* で探す:
/// 見積もりは「ほかの猫がいないとして、その猫 1 匹が外へ出るまでの最短手数」の合計。1 手で動くのは 1 匹だけで、
/// その猫の見積もりは 1 手で高々 1 しか減らないので、見積もりは実際を超えず（許容的・単調）、見つかる手順は最短になる。
///
/// 規則は `CatJamBoard`（`applying`）と同じだが、探索は速さのために自前の詰めた表で回す
/// （猫 1 匹の置き場所を 8 ビット・外は 255 で 4 つの 64 ビット整数に詰める。16×16 未満・254 マスまで入る）。テストが、見つけた手順を
/// `CatJamBoard.applying` で指し直してクリアになること・幅優先の結果と一致することを確かめる。
/// 調べた状態が上限 `limit` を超えたら諦めて nil を返す。
enum CatJamSolver {
    /// 詰めた状態（猫 0〜7 が `w0`、8〜15 が `w1`、16〜23 が `w2`、24〜30 が `w3`。手数の頭打ちは `w3` の上位 8 ビット）。
    private struct Key: Hashable {
        var w0: UInt64 = 0
        var w1: UInt64 = 0
        var w2: UInt64 = 0
        var w3: UInt64 = 0

        func word(_ index: Int) -> UInt64 {
            switch index {
            case 0: w0
            case 1: w1
            case 2: w2
            default: w3
            }
        }

        mutating func set(_ index: Int, _ value: UInt64) {
            switch index {
            case 0: w0 |= value
            case 1: w1 |= value
            case 2: w2 |= value
            default: w3 |= value
            }
        }
    }

    private static let bits = 8
    private static let gone = (1 << bits) - 1
    /// 1 語に入る猫の数と、全部で入る猫の数（最後の語は上位 8 ビットを手数に使う）。
    private static let catsPerWord = 64 / bits
    private static let maxCats = catsPerWord * 4 - 1
    /// 壁沿いの位置の上限（ドアの表の大きさ）。
    private static let maxSide = 16
    private static let unreachable = 1_000

    static func solve(_ board: CatJamBoard, limit: Int = 1_500_000) -> [CatJamMove]? {
        if board.isCleared { return [] }
        // 詰めた表に収まる盤だけ（置き場所は 8 ビット、ドアの表は壁沿い 16 マスまで、手数の頭打ちは 8 ビット）。
        guard board.occupancy() != nil, board.cats.count <= maxCats, board.width * board.height < gone,
              board.width <= maxSide, board.height <= maxSide, board.latestWake < 256 else { return nil }
        let rules = Rules(board)
        let count = board.cats.count
        let latestWake = board.latestWake

        func encode(_ positions: [Int], _ turn: Int) -> Key {
            var key = Key()
            for (index, position) in positions.enumerated() {
                key.set(index / catsPerWord, UInt64(position) << UInt64((index % catsPerWord) * bits))
            }
            key.set(3, UInt64(min(turn, latestWake)) << 56)
            return key
        }
        func decode(_ key: Key) -> [Int] {
            var positions = [Int](repeating: 0, count: count)
            for index in 0..<count {
                let shift = UInt64((index % catsPerWord) * bits)
                positions[index] = Int((key.word(index / catsPerWord) >> shift) & UInt64(gone))
            }
            return positions
        }
        func estimate(_ positions: [Int]) -> Int {
            var total = 0
            for (cat, position) in positions.enumerated() where position != gone {
                total += rules.distance[cat][position]
            }
            return total
        }

        let start = board.positions.map { $0.map { $0.row * board.width + $0.column } ?? gone }
        let startEstimate = estimate(start)
        guard startEstimate < unreachable else { return nil }
        // 調べた状態（node）の表。親の番号と、そこへ来た手を持つ。
        var keys: [Key] = [encode(start, board.turn)]
        var turns: [Int] = [board.turn]
        var parents: [Int] = [-1]
        var arriving: [CatJamMove?] = [nil]
        var best: [Key: Int] = [keys[0]: board.turn]
        var closed: Set<Key> = []
        var heap = MinHeap()
        heap.push(priority: startEstimate * 64 + 0, node: 0)
        while let node = heap.pop() {
            let key = keys[node]
            let turn = turns[node]
            guard closed.insert(key).inserted else { continue }
            let state = decode(key)
            if state.allSatisfy({ $0 == gone }) {
                var moves: [CatJamMove] = []
                var current = node
                while let move = arriving[current] {
                    moves.append(move)
                    current = parents[current]
                }
                return moves.reversed()
            }
            if closed.count > limit { return nil }
            for (child, move) in rules.successors(state, turn: turn) {
                let childKey = encode(child, turn + 1)
                if closed.contains(childKey) { continue }
                if let seen = best[childKey], seen <= turn + 1 { continue }
                let h = estimate(child)
                guard h < unreachable else { continue }
                best[childKey] = turn + 1
                keys.append(childKey)
                turns.append(turn + 1)
                parents.append(node)
                arriving.append(move)
                // 見積もりが同じなら、手数の多い（ゴールに近い）方を先に。
                heap.push(priority: (turn + 1 + h) * 64 + (63 - min(63, turn + 1)), node: keys.count - 1)
            }
        }
        return nil
    }

    /// ほかの猫がいないとして、猫それぞれが外へ出るまでの最短手数の合計（A* の見積もり）。
    /// 最短手数との差が「猫どうしの譲り合い」の手数で、ステージの手ごたえの目安になる。出られない猫がいれば nil。
    static func independentMoves(_ board: CatJamBoard) -> Int? {
        let rules = Rules(board)
        var total = 0
        for (cat, cell) in board.positions.enumerated() {
            guard let cell else { continue }
            let distance = rules.distance[cat][cell.row * board.width + cell.column]
            guard distance < unreachable else { return nil }
            total += distance
        }
        return total
    }

    /// 最短手数（解けなければ nil）。
    static func minimumMoves(_ board: CatJamBoard) -> Int? {
        solve(board)?.count
    }

    /// 動作確認の自動再生用: いまの盤からの最短手順の最初の一手（解けている・探しきれないなら nil）。
    static func nextMove(_ board: CatJamBoard, limit: Int = 1_500_000) -> CatJamMove? {
        solve(board, limit: limit)?.first
    }

    /// 盤の動かない部分（大きさ・家具・猫の形・ドア）と、猫 1 匹だけのときの最短手数の表。
    private struct Rules {
        let width: Int
        let height: Int
        let blocked: [Bool]
        let horizontal: [Bool]
        /// 子ねこ（1 マス）か。
        let kitten: [Bool]
        let coats: [Int]
        let wake: [Int]
        /// [向き][毛色][体の壁沿いの始まり][体の幅 - 1] の体が通れるドアがあるか。
        var doors: [Bool]
        /// distance[猫][置き場所] = ほかの猫がいないとして外へ出るまでの最短手数（出られなければ unreachable）。
        var distance: [[Int]] = []

        init(_ board: CatJamBoard) {
            width = board.width
            height = board.height
            var blocked = Array(repeating: false, count: board.width * board.height)
            for cell in board.furniture { blocked[cell.row * board.width + cell.column] = true }
            self.blocked = blocked
            horizontal = board.cats.map { $0.axis == .horizontal }
            kitten = board.cats.map(\.isKitten)
            coats = board.cats.map(\.coat.rawValue)
            wake = board.cats.map(\.wakeAfter)
            doors = Array(repeating: false, count: 4 * CatJamCoat.allCases.count * maxSide * 2)
            // 体がのれんの中に収まれば出られるので、ドアが覆う（始まり, 幅）を全部 true にする（幅 2 ののれんには幅 1 の体も入る）。
            for door in board.doors where door.offset + door.width <= maxSide {
                for span in 1...2 {
                    for low in door.offset...max(door.offset, door.offset + door.width - span) where door.covers(low: low, span: span) {
                        doors[Self.doorIndex(CatJamDirection.allCases.firstIndex(of: door.side)!, door.coat.rawValue,
                                             low, span - 1)] = true
                    }
                }
            }
            distance = board.cats.indices.map(singleCatDistances)
        }

        static func doorIndex(_ side: Int, _ coat: Int, _ offset: Int, _ widthMinusOne: Int) -> Int {
            ((side * CatJamCoat.allCases.count + coat) * maxSide + offset) * 2 + widthMinusOne
        }

        /// `cat` が `position`（左上）から `direction` へ滑れる歩数（`occupied` は自分以外で埋まっているか）。
        func reach(_ cat: Int, _ position: Int, _ direction: CatJamDirection, occupied: (Int) -> Bool) -> Int {
            let row = position / width, column = position % width
            func free(_ r: Int, _ c: Int) -> Bool {
                r >= 0 && r < height && c >= 0 && c < width && !occupied(r * width + c)
            }
            var steps = 0
            while true {
                let r = row + direction.rowStep * (steps + 1), c = column + direction.columnStep * (steps + 1)
                let fits = kitten[cat] ? free(r, c)
                    : (horizontal[cat] ? free(r, c) && free(r, c + 1) : free(r, c) && free(r + 1, c))
                guard fits else { return steps }
                steps += 1
            }
        }

        /// 滑りきった左上 `stop` が `direction` の壁際で、合うドアがあるか。
        func canExit(_ cat: Int, at stop: Int, _ direction: CatJamDirection) -> Bool {
            let r = stop / width, c = stop % width
            // 体の縦横のマス数（子ねこは 1×1）。
            let rows = kitten[cat] || horizontal[cat] ? 1 : 2
            let columns = !kitten[cat] && horizontal[cat] ? 2 : 1
            let atWall: Bool, low: Int, span: Int
            switch direction {
            case .up: atWall = r == 0; low = c; span = columns
            case .down: atWall = r + rows - 1 == height - 1; low = c; span = columns
            case .left: atWall = c == 0; low = r; span = rows
            case .right: atWall = c + columns - 1 == width - 1; low = r; span = rows
            }
            guard atWall, low + span <= maxSide else { return false }
            let side = CatJamDirection.allCases.firstIndex(of: direction)!
            return doors[Self.doorIndex(side, coats[cat], low, span - 1)]
        }

        /// 家具だけの部屋で、`cat` が各置き場所から外へ出るまでの最短手数（出口から逆向きに数えず、素直に全部の置き場所から幅優先）。
        func singleCatDistances(_ cat: Int) -> [Int] {
            let cells = width * height
            // 1 手で行ける先（外へ出る手は -1）。
            func successors(_ position: Int) -> [Int] {
                var out: [Int] = []
                for direction in CatJamDirection.allCases {
                    let steps = reach(cat, position, direction) { blocked[$0] }
                    for step in stride(from: 1, through: steps, by: 1) {
                        out.append(position + (direction.rowStep * width + direction.columnStep) * step)
                    }
                    if canExit(cat, at: position + (direction.rowStep * width + direction.columnStep) * steps, direction) {
                        out.append(-1)
                    }
                }
                return out
            }
            var valid = Array(repeating: false, count: cells)
            var forward = Array(repeating: [Int](), count: cells)
            for position in 0..<cells {
                let r = position / width, c = position % width
                let second = kitten[cat] ? position
                    : (horizontal[cat] ? (c + 1 < width ? position + 1 : -1) : (r + 1 < height ? position + width : -1))
                guard second >= 0, !blocked[position], !blocked[second] else { continue }
                valid[position] = true
                forward[position] = successors(position)
            }
            // 逆向きの辺で、外（-1）から幅優先。
            var backward = Array(repeating: [Int](), count: cells)
            var queue: [Int] = []
            var distance = Array(repeating: unreachable, count: cells)
            for position in 0..<cells where valid[position] {
                for target in forward[position] {
                    if target < 0 {
                        if distance[position] == unreachable { distance[position] = 1; queue.append(position) }
                    } else {
                        backward[target].append(position)
                    }
                }
            }
            var head = 0
            while head < queue.count {
                let position = queue[head]; head += 1
                for previous in backward[position] where distance[previous] == unreachable {
                    distance[previous] = distance[position] + 1
                    queue.append(previous)
                }
            }
            return distance
        }

        /// 1 手で行ける盤と、その手。
        func successors(_ state: [Int], turn: Int) -> [([Int], CatJamMove)] {
            var grid = Array(repeating: -1, count: width * height)
            for (cat, position) in state.enumerated() where position != gone {
                grid[position] = cat
                if !kitten[cat] { grid[position + (horizontal[cat] ? 1 : width)] = cat }
            }
            var out: [([Int], CatJamMove)] = []
            for cat in state.indices where state[cat] != gone && turn >= wake[cat] {
                let position = state[cat]
                for direction in CatJamDirection.allCases {
                    let steps = reach(cat, position, direction) { blocked[$0] || (grid[$0] != -1 && grid[$0] != cat) }
                    let stride1 = direction.rowStep * width + direction.columnStep
                    for step in stride(from: 1, through: steps, by: 1) {
                        var child = state
                        child[cat] = position + stride1 * step
                        out.append((child, CatJamMove(cat: cat, direction: direction, distance: step)))
                    }
                    if canExit(cat, at: position + stride1 * steps, direction) {
                        var child = state
                        child[cat] = gone
                        out.append((child, CatJamMove(cat: cat, direction: direction, distance: steps + 1)))
                    }
                }
            }
            return out
        }
    }

    /// 優先度の小さい順に取り出す二分ヒープ。
    private struct MinHeap {
        private var items: [(priority: Int, node: Int)] = []

        mutating func push(priority: Int, node: Int) {
            items.append((priority, node))
            var child = items.count - 1
            while child > 0 {
                let parent = (child - 1) / 2
                guard items[child].priority < items[parent].priority else { break }
                items.swapAt(child, parent)
                child = parent
            }
        }

        mutating func pop() -> Int? {
            guard !items.isEmpty else { return nil }
            let top = items[0].node
            let last = items.removeLast()
            if !items.isEmpty {
                items[0] = last
                var parent = 0
                while true {
                    let left = parent * 2 + 1, right = left + 1
                    var smallest = parent
                    if left < items.count, items[left].priority < items[smallest].priority { smallest = left }
                    if right < items.count, items[right].priority < items[smallest].priority { smallest = right }
                    guard smallest != parent else { break }
                    items.swapAt(parent, smallest)
                    parent = smallest
                }
            }
            return top
        }
    }
}
