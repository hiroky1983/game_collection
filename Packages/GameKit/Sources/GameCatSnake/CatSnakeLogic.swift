import Foundation

/// 盤の上下左右（1 スワイプ＝1 マス）。
enum CatSnakeDirection: Int, CaseIterable, Hashable, Sendable {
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
}

/// おやつの種類（見た目と読み上げだけが違い、どれも食べると 1 マス伸びる）。
enum CatSnakeTreat: Hashable, Sendable {
    /// 煮干し。
    case niboshi
    /// とろ〜りおやつの袋（液状おやつ）。
    case pouch
}

/// 動けなかった理由（盤は変えない）。
enum CatSnakeBump: Error, Hashable, Sendable {
    /// 部屋の外（壁）。
    case wall
    /// 家具のあるマス。
    case furniture
    /// 自分の胴（しっぽの先も含む）。
    case body
}

/// 1 ステージの部屋。マスは `y * width + x` の番号で持つ。
///
/// 文字の盤から作る: `.` 床・`#` 家具・`o` 煮干し・`p` とろ〜りおやつ・`A` 頭 → `B` `C` … の順に胴（最後の文字がしっぽ）。
struct CatSnakeStage: Hashable, Sendable {
    let width: Int
    let height: Int
    let blocked: Set<Int>
    let treats: [Int: CatSnakeTreat]
    /// 頭から順に、しっぽまで。
    let body: [Int]

    init(width: Int, height: Int, blocked: Set<Int>, treats: [Int: CatSnakeTreat], body: [Int]) {
        self.width = width
        self.height = height
        self.blocked = blocked
        self.treats = treats
        self.body = body
    }

    /// 文字の盤から作る。形が崩れていたら nil。
    init?(rows: [String]) {
        guard let first = rows.first, !first.isEmpty, rows.allSatisfy({ $0.count == first.count }) else { return nil }
        let width = first.count
        var blocked: Set<Int> = []
        var treats: [Int: CatSnakeTreat] = [:]
        var letters: [Character: Int] = [:]
        for (y, row) in rows.enumerated() {
            for (x, char) in row.enumerated() {
                let cell = y * width + x
                switch char {
                case ".": break
                case "#": blocked.insert(cell)
                case "o": treats[cell] = .niboshi
                case "p": treats[cell] = .pouch
                case "A"..."Z":
                    guard letters[char] == nil else { return nil }
                    letters[char] = cell
                default: return nil
                }
            }
        }
        // 胴は A から切れ目なく並び、隣り合うマスでつながっていること。
        let order = letters.keys.sorted()
        guard let head = order.first, head == "A",
              order.enumerated().allSatisfy({ index, char in char.asciiValue == 65 + UInt8(index) }) else { return nil }
        let body = order.compactMap { letters[$0] }
        for (a, b) in zip(body, body.dropFirst()) {
            let dist = abs(a % width - b % width) + abs(a / width - b / width)
            guard dist == 1 else { return nil }
        }
        self.init(width: width, height: rows.count, blocked: blocked, treats: treats, body: body)
    }

    var cellCount: Int { width * height }

    func point(_ cell: Int) -> (x: Int, y: Int) { (cell % width, cell / width) }

    /// `cell` から `direction` に 1 マス進んだマス。部屋の外なら nil。
    func neighbor(_ cell: Int, _ direction: CatSnakeDirection) -> Int? {
        let x = cell % width + direction.dx
        let y = cell / width + direction.dy
        guard (0..<width).contains(x), (0..<height).contains(y) else { return nil }
        return y * width + x
    }

    var initialState: CatSnakeState { CatSnakeState(body: body, treats: treats) }
}

/// 遊んでいる最中の盤（猫の胴の並びと、残りのおやつ）。
struct CatSnakeState: Hashable, Sendable {
    /// 頭から順に、しっぽまで。
    var body: [Int]
    var treats: [Int: CatSnakeTreat]

    var head: Int { body[0] }
}

/// のびーるねこの規則（ターン制のスネーク）。
///
/// - 1 手で頭が上下左右の 1 マスへ進み、胴は 1 マスずつ前の胴の位置へついていく。
/// - おやつのマスに入ったら食べて、しっぽはその場に残る（胴が 1 マス伸びる）。
/// - 壁・家具・自分の胴（しっぽの先も含む）には入れない。
/// - おやつを全部食べたらクリア。進めるマスが 1 つも無ければ詰み。
enum CatSnakeRules {
    /// 1 手進めた盤。進めなければ理由を返す（盤は変えない）。
    static func move(_ state: CatSnakeState, _ direction: CatSnakeDirection, in stage: CatSnakeStage)
        -> Result<CatSnakeState, CatSnakeBump> {
        guard let next = stage.neighbor(state.head, direction) else { return .failure(.wall) }
        if stage.blocked.contains(next) { return .failure(.furniture) }
        if state.body.contains(next) { return .failure(.body) }
        var result = state
        result.body.insert(next, at: 0)
        if result.treats.removeValue(forKey: next) == nil {
            result.body.removeLast()
        }
        return .success(result)
    }

    /// 進める向き。
    static func legalMoves(_ state: CatSnakeState, in stage: CatSnakeStage) -> [CatSnakeDirection] {
        CatSnakeDirection.allCases.filter {
            if case .success = move(state, $0, in: stage) { return true }
            return false
        }
    }

    static func isCleared(_ state: CatSnakeState) -> Bool { state.treats.isEmpty }

    /// おやつが残っているのに、どこへも進めない。
    static func isStuck(_ state: CatSnakeState, in stage: CatSnakeStage) -> Bool {
        !isCleared(state) && legalMoves(state, in: stage).isEmpty
    }
}

/// 全部のおやつを食べきる最短の手順を探す（幅優先探索）。状態は「胴の並び＋残りのおやつ」。
///
/// 胴は「頭のマス＋つながりの向き（2 ビットずつ）」に詰めて 64 ビットに入れる（頭 7 ビット＋胴 28 節まで）。
/// ステージは `CatSnakeSolver.fits` を満たす大きさにする（テストで全ステージを確かめる）。
enum CatSnakeSolver {
    struct Solution: Sendable {
        /// 最短の手順。
        let moves: [CatSnakeDirection]
        /// 調べた状態の数（難しさの目安）。
        let explored: Int
    }

    /// この探索で扱える大きさか（マス 128 未満・胴の長さ＋おやつが 29 以下・おやつ 32 個以下）。
    static func fits(_ stage: CatSnakeStage) -> Bool {
        stage.cellCount < 128 && stage.body.count + stage.treats.count <= 29 && stage.treats.count <= 32
    }

    private struct Key: Hashable {
        let body: UInt64
        let mask: UInt32
    }

    /// 解けなければ nil。`limit` を超える状態を調べたら打ち切って nil。
    static func solve(_ stage: CatSnakeStage, limit: Int = 3_000_000) -> Solution? {
        solve(stage, from: stage.initialState, limit: limit)
    }

    static func solve(_ stage: CatSnakeStage, from start: CatSnakeState, limit: Int = 3_000_000) -> Solution? {
        guard fits(stage) else { return nil }
        let treatCells = stage.treats.keys.sorted()
        var treatBit: [Int: UInt32] = [:]
        for (index, cell) in treatCells.enumerated() { treatBit[cell] = 1 << UInt32(index) }
        var startMask: UInt32 = 0
        for cell in start.treats.keys { startMask |= treatBit[cell] ?? 0 }
        if startMask == 0 { return Solution(moves: [], explored: 1) }

        var bodies: [[Int]] = [start.body]
        var masks: [UInt32] = [startMask]
        var parents: [Int32] = [-1]
        var steps: [UInt8] = [0]
        var seen: Set<Key> = [Key(body: pack(start.body, stage: stage), mask: startMask)]
        var cursor = 0
        while cursor < bodies.count {
            let body = bodies[cursor]
            let mask = masks[cursor]
            for direction in CatSnakeDirection.allCases {
                guard let next = stage.neighbor(body[0], direction),
                      !stage.blocked.contains(next), !body.contains(next) else { continue }
                var nextBody = body
                nextBody.insert(next, at: 0)
                var nextMask = mask
                if let bit = treatBit[next], mask & bit != 0 {
                    nextMask &= ~bit
                } else {
                    nextBody.removeLast()
                }
                guard seen.insert(Key(body: pack(nextBody, stage: stage), mask: nextMask)).inserted else { continue }
                bodies.append(nextBody)
                masks.append(nextMask)
                parents.append(Int32(cursor))
                steps.append(UInt8(direction.rawValue))
                if nextMask == 0 {
                    var path: [CatSnakeDirection] = []
                    var index = bodies.count - 1
                    while parents[index] >= 0 {
                        path.append(CatSnakeDirection(rawValue: Int(steps[index]))!)
                        index = Int(parents[index])
                    }
                    return Solution(moves: path.reversed(), explored: bodies.count)
                }
                if bodies.count > limit { return nil }
            }
            cursor += 1
        }
        return nil
    }

    /// 胴を 64 ビットに詰める（頭のマス 7 ビット＋前の節から見た向き 2 ビットずつ）。
    private static func pack(_ body: [Int], stage: CatSnakeStage) -> UInt64 {
        var value = UInt64(body[0])
        var shift: UInt64 = 7
        for (a, b) in zip(body, body.dropFirst()) {
            let code: UInt64
            switch b - a {
            case -stage.width: code = 0
            case stage.width: code = 1
            case -1: code = 2
            default: code = 3
            }
            value |= code << shift
            shift += 2
        }
        return value
    }
}
