import Testing
@testable import GameCatIce

@Suite("つるつるフローリングの滑る規則")
struct CatIceRulesTests {
    @Test("家具か盤の端にぶつかるまで止まらない")
    func slidesUntilBlocked() {
        let stage = CatIceStage([
            "C...#",
            ".....",
            "....G",
        ], par: 0)
        let right = CatIceRules.slide(stage.start, .right, in: stage)
        #expect(right.state.cat == CatIcePoint(x: 3, y: 0))
        #expect(right.distance == 3)
        let down = CatIceRules.slide(stage.start, .down, in: stage)
        #expect(down.state.cat == CatIcePoint(x: 0, y: 2), "盤の端で止まる")
    }

    @Test("ごはん皿は通り過ぎる（止まったときだけクリア）")
    func passesOverDish() {
        let stage = CatIceStage(["C.G.."], par: 0)
        let slide = CatIceRules.slide(stage.start, .right, in: stage)
        #expect(slide.state.cat == CatIcePoint(x: 4, y: 0))
        #expect(!CatIceRules.isCleared(slide.state, in: stage))
        let stopped = CatIceStage(["C.G#."], par: 0)
        let hit = CatIceRules.slide(stopped.start, .right, in: stopped)
        #expect(CatIceRules.isCleared(hit.state, in: stopped))
    }

    @Test("ラグに入ったらそこで止まる")
    func rugStops() {
        let stage = CatIceStage(["C.R..G"], par: 0)
        let first = CatIceRules.slide(stage.start, .right, in: stage)
        #expect(first.state.cat == CatIcePoint(x: 2, y: 0))
        #expect(first.stoppedOnRug)
        // ラグの上から出るときは、また滑る。
        let second = CatIceRules.slide(first.state, .right, in: stage)
        #expect(second.state.cat == CatIcePoint(x: 5, y: 0))
        #expect(!second.stoppedOnRug)
    }

    @Test("段ボールは手前で止まって 1 マスだけ押す")
    func pushesBoxOneCell() {
        let stage = CatIceStage(["C..B..."], par: 0)
        let slide = CatIceRules.slide(stage.start, .right, in: stage)
        #expect(slide.state.cat == CatIcePoint(x: 2, y: 0))
        #expect(slide.state.boxes == [CatIcePoint(x: 4, y: 0)])
        #expect(slide.pushedBox?.from == CatIcePoint(x: 3, y: 0))
        // 隣の箱を押すと、猫は動かず箱だけずれる（1 手に数える）。
        let adjacent = CatIceStage(["CB.."], par: 0)
        let push = CatIceRules.slide(adjacent.start, .right, in: adjacent)
        #expect(push.distance == 0)
        #expect(!push.isNoOp)
        #expect(push.state.cat == adjacent.start.cat)
        #expect(push.state.boxes == [CatIcePoint(x: 2, y: 0)])
    }

    @Test("段ボールは家具・端・別の箱・ごはん皿の上には押せない")
    func boxBlocked() {
        for row in ["C.B#", "C.B", "C.BB.", "C.BG"] {
            let stage = CatIceStage([row], par: 0)
            let slide = CatIceRules.slide(stage.start, .right, in: stage)
            #expect(slide.state.cat == CatIcePoint(x: 1, y: 0), "\(row)")
            #expect(slide.pushedBox == nil, "\(row)")
            #expect(slide.state.boxes == stage.start.boxes, "\(row)")
        }
    }

    @Test("ぶつかっている向きは何も変わらない手")
    func noOp() {
        let stage = CatIceStage(["#C", ".G"], par: 0)
        #expect(CatIceRules.slide(stage.start, .right, in: stage).isNoOp)
        #expect(CatIceRules.slide(stage.start, .up, in: stage).isNoOp)
        #expect(!CatIceRules.slide(stage.start, .down, in: stage).isNoOp)
    }

    @Test("★は最短で 3、+3 手まで 2、それより多いと 1")
    func stars() {
        #expect(CatIceRules.stars(moves: 6, par: 6) == 3)
        #expect(CatIceRules.stars(moves: 9, par: 6) == 2)
        #expect(CatIceRules.stars(moves: 10, par: 6) == 1)
    }
}

@Suite("つるつるフローリングのソルバーとステージ")
struct CatIceStageBankTests {
    @Test("ソルバーは最短手数を返す（手で数えられる盤）")
    func solverShortest() throws {
        // 1 手ではどの向きも皿に止まれない。下 → 右 の 2 手で、家具の手前の皿に止まる。
        let stage = CatIceStage([
            ".C...",
            "#....",
            "..G#.",
        ], par: 0)
        let solution = try #require(CatIceSolver.solve(stage))
        #expect(solution.moves == [.down, .right])
        #expect(CatIceSolver.solve(CatIceStage(["C#G"], par: 0)) == nil, "壁で隔てた皿には届かない")
    }

    @Test("ステージは 10 面で、盤は 7×7〜9×9")
    func stageShape() {
        #expect(CatIceStageBank.stageCount == 10)
        for (index, stage) in CatIceStageBank.stages.enumerated() {
            #expect((7...9).contains(stage.width) && stage.width == stage.height, "ステージ \(index + 1)")
            #expect(stage.tiles.allSatisfy { $0.count == stage.width }, "ステージ \(index + 1) の行の長さがそろっていない")
            #expect(stage.tile(at: stage.dish) == .dish)
            #expect(stage.start.cat != stage.dish)
        }
    }

    @Test("全ステージが解けて、最短手数が par と一致する")
    func allStagesSolvable() throws {
        for (index, stage) in CatIceStageBank.stages.enumerated() {
            let solution = try #require(CatIceSolver.solve(stage), "ステージ \(index + 1) が解けない")
            #expect(solution.moves.count == stage.par, "ステージ \(index + 1): 最短 \(solution.moves.count) 手だが par は \(stage.par)")
            // 手順をなぞるとクリアになる。
            var state = stage.start
            for move in solution.moves { state = CatIceRules.slide(state, move, in: stage).state }
            #expect(CatIceRules.isCleared(state, in: stage))
        }
    }

    @Test("易 → 難: 床だけの面は手数が増えていき、最後の面は最初の面よりずっと長い")
    func difficultyRamps() {
        let pars = CatIceStageBank.stages.map(\.par)
        #expect(pars.first! <= 3)
        #expect(pars.last! >= 12)
        #expect(Array(pars.prefix(4)) == pars.prefix(4).sorted())
        #expect(pars.suffix(3).reduce(0, +) > pars.prefix(3).reduce(0, +))
    }

    @Test("仕掛けの登場: 1〜4 は床だけ、5〜7 はラグ、8〜10 は段ボール")
    func gimmicks() {
        let stages = CatIceStageBank.stages
        for stage in stages[0..<4] { #expect(!stage.hasRugs && !stage.hasBoxes) }
        for stage in stages[4..<7] { #expect(stage.hasRugs && !stage.hasBoxes) }
        for stage in stages[7..<10] { #expect(stage.hasBoxes) }
    }

    @Test("ラグ・段ボールのステージは、それを取り除くと解けないか遠回りになる（仕掛けが効いている）")
    func gimmicksMatter() {
        for (index, stage) in CatIceStageBank.stages.enumerated() where stage.hasRugs || stage.hasBoxes {
            let plainRows = (0..<stage.height).map { y in
                String((0..<stage.width).map { x -> Character in
                    let p = CatIcePoint(x: x, y: y)
                    if p == stage.start.cat { return "C" }
                    switch stage.tile(at: p) {
                    case .furniture: return "#"
                    case .dish: return "G"
                    case .floor, .rug: return "."
                    }
                })
            }
            let plain = CatIceStage(plainRows, par: 0)
            if let solution = CatIceSolver.solve(plain) {
                #expect(solution.moves.count > stage.par, "ステージ \(index + 1) は仕掛け無しでも同じ手数で解ける")
            }
        }
    }
}

@Suite("つるつるフローリングの進行")
@MainActor
struct CatIceModelTests {
    @Test("最短手順でクリアすると★3、元に戻す・やり直しで盤が戻る")
    func playThrough() throws {
        let model = CatIceModel(stage: 8)
        let solution = try #require(CatIceSolver.solve(model.stage))
        let start = model.state
        model.slide(solution.moves[0])
        #expect(model.moves == 1)
        model.undo()
        #expect(model.moves == 0)
        #expect(model.state == start)
        #expect(model.boxes == start.boxes.sorted())
        for move in solution.moves { model.slide(move) }
        #expect(model.isCleared)
        #expect(model.stars == 3)
        #expect(model.bestStars[8] == 3)
        #expect(!model.canUndo, "クリア後は戻せない")
        #expect(!model.slide(.up), "クリア後は動かない")
        model.restart()
        #expect(model.state == start)
        #expect(model.moves == 0)
    }

    @Test("何も変わらない手は手数に数えず、ごつんの合図だけ増やす")
    func bumpDoesNotCount() {
        let model = CatIceModel(board: CatIceStage(["#C", ".G"], par: 1))
        #expect(!model.slide(.right))
        #expect(model.moves == 0)
        #expect(model.bumpCount == 1)
        #expect(!model.canUndo)
    }

    @Test("押した段ボールは同じ並びの番号のまま動く（見た目の追跡用）")
    func boxesKeepOrder() {
        let model = CatIceModel(board: CatIceStage(["B....", "C.B..", "....G"], par: 0))
        #expect(model.boxes == [CatIcePoint(x: 0, y: 0), CatIcePoint(x: 2, y: 1)])
        model.slide(.right)
        #expect(model.boxes == [CatIcePoint(x: 0, y: 0), CatIcePoint(x: 3, y: 1)])
    }

    @Test("ステージ移動は端で止まり、盤と手数を入れ替える")
    func stageNavigation() {
        let model = CatIceModel()
        #expect(!model.hasPreviousStage)
        model.startStage(0)
        #expect(model.stageNumber == 1)
        model.slide(.down)
        model.startStage(10)
        #expect(model.stageNumber == 10)
        #expect(model.moves == 0)
        #expect(!model.hasNextStage)
        model.startStage(99)
        #expect(model.stageNumber == 10)
    }
}
