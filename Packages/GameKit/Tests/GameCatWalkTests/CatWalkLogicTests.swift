import Testing
@testable import GameCatWalk

/// 3×3 の小さな盤（右下が家具・寝床は左上）。
///
///     S . .
///     . . .
///     . . #
private let small = CatWalkPuzzle(rows: ["S..", "...", "..#"])!

@Suite("ねこのお散歩の規則とソルバー")
struct CatWalkLogicTests {
    @Test("文字の盤を読む（寝床・家具・大きさ）")
    func parseRows() {
        #expect(small.width == 3)
        #expect(small.height == 3)
        #expect(small.start == 0)
        #expect(small.blocked == [8])
        #expect(small.freeCount == 8)
    }

    @Test("形の崩れた盤は読まない（幅違い・寝床なし・寝床 2 つ・知らない文字）")
    func rejectMalformedRows() {
        #expect(CatWalkPuzzle(rows: ["S..", ".."]) == nil)
        #expect(CatWalkPuzzle(rows: ["...", "..."]) == nil)
        #expect(CatWalkPuzzle(rows: ["S.S", "..."]) == nil)
        #expect(CatWalkPuzzle(rows: ["S.x", "..."]) == nil)
    }

    @Test("歩けるのは猫の上下左右の、家具でも毛糸でもないマスだけ")
    func stepRules() {
        let path = [0, 1, 4]   // 寝床 → 右 → 下
        #expect(CatWalkRules.rejection(small, path: path, to: 5) == nil)
        #expect(CatWalkRules.rejection(small, path: path, to: 3) == nil)
        #expect(CatWalkRules.rejection(small, path: path, to: 7) == nil)
        #expect(CatWalkRules.rejection(small, path: path, to: 1) == .visited)
        #expect(CatWalkRules.rejection(small, path: path, to: 8) == .furniture)
        #expect(CatWalkRules.rejection(small, path: path, to: 2) == .notAdjacent)   // 斜め
        #expect(CatWalkRules.rejection(small, path: path, to: 6) == .notAdjacent)   // 斜め
    }

    @Test("盤の端で折り返さない（右端の右は次の行の左端ではない）")
    func noWrapAround() {
        #expect(!small.isAdjacent(2, 3))
        #expect(!small.neighbors(2).contains(3))
        #expect(CatWalkRules.rejection(small, path: [0, 1, 2], to: 3) == .notAdjacent)
    }

    @Test("空いたマスを全部通るとクリア（終点は自由）")
    func solvedWhenAllVisited() {
        let path = [0, 1, 2, 5, 4, 3, 6, 7]
        #expect(CatWalkRules.isValidPath(small, path: path))
        #expect(CatWalkRules.isSolved(small, path: path))
        #expect(!CatWalkRules.isSolved(small, path: Array(path.dropLast())))
    }

    @Test("ソルバーは見つけた道を正しく返す")
    func solverFindsPath() throws {
        let path = try #require(CatWalkSolver.solve(small))
        #expect(CatWalkRules.isValidPath(small, path: path))
        #expect(CatWalkRules.isSolved(small, path: path))
    }

    @Test("解けない盤ではソルバーが nil を返す（市松の色の数が合わない・分断）")
    func solverRejectsUnsolvable() {
        // 1×3 の真ん中から始めると、片方の端に取り残される。
        #expect(CatWalkSolver.solve(CatWalkPuzzle(rows: [".S."])!) == nil)
        // 家具の壁で左右に分かれている。
        #expect(CatWalkSolver.solve(CatWalkPuzzle(rows: ["S#.", ".#.", ".#."])!) == nil)
        // 3×3 の角から始めて真ん中を塞ぐのは解ける（外周 8 マス）。家具なしで辺の真ん中から始めるのは市松の色の数が合わず解けない。
        #expect(CatWalkSolver.solve(CatWalkPuzzle(rows: ["S..", ".#.", "..."])!) != nil)
        #expect(CatWalkSolver.solve(CatWalkPuzzle(rows: [".S.", "...", "..."])!) == nil)
    }

    @Test("全ステージが寝床からの一筆書きで解ける")
    func everyStageIsSolvable() throws {
        #expect(CatWalkStageBank.stageCount >= 10)
        for stage in 1...CatWalkStageBank.stageCount {
            let puzzle = CatWalkStageBank.puzzle(stage: stage)
            let path = try #require(CatWalkSolver.solve(puzzle), "ステージ \(stage) が解けない")
            #expect(CatWalkRules.isValidPath(puzzle, path: path), "ステージ \(stage) の解が道になっていない")
            #expect(CatWalkRules.isSolved(puzzle, path: path), "ステージ \(stage) の解が全マスを通っていない")
        }
    }

    @Test("ステージは 5×5〜8×8 で、後ろほど盤が広い（易→難）")
    func stagesGrow() {
        var previous = 0
        for stage in 1...CatWalkStageBank.stageCount {
            let puzzle = CatWalkStageBank.puzzle(stage: stage)
            #expect((5...8).contains(puzzle.width) && (5...8).contains(puzzle.height), "ステージ \(stage) の大きさ")
            #expect(!puzzle.blocked.isEmpty, "ステージ \(stage) に家具が無い")
            #expect(puzzle.cellCount >= previous, "ステージ \(stage) が前より狭い")
            previous = puzzle.cellCount
        }
        #expect(CatWalkStageBank.puzzle(stage: CatWalkStageBank.stageCount).cellCount == 64)
    }

    @Test("ステージ番号は範囲に丸める")
    func stageClamp() {
        #expect(CatWalkStageBank.puzzle(stage: 0) == CatWalkStageBank.puzzle(stage: 1))
        #expect(CatWalkStageBank.puzzle(stage: 99) == CatWalkStageBank.puzzle(stage: CatWalkStageBank.stageCount))
    }
}
