import Testing
@testable import GameCatSort

private let H = CatSortItem.cat(.gray)
private let M = CatSortItem.cat(.cream)
private let K = CatSortItem.cat(.kuro)
private let C = CatSortItem.cat(.chatora)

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

    @Test("20 面で、毛糸玉は谷・箱入り猫は空き 1 の山にだけ出て、器は 8 個まで")
    func peaksAndValleys() {
        #expect(CatSortGenerator.stageCount == 20)
        for stage in 1...CatSortGenerator.stageCount {
            let spec = CatSortGenerator.spec(rule: .liquid, stage: stage)
            #expect(spec.stackCount <= CatSortStageSpec.maxStacks, "\(stage)")
            #expect(spec.coats <= CatCoat.allCases.count, "\(stage)")
            if spec.yarn > 0 { #expect(CatSortGenerator.valleys.contains(stage), "\(stage): 毛糸玉が谷でない") }
            if spec.boxed > 0 {
                #expect(CatSortGenerator.peaks.contains(stage) && spec.empties == 1, "\(stage): 箱入り猫が空き 1 の山でない")
            }
            #expect(spec.yarn <= CatSortStageSpec.baseCapacity, "\(stage): 毛糸玉がかごに入りきらない")
        }
        // 山は前の面より物が多いか空きが少ない（ひと山ごとに手ごたえが上がる）。
        for peak in CatSortGenerator.peaks {
            let now = CatSortGenerator.spec(rule: .liquid, stage: peak)
            let before = CatSortGenerator.spec(rule: .liquid, stage: peak - 1)
            #expect(now.counts.reduce(0, +) > before.counts.reduce(0, +) || now.empties < before.empties, "\(peak)")
        }
        // 型 B・型 C が数面ずつある。
        let kinds = (1...CatSortGenerator.stageCount).map { CatSortGenerator.spec(rule: .liquid, stage: $0).kind }
        #expect(kinds.filter { if case .mixed = $0 { true } else { false } }.count >= 3)
        #expect(kinds.filter { if case .odd = $0 { true } else { false } }.count >= 3)
    }

    @Test("型 B の面は、毛色ごとの匹数ちょうどの器があり、各毛色がその器で満杯になれる")
    func mixedStagesHaveExactVessels() {
        for stage in 1...CatSortGenerator.stageCount {
            let spec = CatSortGenerator.spec(rule: .liquid, stage: stage)
            guard case .mixed(let counts) = spec.kind else { continue }
            let board = CatSortGenerator.puzzle(rule: .liquid, stage: stage).board
            let all = board.stacks.flatMap { $0 }
            for (coat, count) in zip(CatCoat.allCases, counts) {
                #expect(all.filter { $0.coat == coat }.count == count, "\(stage) \(coat)")
            }
            var sizes = board.capacities
            for count in counts {
                guard let i = sizes.firstIndex(of: count) else {
                    Issue.record("\(stage): \(count) 匹ちょうどの器がない")
                    continue
                }
                sizes.remove(at: i)
            }
        }
    }

    @Test("同じ遊び方・同じステージなら同じ問題（種で再現できる）")
    func reproducible() {
        for rule in CatSortRule.allCases {
            #expect(CatSortGenerator.puzzle(rule: rule, stage: 4) == CatSortGenerator.puzzle(rule: rule, stage: 4))
        }
    }

    @Test("各柄の猫（箱入りを含む）はちょうど定員ぶんで、毛糸玉・箱入り猫は表の数だけ", arguments: CatSortRule.allCases)
    func dealIsBalanced(rule: CatSortRule) {
        for stage in 1...CatSortGenerator.stageCount {
            let spec = CatSortGenerator.spec(rule: rule, stage: stage)
            let all = CatSortGenerator.puzzle(rule: rule, stage: stage).board.stacks.flatMap { $0 }
            for (coat, count) in zip(CatCoat.allCases, spec.counts) {
                #expect(all.filter { $0.coat == coat }.count == count, "\(stage) \(coat)")
            }
            #expect(Set(all.compactMap(\.coat)).count == spec.coats, "\(stage)")
            #expect(all.filter { $0 == .yarn }.count == spec.yarn, "\(stage)")
            #expect(all.filter { if case .boxed = $0 { true } else { false } }.count == spec.boxed, "\(stage)")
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
            let basket = spec.yarn > 0 ? [CatSortStageSpec.baseCapacity] : []
            #expect(board.capacities == spec.filledCapacities + spec.emptyCapacities + basket, "\(rule) \(stage)")
            #expect(board.vessels.filter { $0 == .basket }.count == (spec.yarn > 0 ? 1 : 0), "\(rule) \(stage)")
        }
    }

    @Test("序盤 3 つは 4 匹の器と液体だけで、仕掛けは 1 種ずつ初登場する")
    func gimmicksArriveOneByOne() {
        for stage in 1...3 {
            #expect(CatSortGenerator.spec(rule: .liquid, stage: stage).gimmicks.isEmpty, "\(stage)")
        }
        let intros = (1...CatSortGenerator.stageCount).compactMap { stage in
            CatSortGenerator.introducedGimmick(rule: .liquid, stage: stage).map { (stage, $0) }
        }
        #expect(intros.map(\.1) == [.sizes, .yarn, .boxed], "仕掛けはそれぞれ 1 回だけ初登場する")
        #expect(intros.map(\.0) == [4, 7, 10])
        // 初登場のステージでは、その仕掛けだけが出る（2 種を同時に覚えさせない）。
        for (stage, gimmick) in intros {
            #expect(CatSortGenerator.spec(rule: .liquid, stage: stage).gimmicks == [gimmick])
        }
    }

    @Test("全ステージの生成は数秒以内（作り直さずに覚えた問題も種どおり同じ）")
    func generationIsFast() {
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for stage in 1...CatSortGenerator.stageCount {
                // 覚えた問題を使わず、毎回作り直す経路で測る。
                _ = CatSortGenerator.puzzle(rule: .liquid, stage: stage, attemptLimit: 199)
            }
        }
        #expect(elapsed < .seconds(5), "全ステージの生成に \(elapsed) かかった")
        for stage in [6, 9, 18] {
            #expect(CatSortGenerator.puzzle(rule: .liquid, stage: stage, attemptLimit: 199).board
                    == CatSortGenerator.puzzle(rule: .liquid, stage: stage).board)
        }
    }
}

@Suite("液体ではない物（毛糸玉・かご・箱入り猫）")
struct CatSortSolidTests {
    private let Y = CatSortItem.yarn
    private let bH = CatSortItem.boxed(.gray)

    @Test("箱入り猫は 1 匹ずつしか動かず、同じ柄の猫と重ねられる")
    func boxedMovesOneAtATime() throws {
        let board = CatSortBoard(stacks: [[M, bH, bH], [H], []], capacity: 4)
        let onto = try #require(moved(board, 0, 1, .liquid))
        #expect(onto.count == 1)
        #expect(onto.board.stacks == [[M, bH], [H, bH], []])
        // 液体の猫も、同じ柄の箱入り猫の上に注げる。
        let pour = try #require(moved(CatSortBoard(stacks: [[bH], [M, H, H]], capacity: 4), 1, 0, .liquid))
        #expect(pour.count == 2)
        #expect(pour.board.stacks == [[bH, H, H], [M]])
    }

    @Test("液体の連続は箱入り猫で切れる（箱の下の同じ柄は一緒に流れない）")
    func boxedBreaksRun() throws {
        let board = CatSortBoard(stacks: [[H, bH, H, H], []], capacity: 4)
        #expect(board.topRunLength(0) == 2)
        let result = try #require(moved(board, 0, 1, .liquid))
        #expect(result.board.stacks == [[H, bH], [H, H]])
    }

    @Test("箱入り猫が混ざっていても、同じ柄で満杯ならそろった扱い")
    func boxedCountsAsSameCoat() {
        let board = CatSortBoard(stacks: [[H, bH, H], []], capacity: 3)
        #expect(board.isComplete(0))
        #expect(CatSortRules.isSolved(board, rule: .liquid))
    }

    @Test("毛糸玉は空の器・毛糸玉の上・かごにだけ置け、かごには猫が入らない")
    func yarnPlacement() throws {
        let vessels: [CatSortVessel] = [.pot, .pot, .pot, .pot, .basket]
        let board = CatSortBoard(stacks: [[M, Y, Y], [K], [Y], [], []], capacity: 3, vessels: vessels)
        #expect(rejection(board, 0, 1, .liquid) == .yarnMismatch)
        #expect(rejection(board, 1, 2, .liquid) == .mismatch)
        #expect(rejection(board, 1, 4, .liquid) == .basketOnlyYarn)
        let ontoYarn = try #require(moved(board, 0, 2, .liquid))
        #expect(ontoYarn.count == 1, "毛糸玉は 1 個ずつ")
        #expect(ontoYarn.board.stacks[2] == [Y, Y])
        let intoBasket = try #require(moved(board, 0, 4, .liquid))
        #expect(intoBasket.board.stacks[4] == [Y])
        #expect(try #require(moved(board, 0, 3, .liquid)).board.stacks[3] == [Y])
    }

    @Test("毛糸玉が器に残っているとクリアではなく、全部かごに入るとクリア")
    func yarnMustBeInBasket() throws {
        let vessels: [CatSortVessel] = [.pot, .pot, .basket]
        let board = CatSortBoard(stacks: [[H, H], [Y], [Y]], capacity: 2, vessels: vessels)
        #expect(!CatSortRules.isSolved(board, rule: .liquid))
        let result = try #require(moved(board, 1, 2, .liquid))
        #expect(CatSortRules.isSolved(result.board, rule: .liquid))
        #expect(!result.board.isComplete(2), "かごはそろった器に数えない")
    }

    @Test("仕掛けのあるステージは、その仕掛けが盤に出ている")
    func gimmickStagesContainSolids() {
        for stage in 1...CatSortGenerator.stageCount {
            let spec = CatSortGenerator.spec(rule: .liquid, stage: stage)
            let all = CatSortGenerator.puzzle(rule: .liquid, stage: stage).board.stacks.flatMap { $0 }
            #expect(all.contains(.yarn) == spec.gimmicks.contains(.yarn), "\(stage)")
            #expect(all.contains { if case .boxed = $0 { true } else { false } } == spec.gimmicks.contains(.boxed), "\(stage)")
        }
    }
}

@Suite("大きさの違う器")
struct CatSortCapacityTests {
    @Test("注げる数は移動先の器の空きまで（器ごとの大きさで決まる）")
    func pourLimitedByTargetCapacity() throws {
        // 器 0 は 4 匹・器 1 は 2 匹（茶碗）・器 2 は 6 匹（紙袋）。
        let board = CatSortBoard(stacks: [[M, H, H, H], [H], [K]], capacities: [4, 2, 6])
        let small = try #require(moved(board, 0, 1, .liquid))
        #expect(small.count == 1, "茶碗の空きは 1 匹ぶん")
        #expect(small.board.stacks == [[M, H, H], [H, H], [K]])
        #expect(small.completedStack == 1, "2 匹の茶碗は 2 匹でそろう")
        #expect(rejection(small.board, 0, 1, .liquid) == .full)
    }

    @Test("同じ毛色でも、その器の大きさちょうどに満杯でなければそろっていない（クリアにならない）")
    func sameCoatButNotFullIsNotComplete() throws {
        // 4 匹のグレーが 5 匹の洗濯かごに入っているだけでは未完成。
        let board = CatSortBoard(stacks: [[H, H, H, H], [], [K, K, K]], capacities: [5, 4, 3])
        #expect(!board.isComplete(0))
        #expect(board.isComplete(2))
        #expect(!CatSortRules.isSolved(board, rule: .liquid))
        // 4 匹の器へ移すとそろってクリア。
        let result = try #require(moved(board, 0, 1, .liquid))
        #expect(result.count == 4)
        #expect(result.completedStack == 1)
        #expect(CatSortRules.isSolved(result.board, rule: .liquid))
    }

    @Test("ソルバーは、同じ毛色だけの器を大きさの違う空きの器へ移す手も試す")
    func solverMovesUniformStackToDifferentSize() throws {
        let board = CatSortBoard(stacks: [[H, H, H], [], [K, K]], capacities: [4, 3, 2])
        let solution = try #require(CatSortSolver.solve(board, rule: .liquid))
        #expect(solution == [CatSortSolver.Step(from: 0, to: 1)])
    }

    @Test("大きさの違う器は入れ替えられない局面として区別する（同じ中身でも大きさが違えば別の局面）")
    func solverKeyIncludesCapacity() {
        let a = CatSortBoard(stacks: [[H], []], capacities: [4, 3])
        let b = CatSortBoard(stacks: [[], [H]], capacities: [4, 3])
        let c = CatSortBoard(stacks: [[], [H]], capacities: [3, 4])
        #expect(CatSortSolver.key(a, rule: .liquid) != CatSortSolver.key(b, rule: .liquid))
        #expect(CatSortSolver.key(a, rule: .liquid) == CatSortSolver.key(c, rule: .liquid))
    }

    @Test("全 20 面で、ソルバーの手順を再生するとクリアでき、そろった器はどれもその器の大きさちょうど")
    func everyStageSolvesWithExactFill() throws {
        for stage in 1...CatSortGenerator.stageCount {
            let puzzle = CatSortGenerator.puzzle(rule: .liquid, stage: stage)
            var board = puzzle.board
            for step in puzzle.solution {
                board = try #require(moved(board, step.from, step.to, .liquid), "\(stage)").board
            }
            #expect(CatSortRules.isSolved(board, rule: .liquid), "\(stage)")
            for index in board.stacks.indices where !board.isBasket(index) && !board.stacks[index].isEmpty {
                #expect(board.stacks[index].count == board.capacity(index), "\(stage) 器 \(index)")
            }
        }
    }
}
