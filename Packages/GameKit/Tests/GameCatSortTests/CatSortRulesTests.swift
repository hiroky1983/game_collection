import Testing
@testable import GameCatSort

private let H = CatCoat.hachiware
private let M = CatCoat.mike
private let K = CatCoat.kuro
private let C = CatCoat.chatora

private func moved(_ board: CatSortBoard, _ from: Int, _ to: Int, _ rule: CatSortRule) -> CatSortMoveResult? {
    if case .success(let result) = CatSortRules.move(board, from: from, to: to, rule: rule) { return result }
    return nil
}

private func rejection(_ board: CatSortBoard, _ from: Int, _ to: Int, _ rule: CatSortRule) -> CatSortRejection? {
    if case .failure(let reason) = CatSortRules.move(board, from: from, to: to, rule: rule) { return reason }
    return nil
}

@Suite("ねこは液体（注ぐ）")
struct CatSortLiquidTests {
    @Test("上にある同じ柄の連続を、入るだけまとめて注ぐ")
    func poursWholeRunThatFits() throws {
        let board = CatSortBoard(stacks: [[M, H, H, H], [K, H], []], capacity: 4)
        // 移動先の空きは 2 つなので、3 匹の連続のうち 2 匹だけ移る。
        let partial = try #require(moved(board, 0, 1, .liquid))
        #expect(partial.count == 2)
        #expect(partial.board.stacks == [[M, H], [K, H, H, H], []])
        // 空の器へは連続の全部（3 匹）が移る。
        let whole = try #require(moved(board, 0, 2, .liquid))
        #expect(whole.count == 3)
        #expect(whole.board.stacks == [[M], [K, H], [H, H, H]])
    }

    @Test("移動先の一番上が違う柄・満杯・空の器からは注げない")
    func rejectsIllegalPours() {
        let board = CatSortBoard(stacks: [[M, H], [K], [C, C, C, C], []], capacity: 4)
        #expect(rejection(board, 0, 1, .liquid) == .mismatch)
        #expect(rejection(board, 0, 2, .liquid) == .full)
        #expect(rejection(board, 3, 0, .liquid) == .emptySource)
    }

    @Test("全部の器が空か同じ柄で満杯ならクリア")
    func solvedWhenSorted() throws {
        let board = CatSortBoard(stacks: [[H, H, H], [K, K], [K]], capacity: 3)
        #expect(!CatSortRules.isSolved(board, rule: .liquid))
        let result = try #require(moved(board, 2, 1, .liquid))
        #expect(result.completedStack == 1)
        #expect(CatSortRules.isSolved(result.board, rule: .liquid))
    }
}

@Suite("ごはん待ちの行列")
struct CatSortQueueTests {
    @Test("動くのは最後尾の 1 匹だけ")
    func movesOnlyTail() throws {
        let board = CatSortBoard(stacks: [[M, H, H], [H], []], capacity: 4)
        let result = try #require(moved(board, 0, 1, .queue))
        #expect(result.count == 1)
        #expect(result.board.stacks == [[M, H], [H, H], []])
        #expect(rejection(board, 0, 2, .queue) == nil, "空き列へは並べられる")
        #expect(rejection(CatSortBoard(stacks: [[M], [H]], capacity: 4), 0, 1, .queue) == .mismatch)
    }

    @Test("同じ柄で定員ちょうどになった列はごはんをもらって消え、空き列になる")
    func fullSameCoatLaneClears() throws {
        let board = CatSortBoard(stacks: [[K, H], [H, H, H], [K]], capacity: 4)
        let result = try #require(moved(board, 0, 1, .queue))
        #expect(result.clearedStack == 1)
        #expect(result.board.stacks == [[K], [], [K]])
        #expect(!CatSortRules.isSolved(result.board, rule: .queue))
    }

    @Test("定員に届かない列・柄の混じった列は消えない。全部消えたらクリア")
    func clearOnlyWhenAllGone() throws {
        let board = CatSortBoard(stacks: [[K], [K]], capacity: 2)
        let result = try #require(moved(board, 0, 1, .queue))
        #expect(result.clearedStack == 1)
        #expect(CatSortRules.isSolved(result.board, rule: .queue))

        let notYet = try #require(moved(CatSortBoard(stacks: [[K], [K]], capacity: 3), 0, 1, .queue))
        #expect(notYet.clearedStack == nil)
    }
}

@Suite("迷子の子猫")
struct CatSortMotherTests {
    /// 寝床 2 つ（母猫: ハチワレ・黒）と空き座布団 1 つ。
    private func board(_ stacks: [[CatCoat]]) -> CatSortBoard {
        CatSortBoard(stacks: stacks, mothers: [H, K, nil], capacity: 2)
    }

    @Test("母猫は動かない（子猫のいない寝床を選ぶと断る）")
    func motherStays() {
        #expect(rejection(board([[], [H], []]), 0, 2, .mother) == .motherStays)
    }

    @Test("子猫は同じ柄の母猫・子猫の上か、空き座布団に置ける")
    func kittenPlacement() throws {
        let start = board([[K], [H], []])
        // 黒の子猫は、子猫のいない黒の母猫の寝床……ではなくハチワレの子猫の上には置けない。
        #expect(rejection(start, 0, 1, .mother) == .mismatch)
        // 空き座布団には何でも置ける。
        let toCushion = try #require(moved(start, 0, 2, .mother))
        #expect(toCushion.board.stacks == [[], [H], [K]])
        // ハチワレの子猫は、子猫のいないハチワレの母猫の上に置ける。
        let home = try #require(moved(toCushion.board, 1, 0, .mother))
        #expect(home.board.stacks == [[H], [], [K]])
        // 子猫のいない寝床は、違う柄の母猫なら断る。
        #expect(rejection(board([[], [], [H]]), 2, 1, .mother) == .mismatch)
    }

    @Test("全部の寝床が母猫と同じ柄で満杯、かつ座布団が空でクリア")
    func solvedCondition() throws {
        let almost = board([[H, H], [K], [K]])
        #expect(!CatSortRules.isSolved(almost, rule: .mother))
        let result = try #require(moved(almost, 2, 1, .mother))
        #expect(result.completedStack == 1)
        #expect(CatSortRules.isSolved(result.board, rule: .mother))
        // 座布団に子猫が残っていたらクリアではない。
        #expect(!CatSortRules.isSolved(board([[H, H], [K, K], [K]]), rule: .mother))
    }
}

@Suite("ねこ団子（こたつ）")
struct CatSortDangoTests {
    @Test("一番上の 1 匹だけ出入りし、同じ柄か空のこたつにだけ入る")
    func oneAtATime() throws {
        let board = CatSortBoard(stacks: [[M, H, H], [H], [K]], capacity: 4)
        let result = try #require(moved(board, 0, 1, .dango))
        #expect(result.count == 1)
        #expect(result.board.stacks == [[M, H], [H, H], [K]])
        #expect(rejection(board, 0, 2, .dango) == .mismatch)
    }

    @Test("同じ柄で満杯のこたつは丸くなって固定（取り出せない）")
    func completedKotatsuIsLocked() throws {
        let board = CatSortBoard(stacks: [[H, H], [H], []], capacity: 3)
        let result = try #require(moved(board, 1, 0, .dango))
        #expect(result.completedStack == 0)
        #expect(rejection(result.board, 0, 2, .dango) == .locked)
        #expect(CatSortRules.isSolved(result.board, rule: .dango))
    }
}

@Suite("問題の生成")
struct CatSortGeneratorTests {
    @Test("全部の遊び方・全ステージで、解ける問題を出す（ソルバーの手順を再生してクリアできる）",
          arguments: CatSortRule.allCases)
    func everyStageIsSolvable(rule: CatSortRule) throws {
        for stage in 1...CatSortGenerator.stageCount {
            let puzzle = CatSortGenerator.puzzle(rule: rule, stage: stage)
            var board = puzzle.board
            #expect(!CatSortRules.isSolved(board, rule: rule), "\(rule) \(stage): 最初から解けている")
            for step in puzzle.solution {
                let result = try #require(moved(board, step.from, step.to, rule), "\(rule) \(stage): 手順に不正な手がある")
                board = result.board
            }
            #expect(CatSortRules.isSolved(board, rule: rule), "\(rule) \(stage): 手順を再生してもクリアにならない")
        }
    }

    @Test("ステージが進むほど器・柄の数が増える（減らない）", arguments: CatSortRule.allCases)
    func growsWithStage(rule: CatSortRule) {
        let specs = (1...CatSortGenerator.stageCount).map { CatSortGenerator.spec(rule: rule, stage: $0) }
        for (a, b) in zip(specs, specs.dropFirst()) {
            #expect(b.coats >= a.coats)
            #expect(b.coats * b.capacity >= a.coats * a.capacity)
        }
        #expect(specs.last!.coats > specs.first!.coats)
    }

    @Test("同じ遊び方・同じステージなら同じ問題（種で再現できる）")
    func reproducible() {
        for rule in CatSortRule.allCases {
            #expect(CatSortGenerator.puzzle(rule: rule, stage: 4) == CatSortGenerator.puzzle(rule: rule, stage: 4))
        }
        #expect(CatSortGenerator.puzzle(rule: .liquid, stage: 4).board != CatSortGenerator.puzzle(rule: .dango, stage: 4).board)
    }

    @Test("各柄の猫はちょうど定員ぶん。迷子の子猫は寝床ごとに違う柄の母猫がいる", arguments: CatSortRule.allCases)
    func dealIsBalanced(rule: CatSortRule) {
        let puzzle = CatSortGenerator.puzzle(rule: rule, stage: 6)
        let board = puzzle.board
        let all = board.stacks.flatMap { $0 }
        for coat in Set(all) {
            #expect(all.filter { $0 == coat }.count == board.capacity)
        }
        if rule == .mother {
            let mothers = board.mothers.compactMap { $0 }
            #expect(Set(mothers).count == mothers.count)
            #expect(Set(mothers) == Set(all))
            #expect(board.mothers.contains(nil), "空き座布団がある")
        }
    }
}

@Suite("生成は表どおりの大きさ")
struct CatSortGeneratorSpecTests {
    @Test("空きの器を足す逃げ道に頼らず、表どおりの器の数で解ける問題が見つかっている", arguments: CatSortRule.allCases)
    func usesTableSpec(rule: CatSortRule) {
        for stage in 1...CatSortGenerator.stageCount {
            let spec = CatSortGenerator.spec(rule: rule, stage: stage)
            let board = CatSortGenerator.puzzle(rule: rule, stage: stage).board
            #expect(board.stacks.count == spec.stackCount, "\(rule) \(stage)")
            #expect(board.capacity == spec.capacity)
        }
    }
}
