import Foundation

/// 最短手順を幅優先で探す（1 つを何マス滑らせても 1 手）。ステージの検証（テスト）と、読み上げの「最短 n 手」に使う。
///
/// 状態は置き場所の並び（`positions`）だけ。6×6 の盤は状態が高々数万なので、上限 `limit` を超えたら諦めて nil を返す。
enum CatSlideSolver {
    static func solve(_ board: CatSlideBoard, limit: Int = 400_000) -> [CatSlideMove]? {
        if board.isSolved { return [] }
        guard board.occupancy() != nil else { return nil }
        var parent: [[Int]: (previous: [Int], move: CatSlideMove)] = [:]
        var visited: Set<[Int]> = [board.positions]
        var frontier: [CatSlideBoard] = [board]
        while !frontier.isEmpty {
            var next: [CatSlideBoard] = []
            for state in frontier {
                for move in state.legalMoves() {
                    guard let child = state.applying(move), visited.insert(child.positions).inserted else { continue }
                    parent[child.positions] = (state.positions, move)
                    if child.isSolved {
                        return path(to: child.positions, from: board.positions, parent: parent)
                    }
                    if visited.count > limit { return nil }
                    next.append(child)
                }
            }
            frontier = next
        }
        return nil
    }

    /// 最短手数（解けなければ nil）。
    static func minimumMoves(_ board: CatSlideBoard) -> Int? {
        solve(board)?.count
    }

    private static func path(to goal: [Int], from start: [Int],
                             parent: [[Int]: (previous: [Int], move: CatSlideMove)]) -> [CatSlideMove] {
        var moves: [CatSlideMove] = []
        var current = goal
        while current != start, let link = parent[current] {
            moves.append(link.move)
            current = link.previous
        }
        return moves.reversed()
    }
}
