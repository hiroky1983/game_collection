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

    @Test("10〜12 面ある")
    func stageCount() {
        #expect((10...12).contains(CatJamStages.count))
    }

    @Test("全面: 盤が読め、ソルバーで解け、最短手数が表と一致し、その手順を盤の規則で指し直すとクリアになる",
          arguments: Array(1...CatJamStages.count))
    func everyStageIsSolvable(stage: Int) throws {
        let board = CatJamStages.board(stage)
        let solution = try #require(CatJamSolver.solve(board), "ステージ \(stage) が解けない")
        #expect(solution.count == CatJamStages.minimumMoves(stage), "ステージ \(stage) の最短手数が表と違う")
        var replay = board
        for move in solution {
            replay = try #require(replay.applying(move), "ステージ \(stage) の手 \(move) が盤の規則で指せない")
        }
        #expect(replay.isCleared)
    }

    @Test("小さい盤（1〜5 面）は、A* の最短手数が素直な幅優先と一致する", arguments: Array(1...5))
    func aStarMatchesBreadthFirst(stage: Int) {
        let board = CatJamStages.board(stage)
        #expect(CatJamSolver.minimumMoves(board) == breadthFirstMinimum(board))
    }

    @Test("ぐっすり猫の盤も、A* と幅優先が一致する（起きるまで待つ手が要る盤）")
    func aStarMatchesBreadthFirstWithSleeper() throws {
        // 黒は左の壁のドアの前で寝ている（3 手目が終わるまで動かない）。寝ていなければ 2 手（サバ白・黒が 1 手ずつ）だが、
        // サバ白を先に出すと動ける猫がいなくなるので、サバ白で 2 手時間をつぶしてから出し、起きた黒を出す＝4 手。
        let board = try #require(CatJamBoard.parse(["gg..", "....", "kk.."],
                                                   doors: [CatJamDoor(.right, 0, width: 1, .gray), CatJamDoor(.left, 2, width: 1, .kuro)],
                                                   sleepers: [CatJamCell(row: 2, column: 0): 3]))
        #expect(CatJamSolver.minimumMoves(board) == 4)
        #expect(breadthFirstMinimum(board) == 4)
    }

    @Test("詰めた表に収まらない大きな盤（壁沿い 9 マス以上）は、間違った答えを返さず諦める")
    func solverRefusesOversizedBoards() throws {
        let wide = try #require(CatJamBoard.parse(["kk.......", "........."], doors: [CatJamDoor(.up, 7, width: 2, .kuro)]))
        #expect(CatJamSolver.solve(wide) == nil)
    }

    @Test("易 → 難: 盤は大きくなっていき、どの面も猫どうしの譲り合いが要る")
    func difficultyRises() {
        let first = CatJamStages.board(1), last = CatJamStages.board(CatJamStages.count)
        #expect(first.width * first.height < last.width * last.height)
        #expect(CatJamStages.minimumMoves(1) < CatJamStages.minimumMoves(CatJamStages.count))
        for stage in 1...CatJamStages.count {
            let board = CatJamStages.board(stage)
            // 盤は 6×6 まで（iPhone SE でも 1 マス 40pt を確保するため）。
            #expect(board.width <= 6 && board.height <= 6)
            // 猫を 1 匹ずつ出すだけの手数（ほかの猫がいないとき）より、最短手数が多い。
            let independent = CatJamSolver.independentMoves(board) ?? .max
            #expect(CatJamStages.minimumMoves(stage) > independent, "ステージ \(stage) は譲り合いが要らない")
        }
    }

    @Test("4 色から始め、5 色以上の面がある（首輪の目印が出る）。ぐっすり猫は最後の 2 面だけ")
    func coatsAndGimmicks() {
        #expect(CatJamStages.board(1).coatCount <= 4)
        #expect((1...CatJamStages.count).contains { CatJamStages.board($0).coatCount >= CatJamArt.charmCoatThreshold })
        for stage in 1...CatJamStages.count where stage <= CatJamStages.count - 2 {
            #expect(CatJamStages.board(stage).latestWake == 0, "ステージ \(stage) にぐっすり猫がいる")
        }
        #expect(CatJamStages.board(CatJamStages.count).latestWake > 0)
        #expect(CatJamStages.board(CatJamStages.count - 1).latestWake > 0)
    }

    @Test("ぐっすり猫の面は、寝ていなければもっと短く解ける（仕掛けが効いている）",
          arguments: [CatJamStages.count - 1, CatJamStages.count])
    func sleeperMatters(stage: Int) throws {
        let spec = CatJamStages.spec(stage)
        let awake = try #require(CatJamBoard.parse(spec.rows, doors: spec.doors))
        let withoutSleep = try #require(CatJamSolver.minimumMoves(awake))
        #expect(withoutSleep < spec.minimumMoves)
    }
}
