import Foundation

/// ねこのお散歩（一筆書き）の 1 面。マス目・家具で塞がったマス・猫の寝床（出発点）を持つ。
///
/// マスの番号は左上から行ごとに `row * width + col`。盤は `rows` の文字で書く（`S` = 寝床、`#` = 家具、`.` = 床）。
struct CatWalkPuzzle: Hashable, Sendable {
    let width: Int
    let height: Int
    /// 家具で塞がったマス。
    let blocked: Set<Int>
    /// 猫の寝床（道の出発点）。
    let start: Int

    init(width: Int, height: Int, blocked: Set<Int>, start: Int) {
        self.width = width
        self.height = height
        self.blocked = blocked
        self.start = start
    }

    /// 文字の盤から作る。形が崩れていれば（幅の違う行・寝床が 1 つでない・知らない文字）nil。
    init?(rows: [String]) {
        guard let width = rows.first?.count, width > 0 else { return nil }
        var blocked = Set<Int>()
        var start: Int?
        for (row, line) in rows.enumerated() {
            guard line.count == width else { return nil }
            for (col, ch) in line.enumerated() {
                let cell = row * width + col
                switch ch {
                case "#": blocked.insert(cell)
                case ".": break
                case "S":
                    guard start == nil else { return nil }
                    start = cell
                default: return nil
                }
            }
        }
        guard let start else { return nil }
        self.init(width: width, height: rows.count, blocked: blocked, start: start)
    }

    var cellCount: Int { width * height }
    /// 猫が通るべきマスの数（寝床を含む）。
    var freeCount: Int { cellCount - blocked.count }

    func row(_ cell: Int) -> Int { cell / width }
    func col(_ cell: Int) -> Int { cell % width }

    func contains(_ cell: Int) -> Bool { (0..<cellCount).contains(cell) }
    func isFree(_ cell: Int) -> Bool { contains(cell) && !blocked.contains(cell) }

    /// 上下左右の隣のマス（盤の中だけ。家具も含む）。
    func neighbors(_ cell: Int) -> [Int] {
        var out: [Int] = []
        let r = row(cell), c = col(cell)
        if r > 0 { out.append(cell - width) }
        if r < height - 1 { out.append(cell + width) }
        if c > 0 { out.append(cell - 1) }
        if c < width - 1 { out.append(cell + 1) }
        return out
    }

    func isAdjacent(_ a: Int, _ b: Int) -> Bool {
        abs(row(a) - row(b)) + abs(col(a) - col(b)) == 1
    }
}

/// 猫が次のマスへ歩けないときの理由（VoiceOver の読み上げと盤の下の 1 行に使う）。
enum CatWalkRejection: Equatable, Sendable {
    /// 家具で塞がっている。
    case furniture
    /// もう毛糸が残っている（一度通ったマス）。
    case visited
    /// 猫のいるマスの隣ではない。
    case notAdjacent
}

/// 道の規則（純ロジック）。道は寝床から始まるマスの並びで、先頭（最後の要素）に猫がいる。
enum CatWalkRules {
    /// `path` の先頭から `cell` へ 1 歩進めるか。進めないなら理由を返す。
    static func rejection(_ puzzle: CatWalkPuzzle, path: [Int], to cell: Int) -> CatWalkRejection? {
        guard let head = path.last else { return .notAdjacent }
        if puzzle.blocked.contains(cell) { return .furniture }
        if path.contains(cell) { return .visited }
        guard puzzle.contains(cell), puzzle.isAdjacent(head, cell) else { return .notAdjacent }
        return nil
    }

    static func canStep(_ puzzle: CatWalkPuzzle, path: [Int], to cell: Int) -> Bool {
        rejection(puzzle, path: path, to: cell) == nil
    }

    /// 空いているマスを全部通ったか（終点は自由）。
    static func isSolved(_ puzzle: CatWalkPuzzle, path: [Int]) -> Bool {
        path.first == puzzle.start && path.count == puzzle.freeCount && Set(path).count == path.count
    }

    /// 道として正しいか（寝床から始まり、隣どうしをつなぎ、家具と同じマスを踏まない）。テストと検算用。
    static func isValidPath(_ puzzle: CatWalkPuzzle, path: [Int]) -> Bool {
        guard path.first == puzzle.start else { return false }
        var seen = Set<Int>()
        for (index, cell) in path.enumerated() {
            guard puzzle.isFree(cell), seen.insert(cell).inserted else { return false }
            if index > 0, !puzzle.isAdjacent(path[index - 1], cell) { return false }
        }
        return true
    }
}

/// 寝床からの一筆書きを探す DFS（全ステージの可解性の検証用）。
///
/// 枝刈り: ①残りの空きマスが猫の位置からひと続きでなければ打ち切る ②行き止まり（空いた隣が 1 つ以下で、
/// 猫の隣でもないマス）は道の終点にしかなれないので 2 つ以上あれば打ち切る ③隣の少ないマスから試す（Warnsdorff）。
enum CatWalkSolver {
    /// 一筆書きの道（寝床から全マス）を 1 つ返す。無ければ nil。`nodeLimit` を超えたら諦めて nil。
    static func solve(_ puzzle: CatWalkPuzzle, nodeLimit: Int = 5_000_000) -> [Int]? {
        var visited = [Bool](repeating: false, count: puzzle.cellCount)
        for cell in puzzle.blocked { visited[cell] = true }
        guard puzzle.isFree(puzzle.start) else { return nil }
        visited[puzzle.start] = true
        var path = [puzzle.start]
        var nodes = 0
        return search(puzzle, &visited, &path, &nodes, nodeLimit) ? path : nil
    }

    private static func search(_ puzzle: CatWalkPuzzle, _ visited: inout [Bool], _ path: inout [Int],
                               _ nodes: inout Int, _ limit: Int) -> Bool {
        if path.count == puzzle.freeCount { return true }
        nodes += 1
        if nodes > limit { return false }
        guard let head = path.last, isPromising(puzzle, visited, head: head, remaining: puzzle.freeCount - path.count)
        else { return false }
        let next = puzzle.neighbors(head).filter { !visited[$0] }
            .sorted { onward(puzzle, visited, $0) < onward(puzzle, visited, $1) }
        for cell in next {
            visited[cell] = true
            path.append(cell)
            if search(puzzle, &visited, &path, &nodes, limit) { return true }
            path.removeLast()
            visited[cell] = false
        }
        return false
    }

    /// そのマスの、まだ通っていない隣の数。
    private static func onward(_ puzzle: CatWalkPuzzle, _ visited: [Bool], _ cell: Int) -> Int {
        puzzle.neighbors(cell).reduce(0) { $0 + (visited[$1] ? 0 : 1) }
    }

    private static func isPromising(_ puzzle: CatWalkPuzzle, _ visited: [Bool], head: Int, remaining: Int) -> Bool {
        // 行き止まり（猫の隣を除く）が 2 つ以上あれば、どちらかに取り残される。
        var deadEnds = 0
        for cell in 0..<puzzle.cellCount where !visited[cell] {
            if puzzle.isAdjacent(cell, head) { continue }
            if onward(puzzle, visited, cell) <= 1 {
                deadEnds += 1
                if deadEnds > 1 { return false }
            }
        }
        // 猫の隣から塗って、残りが全部ひと続きか。
        guard let seed = puzzle.neighbors(head).first(where: { !visited[$0] }) else { return remaining == 0 }
        var seen = visited
        var stack = [seed]
        seen[seed] = true
        var reached = 0
        while let cell = stack.popLast() {
            reached += 1
            for next in puzzle.neighbors(cell) where !seen[next] {
                seen[next] = true
                stack.append(next)
            }
        }
        return reached == remaining
    }
}
