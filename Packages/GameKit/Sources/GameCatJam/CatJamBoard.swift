import Foundation

/// 猫の毛色（会長の猫の色違い）。並びは盤の文字の `g k c h t b` と同じ。2 色以上の盤では首輪の目印を出す（色が近くても形で見分けられる）。
enum CatJamCoat: Int, CaseIterable, Hashable, Sendable {
    /// サバ白（会長の猫そのままの毛色）。
    case gray
    case kuro
    case cream
    case choco
    /// 茶トラ（5 色目）。
    case chatora
    /// ブルー（6 色目）。
    case blue

    /// 盤の文字（小文字。大文字でも同じ毛色＝隣り合う同じ毛色の猫を書き分ける用）。
    var letter: Character {
        switch self {
        case .gray: "g"
        case .kuro: "k"
        case .cream: "c"
        case .choco: "h"
        case .chatora: "t"
        case .blue: "b"
        }
    }

    init?(letter: Character) {
        guard let coat = Self.allCases.first(where: { $0.letter == Character(letter.lowercased()) }) else { return nil }
        self = coat
    }
}

/// 猫の向き（寝そべった体の向き）。向きは変わらない。
enum CatJamAxis: Hashable, Sendable {
    case horizontal, vertical
}

/// 上下左右。猫の滑る向きと、扉のある壁（`.up` = 上の壁）の両方に使う。
enum CatJamDirection: CaseIterable, Hashable, Sendable {
    case up, down, left, right

    var rowStep: Int { self == .up ? -1 : (self == .down ? 1 : 0) }
    var columnStep: Int { self == .left ? -1 : (self == .right ? 1 : 0) }
    /// 上下の壁か（扉の位置は列で数える）。
    var isVertical: Bool { self == .up || self == .down }

    var opposite: CatJamDirection {
        switch self {
        case .up: .down
        case .down: .up
        case .left: .right
        case .right: .left
        }
    }
}

/// マス（行・列。0 始まり、左上が原点）。
struct CatJamCell: Hashable, Sendable {
    let row: Int
    let column: Int

    func moved(_ direction: CatJamDirection, by count: Int = 1) -> CatJamCell {
        CatJamCell(row: row + direction.rowStep * count, column: column + direction.columnStep * count)
    }
}

/// 猫 1 匹（ふつうは 2 マス、子ねこは 1 マス）。置き場所は `CatJamBoard.positions` が持つ。
struct CatJamCat: Identifiable, Hashable, Sendable {
    let id: Int
    let coat: CatJamCoat
    /// 体の向き（子ねこは 1 マスなので横で持つ。向きは意味を持たない）。
    let axis: CatJamAxis
    /// ぐっすり寝ている猫は、盤全体でこの手数が指されるまで動かない（0 なら最初から起きている）。
    let wakeAfter: Int
    /// 体のマス数（2 = おとなの猫・1 = 子ねこ）。
    let length: Int

    init(id: Int, coat: CatJamCoat, axis: CatJamAxis, wakeAfter: Int, length: Int = CatJamBoard.catLength) {
        self.id = id
        self.coat = coat
        self.axis = axis
        self.wakeAfter = wakeAfter
        self.length = length
    }

    var isKitten: Bool { length == 1 }
}

/// 壁の猫ドア。`side` の壁の `offset` マス目（上下の壁なら列、左右の壁なら行）から `width` マスぶん開いている。
/// 同じ毛色の猫が、体の幅がドアの中に収まる向き・位置でドアへ滑ってくると外へ出る（会長 2026-12-20:
/// 幅 2 ののれんに幅 1 の体が入らないのは分かりにくい。それまでは幅がぴったりのときだけ出られた）。
struct CatJamDoor: Hashable, Sendable {
    let side: CatJamDirection
    let offset: Int
    let width: Int
    let coat: CatJamCoat

    init(_ side: CatJamDirection, _ offset: Int, width: Int, _ coat: CatJamCoat) {
        self.side = side
        self.offset = offset
        self.width = width
        self.coat = coat
    }

    /// 壁沿いに `low` マス目から `span` マスぶんの体が、このドアの中に収まるか。
    func covers(low: Int, span: Int) -> Bool {
        offset <= low && low + span <= offset + width
    }
}

/// 1 手 = 1 匹を 1 方向へ `distance` マス滑らせる（何マスでも 1 手）。
/// ぶつかるまでの距離（`reach`）より 1 多い手は「壁を抜けて外へ出る」手で、ドアが合うときだけ指せる。
struct CatJamMove: Hashable, Sendable {
    let cat: Int
    let direction: CatJamDirection
    let distance: Int
}

/// ねこのおでかけの盤。床のマスに猫（2 マス・子ねこは 1 マス）と動かない家具が置かれ、壁に毛色つきの猫ドア（のれん）がある。
/// 全員外へ出たらクリア。
///
/// 変わるのは `positions`（猫の左上のマス。外へ出たら nil）と `turn`（指した手数。ぐっすり猫が起きる判定に使う）だけ。
struct CatJamBoard: Hashable, Sendable {
    static let catLength = 2

    let width: Int
    let height: Int
    let furniture: Set<CatJamCell>
    let cats: [CatJamCat]
    let doors: [CatJamDoor]
    private(set) var positions: [CatJamCell?]
    private(set) var turn = 0

    init(width: Int, height: Int, furniture: Set<CatJamCell>, cats: [CatJamCat], doors: [CatJamDoor],
         positions: [CatJamCell?]) {
        self.width = width
        self.height = height
        self.furniture = furniture
        self.cats = cats
        self.doors = doors
        self.positions = positions
    }

    var isCleared: Bool { positions.allSatisfy { $0 == nil } }
    var remainingCats: Int { positions.count { $0 != nil } }
    /// 盤に出てくる毛色の数（2 色以上なら首輪の目印を出す）。
    var coatCount: Int { Set(cats.map(\.coat)).count }
    /// いちばん遅く起きる猫の起きる手数（ソルバーの状態は手数をここで頭打ちにする）。
    var latestWake: Int { cats.map(\.wakeAfter).max() ?? 0 }

    func isAwake(_ cat: Int) -> Bool { turn >= cats[cat].wakeAfter }
    /// 起きるまであと何手か（起きていれば 0）。
    func turnsUntilAwake(_ cat: Int) -> Int { max(0, cats[cat].wakeAfter - turn) }

    /// `cat` が左上 `origin` にいるときのマス（猫は 2 マス・子ねこは 1 マス）。
    func cells(of cat: Int, at origin: CatJamCell) -> [CatJamCell] {
        if cats[cat].isKitten { return [origin] }
        return cats[cat].axis == .horizontal ? [origin, origin.moved(.right)] : [origin, origin.moved(.down)]
    }

    /// 置き場所（と手数）を差し替えた盤。形が合わない（重なる・はみ出す）なら nil。中断データ・「戻す」の復元に使う。
    func with(positions newPositions: [CatJamCell?], turn newTurn: Int) -> CatJamBoard? {
        guard newPositions.count == cats.count, newTurn >= 0 else { return nil }
        var next = self
        next.positions = newPositions
        next.turn = newTurn
        return next.occupancy() == nil ? nil : next
    }

    func cells(of cat: Int) -> [CatJamCell] {
        guard let origin = positions[cat] else { return [] }
        return cells(of: cat, at: origin)
    }

    func contains(_ cell: CatJamCell) -> Bool {
        (0..<height).contains(cell.row) && (0..<width).contains(cell.column)
    }

    /// マスごとの持ち主（-1 空き・-2 家具・0 以上は猫）。重なり・はみ出しがあれば nil（盤として不正）。
    func occupancy() -> [Int]? {
        var grid = Array(repeating: -1, count: width * height)
        for cell in furniture {
            guard contains(cell) else { return nil }
            grid[cell.row * width + cell.column] = -2
        }
        for index in cats.indices {
            for cell in cells(of: index) {
                guard contains(cell), grid[cell.row * width + cell.column] == -1 else { return nil }
                grid[cell.row * width + cell.column] = index
            }
        }
        return grid
    }

    /// `cat` が `direction` へ何マス滑れるか（ほかの猫・家具・壁の手前まで）。
    func reach(_ cat: Int, _ direction: CatJamDirection, grid: [Int]) -> Int {
        guard let origin = positions[cat] else { return 0 }
        var count = 0
        while true {
            let next = cells(of: cat, at: origin.moved(direction, by: count + 1))
            let free = next.allSatisfy { cell in
                guard contains(cell) else { return false }
                let owner = grid[cell.row * width + cell.column]
                return owner == -1 || owner == cat
            }
            guard free else { return count }
            count += 1
        }
    }

    /// `cat` が `direction` へ滑りきったとき、そこが壁で、合うドアがあるならそのドア。
    func exitDoor(_ cat: Int, _ direction: CatJamDirection, grid: [Int]) -> CatJamDoor? {
        guard let origin = positions[cat] else { return nil }
        let stop = origin.moved(direction, by: reach(cat, direction, grid: grid))
        let body = cells(of: cat, at: stop)
        // 滑りきった先が壁（もう 1 歩で盤の外）でなければ、猫か家具にぶつかって止まっている。
        guard cells(of: cat, at: stop.moved(direction)).contains(where: { !contains($0) }) else { return nil }
        let span = direction.isVertical ? Set(body.map(\.column)) : Set(body.map(\.row))
        let low = span.min() ?? 0
        return doors.first { door in
            door.side == direction && door.coat == cats[cat].coat && door.covers(low: low, span: span.count)
        }
    }

    func exitDoor(_ cat: Int, _ direction: CatJamDirection) -> CatJamDoor? {
        guard let grid = occupancy() else { return nil }
        return exitDoor(cat, direction, grid: grid)
    }

    /// 滑らせた盤。動けない・寝ている・合うドアのない「外へ出る」手なら nil。
    func applying(_ move: CatJamMove) -> CatJamBoard? {
        guard cats.indices.contains(move.cat), let origin = positions[move.cat], isAwake(move.cat),
              move.distance > 0, let grid = occupancy() else { return nil }
        let limit = reach(move.cat, move.direction, grid: grid)
        var next = self
        if move.distance <= limit {
            next.positions[move.cat] = origin.moved(move.direction, by: move.distance)
        } else if move.distance == limit + 1, exitDoor(move.cat, move.direction, grid: grid) != nil {
            next.positions[move.cat] = nil
        } else {
            return nil
        }
        next.turn += 1
        return next
    }

    /// 今の盤で指せる手（起きている猫それぞれの、4 方向の動ける幅の全部と、外へ出る手）。
    func legalMoves() -> [CatJamMove] {
        guard let grid = occupancy() else { return [] }
        var moves: [CatJamMove] = []
        for index in cats.indices where positions[index] != nil && isAwake(index) {
            for direction in CatJamDirection.allCases {
                let limit = reach(index, direction, grid: grid)
                for distance in stride(from: 1, through: limit, by: 1) {
                    moves.append(CatJamMove(cat: index, direction: direction, distance: distance))
                }
                if exitDoor(index, direction, grid: grid) != nil {
                    moves.append(CatJamMove(cat: index, direction: direction, distance: limit + 1))
                }
            }
        }
        return moves
    }

    /// 盤を文字で読む。`.` が空き、`#` が家具、`g k c h t b`（大文字も可）が猫の毛色（同じ文字の隣り合う 2 マスで 1 匹、
    /// ぽつんと 1 マスなら子ねこ）。隣り合う同じ毛色の猫は大文字と小文字で書き分ける。`sleepers` は猫のマスのどれか → 起きる手数。
    /// 形が不正（3 マス以上のつながり・ドアが壁からはみ出す・重なる・毛色のドアが無い猫がいる）なら nil。
    static func parse(_ rows: [String], doors: [CatJamDoor], sleepers: [CatJamCell: Int] = [:]) -> CatJamBoard? {
        let height = rows.count
        guard height > 0, let width = rows.first?.count, width > 0, rows.allSatisfy({ $0.count == width }) else { return nil }
        let grid = rows.map(Array.init)
        var furniture: Set<CatJamCell> = []
        var seen: Set<CatJamCell> = []
        var cats: [CatJamCat] = []
        var positions: [CatJamCell?] = []
        for row in 0..<height {
            for column in 0..<width {
                let letter = grid[row][column]
                let cell = CatJamCell(row: row, column: column)
                if letter == "." { continue }
                if letter == "#" { furniture.insert(cell); continue }
                guard !seen.contains(cell) else { continue }
                guard let coat = CatJamCoat(letter: letter) else { return nil }
                // 同じ文字のつながり（4 近傍）が 2 マスで猫 1 匹、1 マスで子ねこ 1 匹。
                var component: [CatJamCell] = [cell]
                var stack = [cell]
                seen.insert(cell)
                while let current = stack.popLast() {
                    for direction in CatJamDirection.allCases {
                        let next = current.moved(direction)
                        guard (0..<height).contains(next.row), (0..<width).contains(next.column),
                              grid[next.row][next.column] == letter, seen.insert(next).inserted else { continue }
                        component.append(next)
                        stack.append(next)
                    }
                }
                guard (1...catLength).contains(component.count) else { return nil }
                let origin = component.min { ($0.row, $0.column) < ($1.row, $1.column) }!
                let axis: CatJamAxis = component.allSatisfy { $0.row == origin.row } ? .horizontal : .vertical
                let wake = component.compactMap { sleepers[$0] }.first ?? 0
                cats.append(CatJamCat(id: cats.count, coat: coat, axis: axis, wakeAfter: wake, length: component.count))
                positions.append(origin)
            }
        }
        guard !cats.isEmpty else { return nil }
        // ぐっすり猫の指定は、どれも猫のマスを指している（空きや家具を指す書き間違いを黙って捨てない）。
        let catCells = Set(cats.indices.flatMap { index in
            positions[index].map { origin in
                cats[index].isKitten ? [origin]
                    : (cats[index].axis == .horizontal ? [origin, origin.moved(.right)] : [origin, origin.moved(.down)])
            } ?? []
        })
        guard sleepers.keys.allSatisfy({ catCells.contains($0) }) else { return nil }
        // ドア: 壁の中に収まり、同じ壁で重ならない。猫のいる毛色には全部ドアがある。
        var used: [CatJamDirection: Set<Int>] = [:]
        for door in doors {
            let along = door.side.isVertical ? width : height
            guard (1...catLength).contains(door.width), door.offset >= 0, door.offset + door.width <= along else { return nil }
            for index in door.offset..<(door.offset + door.width) {
                guard used[door.side, default: []].insert(index).inserted else { return nil }
            }
        }
        let doorCoats = Set(doors.map(\.coat))
        guard cats.allSatisfy({ doorCoats.contains($0.coat) }) else { return nil }
        let board = CatJamBoard(width: width, height: height, furniture: furniture, cats: cats, doors: doors,
                                positions: positions)
        return board.occupancy() == nil ? nil : board
    }

    /// ソルバーの状態（猫ごとの置き場所・外なら -1、最後に頭打ちの手数）。
    var stateKey: [Int16] {
        var key = positions.map { cell -> Int16 in cell.map { Int16($0.row * width + $0.column) } ?? -1 }
        if latestWake > 0 { key.append(Int16(min(turn, latestWake))) }
        return key
    }
}
