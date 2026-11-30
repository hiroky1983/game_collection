import Foundation

/// 家具（と猫）の向き。自分の向きにだけ滑る。
enum CatSlideAxis: Hashable, Sendable {
    case horizontal, vertical
}

/// 盤に置くものの種類。猫は 1 匹だけ（`CatSlideBoard.catIndex`）。
enum CatSlideKind: Hashable, Sendable {
    case cat, sofa, bookshelf, kotatsu, box

    /// 読み上げと遊び方の名前。
    var name: String {
        switch self {
        case .cat: tr("ねこ")
        case .sofa: tr("ソファ")
        case .bookshelf: tr("本棚")
        case .kotatsu: tr("こたつ")
        case .box: tr("段ボール")
        }
    }
}

/// 盤の上の 1 つ（猫か家具）。動くのは `CatSlideBoard.positions` の値だけで、形と向きはここで決まる。
struct CatSlidePiece: Identifiable, Hashable, Sendable {
    let id: Int
    let kind: CatSlideKind
    let axis: CatSlideAxis
    /// 長さ（マス）。猫は 2、家具は 2〜3。
    let length: Int
    /// 動かない側の座標（横向きなら行、縦向きなら列）。
    let lane: Int
}

/// マス（行・列。0 始まり、左上が原点）。
struct CatSlideCell: Hashable, Sendable {
    let row: Int
    let column: Int
}

/// 1 手 = 1 つを自分の向きに `delta` マス（正なら右・下）滑らせる。何マス動かしても 1 手。
struct CatSlideMove: Hashable, Sendable {
    let piece: Int
    let delta: Int
}

/// ねこの通り道の盤（6×6）。猫は `exitRow` の行に横 2 マスで寝そべり、右端（窓辺の日だまり）に着いたらクリア。
///
/// 置き場所は `positions`（横向きなら左端の列、縦向きなら上端の行）だけが変わり、`pieces` は変わらない。
/// ソルバーは `positions` を状態として探す。
struct CatSlideBoard: Hashable, Sendable {
    static let size = 6
    /// 猫の行（窓は右の壁のこの行にある）。
    static let exitRow = 2
    /// 猫は常に先頭。
    static let catIndex = 0

    let pieces: [CatSlidePiece]
    private(set) var positions: [Int]

    init(pieces: [CatSlidePiece], positions: [Int]) {
        self.pieces = pieces
        self.positions = positions
    }

    var isSolved: Bool { positions[Self.catIndex] + pieces[Self.catIndex].length == Self.size }

    /// `index` のものが占めるマス。
    func cells(of index: Int) -> [CatSlideCell] {
        let piece = pieces[index]
        let start = positions[index]
        return (0..<piece.length).map { offset in
            piece.axis == .horizontal ? CatSlideCell(row: piece.lane, column: start + offset)
                                      : CatSlideCell(row: start + offset, column: piece.lane)
        }
    }

    /// マスごとの持ち主（空きは nil）。重なりがあれば nil を返す（盤として不正）。
    func occupancy() -> [[Int?]]? {
        var grid = Array(repeating: Array(repeating: Int?.none, count: Self.size), count: Self.size)
        for index in pieces.indices {
            for cell in cells(of: index) {
                guard (0..<Self.size).contains(cell.row), (0..<Self.size).contains(cell.column),
                      grid[cell.row][cell.column] == nil else { return nil }
                grid[cell.row][cell.column] = index
            }
        }
        return grid
    }

    /// `index` を滑らせられる幅（負 = 左・上、正 = 右・下。0 を必ず含む）。
    func slideRange(_ index: Int) -> ClosedRange<Int> {
        guard let grid = occupancy() else { return 0...0 }
        return slideRange(index, grid: grid)
    }

    func slideRange(_ index: Int, grid: [[Int?]]) -> ClosedRange<Int> {
        let piece = pieces[index]
        let start = positions[index]
        func isFree(_ along: Int) -> Bool {
            guard (0..<Self.size).contains(along) else { return false }
            return piece.axis == .horizontal ? grid[piece.lane][along] == nil : grid[along][piece.lane] == nil
        }
        var low = 0
        while isFree(start + low - 1) { low -= 1 }
        var high = 0
        while isFree(start + piece.length + high) { high += 1 }
        return low...high
    }

    /// 滑らせた盤。動けない幅や 0 なら nil。
    func applying(_ move: CatSlideMove) -> CatSlideBoard? {
        guard pieces.indices.contains(move.piece), move.delta != 0,
              slideRange(move.piece).contains(move.delta) else { return nil }
        var next = self
        next.positions[move.piece] += move.delta
        return next
    }

    /// 今の盤で指せる手（1 つにつき、動ける幅の全部）。
    func legalMoves() -> [CatSlideMove] {
        guard let grid = occupancy() else { return [] }
        var moves: [CatSlideMove] = []
        for index in pieces.indices {
            let range = slideRange(index, grid: grid)
            for delta in range where delta != 0 {
                moves.append(CatSlideMove(piece: index, delta: delta))
            }
        }
        return moves
    }

    /// 盤を 6 行の文字で読む。`C` が猫（横 2 マス・`exitRow` の行）、ほかの英大文字が家具、`.` が空き。
    /// 家具の種類は形で決める（横 3 = ソファ・縦 3 = 本棚・2 マスは段ボール → こたつ → 小さなソファ → 小さな本棚の順に回す）。
    /// 形が不正（曲がっている・長さが 2〜3 でない・猫がいない）なら nil。
    static func parse(_ rows: [String]) -> CatSlideBoard? {
        let shortKinds: [CatSlideKind] = [.box, .kotatsu, .sofa, .bookshelf]
        guard rows.count == size, rows.allSatisfy({ $0.count == size }) else { return nil }
        var cellsByLetter: [Character: [CatSlideCell]] = [:]
        var order: [Character] = []
        for (row, line) in rows.enumerated() {
            for (column, letter) in line.enumerated() where letter != "." {
                if cellsByLetter[letter] == nil { order.append(letter) }
                cellsByLetter[letter, default: []].append(CatSlideCell(row: row, column: column))
            }
        }
        guard let catCells = cellsByLetter["C"] else { return nil }
        order.removeAll { $0 == "C" }
        var pieces: [CatSlidePiece] = []
        var positions: [Int] = []
        var shortCount = 0
        for letter in ["C"] + order {
            let cells = letter == "C" ? catCells : cellsByLetter[letter] ?? []
            guard (2...3).contains(cells.count) else { return nil }
            let rowsUsed = Set(cells.map(\.row))
            let columnsUsed = Set(cells.map(\.column))
            let axis: CatSlideAxis
            let lane: Int
            let along: [Int]
            if rowsUsed.count == 1 {
                axis = .horizontal; lane = cells[0].row; along = cells.map(\.column).sorted()
            } else if columnsUsed.count == 1 {
                axis = .vertical; lane = cells[0].column; along = cells.map(\.row).sorted()
            } else {
                return nil
            }
            guard along.last! - along.first! == cells.count - 1 else { return nil }
            let kind: CatSlideKind
            if letter == "C" {
                guard axis == .horizontal, cells.count == 2, lane == exitRow else { return nil }
                kind = .cat
            } else if cells.count == 3 {
                kind = axis == .horizontal ? .sofa : .bookshelf
            } else {
                kind = shortKinds[shortCount % shortKinds.count]
                shortCount += 1
            }
            pieces.append(CatSlidePiece(id: pieces.count, kind: kind, axis: axis, length: cells.count, lane: lane))
            positions.append(along[0])
        }
        let board = CatSlideBoard(pieces: pieces, positions: positions)
        return board.occupancy() == nil ? nil : board
    }
}
