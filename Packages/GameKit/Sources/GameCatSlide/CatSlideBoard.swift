import Foundation

/// 家具（と猫）の向き。自分の向きにだけ滑る。
public enum CatSlideAxis: String, Hashable, Sendable, Codable {
    case horizontal, vertical
}

/// 盤に置くものの種類。猫は 1 匹だけ（`CatSlideBoard.catIndex`）。
///
/// 植木鉢（21 面〜）は 1 マスで動かない。おそうじロボ（41 面〜）は自分の向きの + 側（右か下）にしか進まない。
public enum CatSlideKind: String, Hashable, Sendable, CaseIterable {
    case cat, sofa, bookshelf, kotatsu, box, chest, plant, robot

    /// 読み上げと遊び方の名前。
    var name: String {
        switch self {
        case .cat: tr("ねこ")
        case .sofa: tr("ソファ")
        case .bookshelf: tr("本棚")
        case .kotatsu: tr("こたつ")
        case .box: tr("段ボール")
        case .chest: tr("たんす")
        case .plant: tr("植木鉢")
        case .robot: tr("おそうじロボ")
        }
    }

    /// 動かせない（植木鉢）。
    var isFixed: Bool { self == .plant }
    /// 右か下にしか進まない（おそうじロボ）。
    var isOneWay: Bool { self == .robot }
}

/// 盤の上の 1 つ（猫・家具・植木鉢・ロボ）。動くのは `CatSlideBoard.positions` の値だけで、形と向きはここで決まる。
public struct CatSlidePiece: Identifiable, Hashable, Sendable {
    public let id: Int
    public let kind: CatSlideKind
    public let axis: CatSlideAxis
    /// 長さ（マス）。猫は 2、家具は 2〜3、植木鉢は 1。
    public let length: Int
    /// 動かない側の座標（横向きなら行、縦向きなら列）。
    public let lane: Int
}

/// マス（行・列。0 始まり、左上が原点）。
public struct CatSlideCell: Hashable, Sendable {
    public let row: Int
    public let column: Int
}

/// 1 手 = 1 つを自分の向きに `delta` マス（正なら右・下）滑らせる。何マス動かしても 1 手。
public struct CatSlideMove: Hashable, Sendable, Codable {
    public let piece: Int
    public let delta: Int

    public init(piece: Int, delta: Int) {
        self.piece = piece
        self.delta = delta
    }
}

/// ねこの通り道の盤（6×6）。猫は `exitRow` の行に横 2 マスで寝そべり、右端（窓辺の日だまり）に着いたらクリア。
///
/// 置き場所は `positions`（横向きなら左端の列、縦向きなら上端の行）だけが変わり、`pieces` は変わらない。
/// ソルバーは `positions` を状態として探す。
public struct CatSlideBoard: Hashable, Sendable {
    public static let size = 6
    /// 猫の行（窓は右の壁のこの行にある）。
    public static let exitRow = 2
    /// 猫は常に先頭。
    public static let catIndex = 0

    public let pieces: [CatSlidePiece]
    public internal(set) var positions: [Int]

    init(pieces: [CatSlidePiece], positions: [Int]) {
        self.pieces = pieces
        self.positions = positions
    }

    public var isSolved: Bool { positions[Self.catIndex] + pieces[Self.catIndex].length == Self.size }

    /// `index` のものが占めるマス。
    func cells(of index: Int) -> [CatSlideCell] {
        let piece = pieces[index]
        let start = positions[index]
        return (0..<piece.length).map { offset in
            piece.axis == .horizontal ? CatSlideCell(row: piece.lane, column: start + offset)
                                      : CatSlideCell(row: start + offset, column: piece.lane)
        }
    }

    /// マスごとの持ち主（空きは nil）。重なり・はみ出しがあれば nil を返す（盤として不正）。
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

    /// `index` を滑らせられる幅（負 = 左・上、正 = 右・下。0 を必ず含む）。植木鉢は 0...0、ロボは 0 から上だけ。
    func slideRange(_ index: Int) -> ClosedRange<Int> {
        guard let grid = occupancy() else { return 0...0 }
        return slideRange(index, grid: grid)
    }

    func slideRange(_ index: Int, grid: [[Int?]]) -> ClosedRange<Int> {
        let piece = pieces[index]
        guard !piece.kind.isFixed else { return 0...0 }
        let start = positions[index]
        func isFree(_ along: Int) -> Bool {
            guard (0..<Self.size).contains(along) else { return false }
            return piece.axis == .horizontal ? grid[piece.lane][along] == nil : grid[along][piece.lane] == nil
        }
        var low = 0
        if !piece.kind.isOneWay {
            while isFree(start + low - 1) { low -= 1 }
        }
        var high = 0
        while isFree(start + piece.length + high) { high += 1 }
        return low...high
    }

    /// 動かそうとした向きで、ぶつかった相手（壁なら nil）。動ける幅の端の先にあるもの。
    func blocker(of index: Int, towardPositive: Bool) -> Int? {
        guard let grid = occupancy() else { return nil }
        let piece = pieces[index]
        let range = slideRange(index, grid: grid)
        let along = towardPositive ? positions[index] + piece.length + range.upperBound
                                   : positions[index] + range.lowerBound - 1
        guard (0..<Self.size).contains(along) else { return nil }
        return piece.axis == .horizontal ? grid[piece.lane][along] : grid[along][piece.lane]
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

    /// 置き場所だけを差し替えた盤（中断データの復元用）。形が合わない・重なるなら nil。
    func with(positions newPositions: [Int]) -> CatSlideBoard? {
        guard newPositions.count == positions.count else { return nil }
        // 植木鉢は動かないので、置き場所が変わっていたら壊れた保存。
        for index in pieces.indices where pieces[index].kind.isFixed && newPositions[index] != positions[index] {
            return nil
        }
        let board = CatSlideBoard(pieces: pieces, positions: newPositions)
        return board.occupancy() == nil ? nil : board
    }

    /// 盤を 6 行の文字で読む。
    ///
    /// - `C`: 猫（横 2 マス・`exitRow` の行）
    /// - ほかの英大文字: 家具（2〜3 マスのまっすぐ）。種類は形で決める（横 3 = ソファ・縦 3 = 本棚・
    ///   2 マスは段ボール → こたつ → たんす → 小さなソファ の順に回す）
    /// - 英小文字: おそうじロボ（2 マス・右か下にしか進まない）
    /// - `#`: 植木鉢（1 マス・動かない。1 つの `#` が 1 鉢）
    /// - `.`: 空き
    ///
    /// 形が不正（曲がっている・長さが合わない・猫がいない・重なる）なら nil。
    static func parse(_ rows: [String]) -> CatSlideBoard? {
        let shortKinds: [CatSlideKind] = [.box, .kotatsu, .chest, .sofa]
        guard rows.count == size, rows.allSatisfy({ $0.count == size }) else { return nil }
        var cellsByLetter: [Character: [CatSlideCell]] = [:]
        var order: [Character] = []
        var plants: [CatSlideCell] = []
        for (row, line) in rows.enumerated() {
            for (column, letter) in line.enumerated() where letter != "." {
                if letter == "#" {
                    plants.append(CatSlideCell(row: row, column: column))
                    continue
                }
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
            guard let first = along.first, let last = along.last, last - first == cells.count - 1 else { return nil }
            let kind: CatSlideKind
            if letter == "C" {
                guard axis == .horizontal, cells.count == 2, lane == exitRow else { return nil }
                kind = .cat
            } else if letter.isLowercase {
                guard cells.count == 2 else { return nil }
                kind = .robot
            } else if cells.count == 3 {
                kind = axis == .horizontal ? .sofa : .bookshelf
            } else {
                kind = shortKinds[shortCount % shortKinds.count]
                shortCount += 1
            }
            pieces.append(CatSlidePiece(id: pieces.count, kind: kind, axis: axis, length: cells.count, lane: lane))
            positions.append(first)
        }
        for cell in plants {
            pieces.append(CatSlidePiece(id: pieces.count, kind: .plant, axis: .horizontal, length: 1, lane: cell.row))
            positions.append(cell.column)
        }
        let board = CatSlideBoard(pieces: pieces, positions: positions)
        return board.occupancy() == nil ? nil : board
    }
}
