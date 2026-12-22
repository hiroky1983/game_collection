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

    @Test("難しさの幅を見る 5 面あり、番号が 1 から順に並ぶ（会長 2026-12-19: 60 面は一旦要らない）")
    func stageCount() {
        #expect(CatJamStages.count == 5)
        #expect(CatJamStages.all.map(\.number) == Array(1...5))
    }

    @Test("全面: 盤が読め、ソルバーで解け、最短手数が表と一致し、その手順を盤の規則で指し直すとクリアになる",
          arguments: Array(1...5))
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

    @Test("小さい盤（4×4・10 手）は、A* の最短手数が素直な幅優先と一致する")
    func aStarMatchesBreadthFirst() throws {
        // 2026-12-19 版の 1 面（いまの面は 6×6 からで、幅優先では重い）。
        let board = try #require(CatJamBoard.parse([".gg#", ".kk.", ".KK.", "...."],
                                                   doors: [CatJamDoor(.up, 1, width: 2, .kuro), CatJamDoor(.down, 1, width: 2, .gray)]))
        #expect(CatJamSolver.minimumMoves(board) == 10)
        #expect(breadthFirstMinimum(board) == 10)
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

    @Test("詰めた表に収まらない大きな盤（壁沿い 17 マス以上）は、間違った答えを返さず諦める")
    func solverRefusesOversizedBoards() throws {
        let wide = try #require(CatJamBoard.parse(["kk...............", "................."],
                                                  doors: [CatJamDoor(.up, 15, width: 2, .kuro)]))
        #expect(CatJamSolver.solve(wide) == nil)
    }

    @Test("盤は 10×10 まで（会長 2026-12-20: 8×8 だと少ない）、どの面も猫どうしの譲り合いが要る", arguments: Array(1...5))
    func boardsNeedYielding(stage: Int) {
        let spec = CatJamStages.stage(stage)
        let board = spec.board
        #expect(board.width <= 10 && board.height <= 10)
        // 猫を 1 匹ずつ出すだけの手数（ほかの猫がいないとき）より、最短手数が多い。
        let independent = CatJamSolver.independentMoves(board) ?? .max
        #expect(spec.minimumMoves > independent, "ステージ \(stage) は譲り合いが要らない")
    }

    @Test("易 → 難: 面を追うごとに最短手数が伸び、部屋は居間・縁側・お座敷の順。1 面目から考えどころがあり、おしまいは 45 手以上")
    func difficultyRises() {
        let all = CatJamStages.all
        // 面を追うごとに盤そのものが大きくなる（会長 2026-12-19: 盤面が同じ大きさなのが気になる）。
        let areas = all.map { $0.board.width * $0.board.height }
        #expect(zip(areas, areas.dropFirst()).allSatisfy { $0 < $1 }, "盤が面ごとに大きくなっていない: \(areas)")
        let minimums = all.map(\.minimumMoves)
        #expect(zip(minimums, minimums.dropFirst()).allSatisfy { $0 < $1 }, "最短手数が面ごとに伸びていない: \(minimums)")
        let rooms = all.map(\.room.rawValue)
        #expect(rooms == rooms.sorted() && Set(rooms) == Set(CatJamRoom.allCases.map(\.rawValue)))
        #expect(CatJamStages.roomFirstStages.map { CatJamRoom(stage: $0).rawValue } == CatJamRoom.allCases.map(\.rawValue))
        #expect(all.allSatisfy { !$0.isRest })
        // 1 面目から考えどころがある（会長 QA 2026-12-18: 易しすぎてテストにならない）。おしまいは 45 手以上。
        #expect((18...28).contains(minimums.first!), "1 面目は 20 手ほど")
        #expect(minimums.last! >= 45, "おしまいの面は 45 手以上")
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
        // 毛色は 1 面で始め少なく、首輪の目印が出る面がある。
        #expect(CatJamStages.stage(1).board.coatCount <= 4)
        #expect(CatJamStages.all.contains { $0.board.coatCount >= CatJamArt.charmCoatThreshold })
    }

    @Test("ぐっすり猫の面は、寝ていなければ解き方が変わる（仕掛けが効いている）", arguments: [2])
    func sleeperMatters(stage: Int) throws {
        let spec = CatJamStages.stage(stage)
        let awake = try #require(CatJamBoard.parse(spec.rows, doors: spec.doors))
        let withoutSleep = try #require(CatJamSolver.minimumMoves(awake))
        #expect(withoutSleep < spec.minimumMoves)
    }
}
