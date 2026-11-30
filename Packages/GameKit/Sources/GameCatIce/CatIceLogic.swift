import Foundation

/// 盤のマス目の位置（左上が 0,0。x は右へ、y は下へ増える）。
struct CatIcePoint: Hashable, Sendable, Comparable {
    let x: Int
    let y: Int

    func moved(_ direction: CatIceDirection) -> CatIcePoint {
        CatIcePoint(x: x + direction.dx, y: y + direction.dy)
    }

    static func < (lhs: CatIcePoint, rhs: CatIcePoint) -> Bool {
        (lhs.y, lhs.x) < (rhs.y, rhs.x)
    }
}

/// 滑る向き。
enum CatIceDirection: CaseIterable, Sendable {
    case up, down, left, right

    var dx: Int {
        switch self {
        case .left: -1
        case .right: 1
        case .up, .down: 0
        }
    }

    var dy: Int {
        switch self {
        case .up: -1
        case .down: 1
        case .left, .right: 0
        }
    }

    var symbolName: String {
        switch self {
        case .up: "arrow.up"
        case .down: "arrow.down"
        case .left: "arrow.left"
        case .right: "arrow.right"
        }
    }

    /// ボタンと VoiceOver の名前。
    var spokenName: String {
        switch self {
        case .up: tr("上へ滑る")
        case .down: tr("下へ滑る")
        case .left: tr("左へ滑る")
        case .right: tr("右へ滑る")
        }
    }
}

/// 動かないマスの種類（猫と段ボールは `CatIceState` が持つ）。
enum CatIceTile: Sendable, Equatable {
    case floor
    /// 家具（ぶつかると止まる）。
    case furniture
    /// ごはん皿（ここで止まればクリア。通過しただけでは駄目）。
    case dish
    /// ラグ（乗ったらそこで止まる）。
    case rug
}

/// 1 ステージの盤（動かないマス・猫と段ボールの最初の位置・最短手数）。
///
/// 文字の地図から作る: `.` 床、`#` 家具、`C` 猫、`G` ごはん皿、`R` ラグ、`B` 段ボール（下は床）。
struct CatIceStage: Sendable {
    let width: Int
    let height: Int
    let tiles: [[CatIceTile]]
    let start: CatIceState
    let dish: CatIcePoint
    /// BFS で確かめた最短手数（テストで `CatIceSolver` と突き合わせる）。
    let par: Int

    init(_ rows: [String], par: Int) {
        var tiles: [[CatIceTile]] = []
        var cat = CatIcePoint(x: 0, y: 0)
        var dish = CatIcePoint(x: 0, y: 0)
        var boxes: Set<CatIcePoint> = []
        for (y, row) in rows.enumerated() {
            var line: [CatIceTile] = []
            for (x, ch) in row.enumerated() {
                let point = CatIcePoint(x: x, y: y)
                switch ch {
                case "#": line.append(.furniture)
                case "R": line.append(.rug)
                case "G":
                    line.append(.dish)
                    dish = point
                case "C":
                    line.append(.floor)
                    cat = point
                case "B":
                    line.append(.floor)
                    boxes.insert(point)
                default: line.append(.floor)
                }
            }
            tiles.append(line)
        }
        self.tiles = tiles
        self.height = rows.count
        self.width = rows.first?.count ?? 0
        self.start = CatIceState(cat: cat, boxes: boxes)
        self.dish = dish
        self.par = par
    }

    func contains(_ p: CatIcePoint) -> Bool {
        (0..<width).contains(p.x) && (0..<height).contains(p.y)
    }

    func tile(at p: CatIcePoint) -> CatIceTile {
        contains(p) ? tiles[p.y][p.x] : .furniture
    }

    var hasRugs: Bool { tiles.contains { $0.contains(.rug) } }
    var hasBoxes: Bool { !start.boxes.isEmpty }
}

/// 動く物の位置（猫と段ボール）。ソルバーの状態そのもの。
struct CatIceState: Hashable, Sendable {
    var cat: CatIcePoint
    var boxes: Set<CatIcePoint>
}

/// 1 手の結果。
struct CatIceSlide: Equatable, Sendable {
    let state: CatIceState
    /// 猫が進んだマスの数（0 なら段ボールだけ動いたか、何も動かない）。
    let distance: Int
    /// 押した段ボール（前の位置 → 後の位置）。
    let pushedBox: (from: CatIcePoint, to: CatIcePoint)?
    /// ラグで止まったか。
    let stoppedOnRug: Bool

    /// 盤が何も変わらない手（壁に向かって押しただけ）。手数に数えない。
    var isNoOp: Bool { distance == 0 && pushedBox == nil }

    static func == (lhs: CatIceSlide, rhs: CatIceSlide) -> Bool {
        lhs.state == rhs.state && lhs.distance == rhs.distance && lhs.stoppedOnRug == rhs.stoppedOnRug
            && lhs.pushedBox?.from == rhs.pushedBox?.from && lhs.pushedBox?.to == rhs.pushedBox?.to
    }
}

/// 滑る規則。
///
/// - 猫は向いた方へ、家具・盤の端・段ボールにぶつかるまで止まらずに滑る。
/// - ラグのマスに入ったら、そこで止まる。
/// - ごはん皿のマスは床と同じく通り過ぎる（止まったときだけクリア）。
/// - 段ボールにぶつかると猫はその手前で止まり、段ボールは 1 マスだけ押される。
///   押した先が床かラグで空いているときだけ動く（家具・端・別の段ボール・ごはん皿の上には押せない）。
enum CatIceRules {
    static func slide(_ state: CatIceState, _ direction: CatIceDirection, in stage: CatIceStage) -> CatIceSlide {
        var cat = state.cat
        var boxes = state.boxes
        var distance = 0
        var pushed: (from: CatIcePoint, to: CatIcePoint)?
        var onRug = false
        while true {
            let next = cat.moved(direction)
            let tile = stage.tile(at: next)
            if tile == .furniture { break }
            if boxes.contains(next) {
                let beyond = next.moved(direction)
                let beyondTile = stage.tile(at: beyond)
                if (beyondTile == .floor || beyondTile == .rug) && !boxes.contains(beyond) {
                    boxes.remove(next)
                    boxes.insert(beyond)
                    pushed = (next, beyond)
                }
                break
            }
            cat = next
            distance += 1
            if tile == .rug {
                onRug = true
                break
            }
        }
        return CatIceSlide(state: CatIceState(cat: cat, boxes: boxes), distance: distance,
                           pushedBox: pushed, stoppedOnRug: onRug)
    }

    static func isCleared(_ state: CatIceState, in stage: CatIceStage) -> Bool {
        state.cat == stage.dish
    }

    /// 最短手数との比較の★（3: 最短、2: 最短 +3 手まで、1: それ以上）。
    static func stars(moves: Int, par: Int) -> Int {
        if moves <= par { return 3 }
        if moves <= par + 3 { return 2 }
        return 1
    }
}
