import Foundation

/// 席（= 駒の色）。並びは手番の順（盤を時計回り）。人間は常に赤（左下の陣地）。
///
/// | 席 | 陣地 | 外周のスタートマス（`LudoBoard.trackIndex`） |
/// |---|---|---|
/// | 赤（人間） | 左下 | 39 |
/// | 緑 | 左上 | 0 |
/// | 黄 | 右上 | 13 |
/// | 青 | 右下 | 26 |
public enum LudoSeat: Int, Codable, Sendable, CaseIterable {
    case red = 0
    case green = 1
    case yellow = 2
    case blue = 3

    /// 次の手番の席（時計回り）。
    public var next: LudoSeat { LudoSeat(rawValue: (rawValue + 1) % 4)! }

    /// 外周 52 マスの中の、この色のスタートマス。
    public var startTrackIndex: Int { (39 + 13 * rawValue) % LudoBoard.trackLength }

    /// 色の名前（状況の 1 行・読み上げ）。
    public var name: String {
        switch self {
        case .red:    return tr("赤")
        case .green:  return tr("緑")
        case .yellow: return tr("黄")
        case .blue:   return tr("青")
        }
    }
}

/// 1 個の駒の移動。`from` / `to` は**その色から見た進み具合**（`LudoBoard` の説明を参照）。
public struct LudoMove: Hashable, Sendable, Codable {
    public let seat: LudoSeat
    /// 動かす駒（0〜3）。
    public let piece: Int
    public let from: Int
    public let to: Int
    /// この手で陣地へ戻す相手の駒。
    public let captures: [LudoPieceRef]

    public init(seat: LudoSeat, piece: Int, from: Int, to: Int, captures: [LudoPieceRef] = []) {
        self.seat = seat
        self.piece = piece
        self.from = from
        self.to = to
        self.captures = captures
    }

    /// 陣地から出す手か。
    public var entersBoard: Bool { from == LudoBoard.yard }
    /// ゴールに入る手か。
    public var reachesGoal: Bool { to == LudoBoard.goal }
}

/// 駒 1 つの指し示し（席 + 番号）。
public struct LudoPieceRef: Hashable, Sendable, Codable {
    public let seat: LudoSeat
    public let piece: Int

    public init(seat: LudoSeat, piece: Int) {
        self.seat = seat
        self.piece = piece
    }
}

/// 盤面。駒の位置は**その色から見た進み具合**で持つ。
///
/// - `-1`（`yard`）: 陣地
/// - `0...50`: 外周（0 が自分のスタートマス。外周 52 マスのうち、スタートの 1 つ手前のマスまでの 51 マス）
/// - `51...55`: ゴール手前の自分の色の直線（5 マス）
/// - `56`（`goal`）: 中央のゴール
///
/// 外周の絶対位置は `trackIndex(seat:progress:)` で求める。値型なので CPU の読みはコピーで済む。
public struct LudoBoard: Equatable, Hashable, Sendable, Codable {
    public static let trackLength = 52
    public static let piecesPerSeat = 4
    public static let yard = -1
    /// 外周の最後（ゴールの直線へ曲がる手前）の進み具合。
    public static let lastTrackProgress = 50
    /// ゴールの直線の最初の進み具合。
    public static let homeColumnStart = 51
    public static let goal = 56

    /// `progress[席][駒]`。
    public var progress: [[Int]]

    /// 初期配置（全駒が陣地）。
    public init() {
        progress = Array(repeating: Array(repeating: Self.yard, count: Self.piecesPerSeat), count: LudoSeat.allCases.count)
    }

    public init(progress: [[Int]]) {
        self.progress = progress
    }

    public func position(_ seat: LudoSeat, _ piece: Int) -> Int { progress[seat.rawValue][piece] }

    /// 外周にいるときの絶対位置（0〜51）。陣地・直線・ゴールなら nil。
    public static func trackIndex(seat: LudoSeat, progress: Int) -> Int? {
        guard (0...lastTrackProgress).contains(progress) else { return nil }
        return (seat.startTrackIndex + progress) % trackLength
    }

    /// ゴールに入った駒の数。
    public func goalCount(_ seat: LudoSeat) -> Int { progress[seat.rawValue].filter { $0 == Self.goal }.count }
    /// 陣地にいる駒の数。
    public func yardCount(_ seat: LudoSeat) -> Int { progress[seat.rawValue].filter { $0 == Self.yard }.count }
    /// 4 駒すべてがゴールに入ったか。
    public func hasWon(_ seat: LudoSeat) -> Bool { goalCount(seat) == Self.piecesPerSeat }

    /// 進み具合の合計（陣地 = 0 として数える）。CPU の評価と状況の表示に使う。
    public func totalProgress(_ seat: LudoSeat) -> Int {
        progress[seat.rawValue].reduce(0) { $0 + max(0, $1 + 1) }
    }
}

/// 盤の座標（15 × 15 のマス目）。描画・当たり判定・テストが同じ表を使う。
///
/// 十字の腕は幅 3 マス、四隅の 6 × 6 が陣地、中央の 3 × 3 がゴール。外周は左の腕の上の行（6, 1）から
/// 時計回りに 52 マス。マスは `(row, col)` で、左上が `(0, 0)`。
public enum LudoGeometry {
    public static let gridSize = 15

    public struct Cell: Hashable, Sendable {
        public let row: Int
        public let col: Int
        public init(_ row: Int, _ col: Int) {
            self.row = row
            self.col = col
        }
    }

    /// 外周 52 マス（`trackIndex` の順）。
    public static let track: [Cell] = {
        var cells: [Cell] = []
        for c in 1...5 { cells.append(Cell(6, c)) }               // 0–4: 左の腕の上の行を右へ
        for r in stride(from: 5, through: 0, by: -1) { cells.append(Cell(r, 6)) }   // 5–10: 上の腕の左の列を上へ
        cells.append(Cell(0, 7))                                   // 11
        for r in 0...5 { cells.append(Cell(r, 8)) }                // 12–17: 上の腕の右の列を下へ
        for c in 9...14 { cells.append(Cell(6, c)) }               // 18–23: 右の腕の上の行を右へ
        cells.append(Cell(7, 14))                                  // 24
        for c in stride(from: 14, through: 9, by: -1) { cells.append(Cell(8, c)) }  // 25–30: 右の腕の下の行を左へ
        for r in 9...14 { cells.append(Cell(r, 8)) }               // 31–36: 下の腕の右の列を下へ
        cells.append(Cell(14, 7))                                  // 37
        for r in stride(from: 14, through: 9, by: -1) { cells.append(Cell(r, 6)) }  // 38–43: 下の腕の左の列を上へ
        for c in stride(from: 5, through: 0, by: -1) { cells.append(Cell(8, c)) }   // 44–49: 左の腕の下の行を左へ
        cells.append(Cell(7, 0))                                   // 50
        cells.append(Cell(6, 0))                                   // 51
        return cells
    }()

    /// ★の安全マス（各色のスタートから 8 マス先）の外周の位置。
    public static var starTrackIndices: Set<Int> {
        Set(LudoSeat.allCases.map { ($0.startTrackIndex + 8) % LudoBoard.trackLength })
    }

    /// 各色のスタートマスの外周の位置。
    public static var startTrackIndices: Set<Int> { Set(LudoSeat.allCases.map(\.startTrackIndex)) }

    /// ゴール手前の直線（5 マス。外側から中央へ）。
    public static func homeColumn(_ seat: LudoSeat) -> [Cell] {
        switch seat {
        case .green:  return (1...5).map { Cell(7, $0) }
        case .yellow: return (1...5).map { Cell($0, 7) }
        case .blue:   return (1...5).map { Cell(7, 14 - $0) }
        case .red:    return (1...5).map { Cell(14 - $0, 7) }
        }
    }

    /// 陣地の左上のマス（6 × 6 の区画）。
    public static func yardOrigin(_ seat: LudoSeat) -> Cell {
        switch seat {
        case .green:  return Cell(0, 0)
        case .yellow: return Cell(0, 9)
        case .blue:   return Cell(9, 9)
        case .red:    return Cell(9, 0)
        }
    }

    /// 陣地の中の 4 つの置き場の中心（マス単位の座標。0.5 でマスの中心）。
    public static func yardSpot(_ seat: LudoSeat, piece: Int) -> CGPoint {
        let o = yardOrigin(seat)
        let dx: CGFloat = piece % 2 == 0 ? 2 : 4
        let dy: CGFloat = piece < 2 ? 2 : 4
        return CGPoint(x: CGFloat(o.col) + dx, y: CGFloat(o.row) + dy)
    }

    /// ゴールに入った駒を置く位置（中央の 3 × 3 のうち、その色の側の三角の中）。
    public static func goalSpot(_ seat: LudoSeat, piece: Int) -> CGPoint {
        let spread = (CGFloat(piece) - 1.5) * 0.32
        switch seat {
        case .green:  return CGPoint(x: 6.55, y: 7.5 + spread)
        case .yellow: return CGPoint(x: 7.5 + spread, y: 6.55)
        case .blue:   return CGPoint(x: 8.45, y: 7.5 + spread)
        case .red:    return CGPoint(x: 7.5 + spread, y: 8.45)
        }
    }

    /// 進み具合 → 駒の中心（マス単位の座標）。陣地・ゴールは駒ごとに置き場が違う。
    public static func center(seat: LudoSeat, piece: Int, progress: Int) -> CGPoint {
        if progress == LudoBoard.yard { return yardSpot(seat, piece: piece) }
        if progress == LudoBoard.goal { return goalSpot(seat, piece: piece) }
        let cell: Cell
        if let t = LudoBoard.trackIndex(seat: seat, progress: progress) {
            cell = track[t]
        } else {
            cell = homeColumn(seat)[progress - LudoBoard.homeColumnStart]
        }
        return CGPoint(x: CGFloat(cell.col) + 0.5, y: CGFloat(cell.row) + 0.5)
    }
}
