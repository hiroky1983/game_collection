import Testing
@testable import GameCatSnake

/// 手順の文字列（U 上・D 下・L 左・R 右）を向きに直す。
func catSnakeMoves(_ text: String) -> [CatSnakeDirection] {
    text.map { char in
        switch char {
        case "U": .up
        case "D": .down
        case "L": .left
        default: .right
        }
    }
}

@Suite("のびーるねこの規則")
struct CatSnakeRulesTests {
    /// 3×4 の小部屋。頭 A は (1,1)、胴は下へ B・C。
    private let room = CatSnakeStage(rows: [
        "#o..",
        ".A..",
        ".B.p",
        ".C..",
    ])!

    @Test("文字の盤を読む（家具・おやつ・頭からしっぽの順）")
    func parse() {
        #expect(room.width == 4 && room.height == 4)
        #expect(room.blocked == [0])
        #expect(room.treats == [1: .niboshi, 11: .pouch])
        #expect(room.body == [5, 9, 13])
    }

    @Test("形の崩れた盤は読まない（行の長さ違い・胴の飛び・A が無い・知らない文字）")
    func rejectMalformed() {
        #expect(CatSnakeStage(rows: ["A.", "..."]) == nil)
        #expect(CatSnakeStage(rows: ["A.B", "..."]) == nil)
        #expect(CatSnakeStage(rows: ["BC.", "..."]) == nil)
        #expect(CatSnakeStage(rows: ["AB.", "AC."]) == nil)
        #expect(CatSnakeStage(rows: ["AB?", "..."]) == nil)
        #expect(CatSnakeStage(rows: ["ABA", "..."]) == nil)
    }

    @Test("頭が 1 マス進み、胴がついてくる（長さは変わらない）")
    func moveFollows() throws {
        let next = try CatSnakeRules.move(room.initialState, .right, in: room).get()
        #expect(next.body == [6, 5, 9])
        #expect(next.treats.count == 2)
    }

    @Test("おやつを食べると胴が 1 マス伸び、しっぽはその場に残る")
    func eatGrows() throws {
        let next = try CatSnakeRules.move(room.initialState, .up, in: room).get()
        #expect(next.body == [1, 5, 9, 13])
        #expect(next.treats == [11: .pouch])
    }

    @Test("壁・家具・自分の胴（しっぽの先も）には入れない")
    func blocked() throws {
        // 胴へ戻る向き。
        #expect(CatSnakeRules.move(room.initialState, .down, in: room) == .failure(.body))
        // 家具: (0,0) の家具へは (0,1) から上。
        let left = try CatSnakeRules.move(room.initialState, .left, in: room).get()
        #expect(CatSnakeRules.move(left, .up, in: room) == .failure(.furniture))
        // 壁: 左端からさらに左。
        #expect(CatSnakeRules.move(left, .left, in: room) == .failure(.wall))
        // しっぽの先: 輪になって頭のすぐ隣にしっぽが来ても、入れない（動く前のしっぽのマスも胴のうち）。
        let loop = CatSnakeStage(rows: [
            "AB",
            "DC",
        ])!
        #expect(CatSnakeRules.move(loop.initialState, .down, in: loop) == .failure(.body))
        #expect(CatSnakeRules.isStuck(loop.initialState, in: loop) == false, "おやつが無ければクリア扱いで詰みではない")
    }

    @Test("おやつが残っていて進める向きが無ければ詰み")
    func stuck() {
        let corner = CatSnakeStage(rows: [
            "AB.",
            "DCo",
        ])!
        #expect(CatSnakeRules.legalMoves(corner.initialState, in: corner).isEmpty)
        #expect(CatSnakeRules.isStuck(corner.initialState, in: corner))
        #expect(!CatSnakeRules.isCleared(corner.initialState))
    }

    @Test("全部食べたらクリア")
    func cleared() throws {
        var state = room.initialState
        for direction in catSnakeMoves("URRDD") {
            state = try CatSnakeRules.move(state, direction, in: room).get()
        }
        #expect(state.head == 11)
        #expect(CatSnakeRules.isCleared(state))
        #expect(state.body.count == 5)
    }
}

@Suite("のびーるねこの探索")
struct CatSnakeSolverTests {
    @Test("解ける盤は最短の手順を返し、その手順を規則どおり再生するとクリアになる")
    func solvesShortest() throws {
        let room = try #require(CatSnakeStage(rows: [
            "#o..",
            ".A..",
            ".B.p",
            ".C..",
        ]))
        let solution = try #require(CatSnakeSolver.solve(room))
        #expect(solution.moves.count == 5)   // 上で煮干し → 右右下下でとろ〜り
        var state = room.initialState
        for direction in solution.moves {
            state = try CatSnakeRules.move(state, direction, in: room).get()
        }
        #expect(CatSnakeRules.isCleared(state))
    }

    @Test("届かないおやつがある盤は解けない")
    func unreachable() {
        let room = CatSnakeStage(rows: [
            "A..#o",
            "B..#.",
            "C..##",
        ])!
        #expect(CatSnakeSolver.solve(room) == nil)
    }

    @Test("食べる順番を間違えると自分の体でふさがる盤（順番が解きどころ）")
    func orderMatters() throws {
        // 行き止まりの奥（上の段）の煮干しを先に食べると、伸びた体で出口をふさいで戻れない。右下を先に食べる。
        let room = try #require(CatSnakeStage(rows: [
            "#o##",
            "CBA.",
            "...o",
        ]))
        #expect(CatSnakeSolver.solve(room) != nil)
        var state = room.initialState
        for direction in catSnakeMoves("DLUU") {
            state = try CatSnakeRules.move(state, direction, in: room).get()
        }
        #expect(state.treats.count == 1)
        #expect(CatSnakeRules.isStuck(state, in: room), "奥を先に食べると詰む")
        #expect(CatSnakeSolver.solve(room, from: state) == nil)
    }
}

@Suite("のびーるねこのステージ")
struct CatSnakeStageBankTests {
    @Test("10 ステージ前後で、全部読めて、6×6〜9×9 の部屋に収まる")
    func shapes() throws {
        #expect((8...12).contains(CatSnakeStageBank.stageCount))
        for stage in 1...CatSnakeStageBank.stageCount {
            let room = try #require(CatSnakeStage(rows: CatSnakeStageBank.entry(stage).rows), "ステージ \(stage) が読めない")
            #expect((6...9).contains(room.width) && (6...9).contains(room.height), "ステージ \(stage) の大きさ")
            #expect(!room.treats.isEmpty && !room.blocked.isEmpty, "ステージ \(stage) におやつと家具がある")
            #expect(CatSnakeSolver.fits(room), "ステージ \(stage) は探索の大きさに収まる")
        }
    }

    @Test("易→難: 部屋の広さ・おやつの数・最短手数がおおむね増えていく")
    func difficultyRises() {
        let rooms = (1...CatSnakeStageBank.stageCount).map(CatSnakeStageBank.stage)
        for (a, b) in zip(rooms, rooms.dropFirst()) {
            #expect(a.cellCount <= b.cellCount)
            #expect(a.treats.count <= b.treats.count)
        }
        let first = CatSnakeStageBank.entry(1).solution.count
        let last = CatSnakeStageBank.entry(CatSnakeStageBank.stageCount).solution.count
        #expect(first < last)
    }

    @Test("書いてある最短手順を再生すると、どのステージもクリアになる", arguments: 1...10)
    func storedSolutionClears(stage: Int) throws {
        let room = CatSnakeStageBank.stage(stage)
        var state = room.initialState
        for direction in catSnakeMoves(CatSnakeStageBank.entry(stage).solution) {
            state = try CatSnakeRules.move(state, direction, in: room).get()
        }
        #expect(CatSnakeRules.isCleared(state), "ステージ \(stage) の手順でおやつが残る")
    }

    @Test("探索で全ステージが解け、最短手数は書いてある手順と同じ", arguments: 1...10)
    func solverAgrees(stage: Int) throws {
        let room = CatSnakeStageBank.stage(stage)
        let solution = try #require(CatSnakeSolver.solve(room), "ステージ \(stage) が解けない")
        #expect(solution.moves.count == CatSnakeStageBank.entry(stage).solution.count)
    }

    @Test("近いおやつから素直に食べる人は、後半のステージで詰む（食べる順番が解きどころ）")
    func greedyGetsStuck() {
        // 毎回「胴をよけて一番近いおやつ」へ最短で向かう人。後半（6〜10）の大半はこれだと途中で詰む。
        let stuck = (6...CatSnakeStageBank.stageCount).filter { stage in
            let room = CatSnakeStageBank.stage(stage)
            var state = room.initialState
            while !CatSnakeRules.isCleared(state) {
                guard let next = Self.eatNearest(state, in: room) else { return true }
                state = next
            }
            return false
        }
        #expect(stuck.count >= 3, "近い順に食べても解けてしまう: 詰んだのは \(stuck)")
        // ステージ 1 は近い順でも解ける（最初は素直に遊べる）。
        var first = CatSnakeStageBank.stage(1).initialState
        while !CatSnakeRules.isCleared(first), let next = Self.eatNearest(first, in: CatSnakeStageBank.stage(1)) { first = next }
        #expect(CatSnakeRules.isCleared(first))
    }

    /// 一番早く口に入るおやつ（胴の動きも数えた最短）を食べた直後の盤。どのおやつにも届かなければ nil。
    /// 先のことは考えず、目の前で一番近いものから食べる人の見立て。
    static func eatNearest(_ start: CatSnakeState, in room: CatSnakeStage) -> CatSnakeState? {
        var queue = [start]
        var seen: Set<[Int]> = [start.body]
        var index = 0
        while index < queue.count {
            let state = queue[index]
            index += 1
            for direction in CatSnakeDirection.allCases {
                guard case .success(let next) = CatSnakeRules.move(state, direction, in: room) else { continue }
                if next.treats.count < state.treats.count { return next }
                if seen.insert(next.body).inserted { queue.append(next) }
            }
        }
        return nil
    }
}
