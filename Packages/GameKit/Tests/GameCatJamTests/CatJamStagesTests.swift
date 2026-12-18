import Testing
@testable import GameCatJam

@Suite("ねこのおでかけのステージとソルバー")
struct CatJamStagesTests {
    /// 盤の規則（`CatJamBoard.legalMoves` / `applying`）だけで数える素直な幅優先（ソルバーの答え合わせ用）。
    private func breadthFirstMinimum(_ board: CatJamBoard, limit: Int = 600_000) -> Int? {
        if board.isCleared { return 0 }
        var seen: Set<[Int16]> = [board.stateKey]
        var frontier = [board]
        var depth = 0
        while !frontier.isEmpty {
            depth += 1
            var next: [CatJamBoard] = []
            for state in frontier {
                for move in state.legalMoves() {
                    guard let child = state.applying(move) else { continue }
                    if child.isCleared { return depth }
                    if seen.insert(child.stateKey).inserted { next.append(child) }
                }
            }
            if seen.count > limit { return nil }
            frontier = next
        }
        return nil
    }

    @Test("60 面あり、番号が 1 から順に並ぶ")
    func stageCount() {
        #expect(CatJamStages.count == 60)
        #expect(CatJamStages.all.map(\.number) == Array(1...60))
    }

    @Test("全面: 盤が読め、ソルバーで解け、最短手数が表と一致し、その手順を盤の規則で指し直すとクリアになる",
          arguments: Array(1...60))
    func everyStageIsSolvable(stage: Int) throws {
        let spec = CatJamStages.stage(stage)
        let board = try #require(CatJamBoard.parse(spec.rows, doors: spec.doors, sleepers: spec.sleepers),
                                 "ステージ \(stage) の盤が読めない")
        let solution = try #require(CatJamSolver.solve(board), "ステージ \(stage) が解けない")
        #expect(solution.count == spec.minimumMoves, "ステージ \(stage) の最短手数が表と違う")
        var replay = board
        for move in solution {
            replay = try #require(replay.applying(move), "ステージ \(stage) の手 \(move) が盤の規則で指せない")
        }
        #expect(replay.isCleared)
    }

    @Test("小さい盤（1〜4 面）は、A* の最短手数が素直な幅優先と一致する", arguments: Array(1...4))
    func aStarMatchesBreadthFirst(stage: Int) {
        let board = CatJamStages.stage(stage).board
        #expect(CatJamSolver.minimumMoves(board) == breadthFirstMinimum(board))
    }

    @Test("ぐっすり猫の盤も、A* と幅優先が一致する（起きるまで待つ手が要る盤）")
    func aStarMatchesBreadthFirstWithSleeper() throws {
        // 黒は左の壁ののれんの前で寝ている（3 手目が終わるまで動かない）。寝ていなければ 2 手（サバ白・黒が 1 手ずつ）だが、
        // サバ白を先に出すと動ける猫がいなくなるので、サバ白で 2 手時間をつぶしてから出し、起きた黒を出す＝4 手。
        let board = try #require(CatJamBoard.parse(["gg..", "....", "kk.."],
                                                   doors: [CatJamDoor(.right, 0, width: 1, .gray), CatJamDoor(.left, 2, width: 1, .kuro)],
                                                   sleepers: [CatJamCell(row: 2, column: 0): 3]))
        #expect(CatJamSolver.minimumMoves(board) == 4)
        #expect(breadthFirstMinimum(board) == 4)
    }

    @Test("子ねこのいる盤も、A* と幅優先が一致する")
    func aStarMatchesBreadthFirstWithKitten() throws {
        let board = try #require(CatJamBoard.parse(["t.k.", "..k.", "gg.."],
                                                   doors: [CatJamDoor(.right, 0, width: 1, .chatora), CatJamDoor(.down, 2, width: 1, .kuro),
                                                           CatJamDoor(.left, 2, width: 1, .gray)]))
        let minimum = try #require(CatJamSolver.minimumMoves(board))
        #expect(minimum == breadthFirstMinimum(board))
    }

    @Test("詰めた表に収まらない大きな盤（壁沿い 9 マス以上）は、間違った答えを返さず諦める")
    func solverRefusesOversizedBoards() throws {
        let wide = try #require(CatJamBoard.parse(["kk.......", "........."], doors: [CatJamDoor(.up, 7, width: 2, .kuro)]))
        #expect(CatJamSolver.solve(wide) == nil)
    }

    @Test("盤は 7×7 まで（iPhone SE でも 1 マスが指でつかめる大きさ）、どの面も猫どうしの譲り合いが要る", arguments: Array(1...60))
    func boardsNeedYielding(stage: Int) {
        let spec = CatJamStages.stage(stage)
        let board = spec.board
        #expect(board.width <= 7 && board.height <= 7)
        // 猫を 1 匹ずつ出すだけの手数（ほかの猫がいないとき）より、最短手数が多い。
        let independent = CatJamSolver.independentMoves(board) ?? .max
        #expect(spec.minimumMoves > independent, "ステージ \(stage) は譲り合いが要らない")
    }

    @Test("易 → 難: 部屋ごとに最短手数が伸び、各部屋のおしまいは始まりより難しい。ひと休みの面は前後より易しい")
    func difficultyRises() {
        let all = CatJamStages.all
        for room in CatJamRoom.allCases {
            let stages = all.filter { $0.room == room }
            #expect(stages.count == 20)
            let first = stages.first!.minimumMoves, last = stages.last!.minimumMoves
            #expect(first < last, "\(room) のおしまいが始まりより易しい")
        }
        // 部屋の平均の最短手数は、居間 < 縁側 < お座敷。
        let averages = CatJamRoom.allCases.map { room in
            Double(all.filter { $0.room == room }.map(\.minimumMoves).reduce(0, +)) / 20
        }
        #expect(averages == averages.sorted() && Set(averages).count == 3)
        for spec in all where spec.isRest {
            let before = all.first { $0.number == spec.number - 1 }
            #expect(before.map { spec.minimumMoves < $0.minimumMoves } ?? true, "ひと休みの \(spec.number) 面が前の面より易しくない")
        }
        // 1 面目から考えどころがある（会長 QA 2026-12-18: 易しすぎてテストにならない）。おしまいは 35 手以上。
        #expect((8...12).contains(all.first!.minimumMoves), "1 面目は 10 手前後")
        #expect(all.last!.minimumMoves >= 35, "60 面目は 35 手以上")
    }

    @Test("仕掛けは部屋ごと: 居間はのれんと猫だけ、縁側は全面にぐっすり猫、お座敷は全面に子ねこ")
    func gimmicksByRoom() {
        for spec in CatJamStages.all {
            let board = spec.board
            let kittens = board.cats.filter(\.isKitten).count
            switch spec.room {
            case .livingRoom:
                #expect(board.latestWake == 0 && kittens == 0, "居間の \(spec.number) 面に仕掛けがある")
            case .engawa:
                #expect(board.latestWake > 0, "縁側の \(spec.number) 面にぐっすり猫がいない")
                #expect(kittens == 0)
            case .zashiki:
                #expect(kittens > 0, "お座敷の \(spec.number) 面に子ねこがいない")
            }
        }
        // 毛色は 1 面で始め少なく、5 色以上の面がある（首輪の目印が出る）。
        #expect(CatJamStages.stage(1).board.coatCount <= 3)
        #expect(CatJamStages.all.contains { $0.board.coatCount >= CatJamArt.charmCoatThreshold })
    }

    @Test("ぐっすり猫の面は、寝ていなければ解き方が変わる（仕掛けが効いている）", arguments: [21, 30, 40])
    func sleeperMatters(stage: Int) throws {
        let spec = CatJamStages.stage(stage)
        let awake = try #require(CatJamBoard.parse(spec.rows, doors: spec.doors))
        let withoutSleep = try #require(CatJamSolver.minimumMoves(awake))
        #expect(withoutSleep < spec.minimumMoves)
    }
}
