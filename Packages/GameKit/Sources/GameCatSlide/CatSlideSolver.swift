import Foundation

/// 最短手順を幅優先で探す（1 つを何マス滑らせても 1 手）。ヒント（次の一手）・ステージ表の検証（テスト）に使う。
///
/// 状態は置き場所の並びを 3 ビットずつ詰めた 64 ビットの数（6×6 なので置き場所は 0〜5）。マスの埋まり具合も
/// 36 ビットのマスクで持ち、`CatSlideBoard` の配列を作らずに探す（ヒントは押したその場で、テストは 60 面を毎回解く）。
/// おそうじロボは + 側にしか進まないので、戻れない行き止まり（解けない状態）があり得る。そのときは nil。
public enum CatSlideSolver {
    /// 探す状態の上限。ステージの盤は多くても数万なので、超えたら諦める（壊れた盤で固まらないため）。
    static let defaultLimit = 600_000

    /// 最短手順（解けなければ nil、解けていれば空）。
    static func solve(_ board: CatSlideBoard, limit: Int = defaultLimit) -> [CatSlideMove]? {
        if board.isSolved { return [] }
        guard board.occupancy() != nil, board.pieces.count <= 21 else { return nil }
        let space = Space(board)
        let start = space.encode(board.positions)
        var parent: [UInt64: (previous: UInt64, move: CatSlideMove)] = [:]
        var visited: Set<UInt64> = [start]
        var frontier: [UInt64] = [start]
        var positions = board.positions
        while !frontier.isEmpty {
            var next: [UInt64] = []
            for state in frontier {
                space.decode(state, into: &positions)
                var found: UInt64?
                space.forEachMove(positions) { move, child in
                    guard found == nil, visited.insert(child).inserted else { return }
                    parent[child] = (state, move)
                    if space.isSolved(child) { found = child; return }
                    next.append(child)
                }
                if let goal = found {
                    var moves: [CatSlideMove] = []
                    var current = goal
                    while current != start, let link = parent[current] {
                        moves.append(link.move)
                        current = link.previous
                    }
                    return moves.reversed()
                }
                if visited.count > limit { return nil }
            }
            frontier = next
        }
        return nil
    }

    /// 最短手数（解けなければ nil）。
    static func minimumMoves(_ board: CatSlideBoard) -> Int? {
        solve(board)?.count
    }

    /// ヒント: 最短手順の 1 手目。解けない（行き止まり）・解けている盤なら nil。
    static func nextMove(_ board: CatSlideBoard) -> CatSlideMove? {
        solve(board)?.first
    }

    /// 探すための前計算（各ものの置き場所ごとのマスク）。
    struct Space {
        let count: Int
        let catLength: Int
        let movable: [Bool]
        let oneWay: [Bool]
        let lengths: [Int]
        /// `masks[i][p]` = もの i を置き場所 p に置いたときに埋まるマス（行 × 6 + 列 のビット）。はみ出す置き場所は 0。
        let masks: [[UInt64]]

        init(_ board: CatSlideBoard) {
            count = board.pieces.count
            catLength = board.pieces[CatSlideBoard.catIndex].length
            movable = board.pieces.map { !$0.kind.isFixed }
            oneWay = board.pieces.map { $0.kind.isOneWay }
            lengths = board.pieces.map(\.length)
            masks = board.pieces.map { piece in
                (0..<CatSlideBoard.size).map { start in
                    guard start + piece.length <= CatSlideBoard.size else { return 0 }
                    var mask: UInt64 = 0
                    for offset in 0..<piece.length {
                        let row = piece.axis == .horizontal ? piece.lane : start + offset
                        let column = piece.axis == .horizontal ? start + offset : piece.lane
                        mask |= 1 << UInt64(row * CatSlideBoard.size + column)
                    }
                    return mask
                }
            }
        }

        func encode(_ positions: [Int]) -> UInt64 {
            var value: UInt64 = 0
            for index in positions.indices { value |= UInt64(positions[index]) << UInt64(index * 3) }
            return value
        }

        func decode(_ value: UInt64, into positions: inout [Int]) {
            for index in 0..<count { positions[index] = Int((value >> UInt64(index * 3)) & 7) }
        }

        func isSolved(_ value: UInt64) -> Bool {
            Int(value & 7) + catLength == CatSlideBoard.size
        }

        /// 今の置き場所から指せる手と、指したあとの状態を順に渡す。
        func forEachMove(_ positions: [Int], _ body: (CatSlideMove, UInt64) -> Void) {
            var occupied: UInt64 = 0
            for index in 0..<count { occupied |= masks[index][positions[index]] }
            let state = encode(positions)
            for index in 0..<count where movable[index] {
                let current = positions[index]
                let others = occupied & ~masks[index][current]
                let shift = UInt64(index * 3)
                let cleared = state & ~(7 << shift)
                if !oneWay[index] {
                    var target = current - 1
                    while target >= 0, masks[index][target] & others == 0 {
                        body(CatSlideMove(piece: index, delta: target - current), cleared | UInt64(target) << shift)
                        target -= 1
                    }
                }
                var target = current + 1
                while target + lengths[index] <= CatSlideBoard.size, masks[index][target] & others == 0 {
                    body(CatSlideMove(piece: index, delta: target - current), cleared | UInt64(target) << shift)
                    target += 1
                }
            }
        }
    }
}
