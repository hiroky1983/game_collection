import Testing
import Core
@testable import GameCatSlide

@Suite("ねこの通り道の 60 面")
struct CatSlideStageTests {
    @Test("60 面あり、番号は 1 から順に並ぶ")
    func count() {
        #expect(CatSlideStages.count == 60)
        #expect(CatSlideStages.all.map(\.number) == Array(1...60))
    }

    @Test("どの面も読めて、表の最短手数が探索の結果と一致する")
    func minimumMovesMatchSolver() throws {
        for stage in CatSlideStages.all {
            let board = try #require(CatSlideBoard.parse(stage.rows), "\(stage.number) 面が読めない")
            #expect(!board.isSolved, "\(stage.number) 面が最初から解けている")
            #expect(CatSlideSolver.minimumMoves(board) == stage.minimumMoves,
                    "\(stage.number) 面の最短手数が表と違う")
        }
    }

    @Test("1 面は猫を右へ滑らせるだけで出られる（遊び方を覚える面）")
    func firstStageIsTrivial() throws {
        let board = CatSlideStages.stage(1).board
        let path = try #require(CatSlideSolver.solve(board))
        #expect(path.count == 1)
        #expect(path.first?.piece == CatSlideBoard.catIndex)
    }

    @Test("部屋ごとの仕掛け: 居間は家具だけ、書斎は植木鉢、縁側はおそうじロボが出る")
    func gimmicksPerRoom() {
        for stage in CatSlideStages.all {
            let kinds = Set(stage.board.pieces.map(\.kind))
            switch stage.room {
            case .livingRoom:
                #expect(!kinds.contains(.plant) && !kinds.contains(.robot), "\(stage.number) 面に仕掛けがある")
            case .study:
                #expect(kinds.contains(.plant), "\(stage.number) 面に植木鉢が無い")
                #expect(!kinds.contains(.robot), "\(stage.number) 面におそうじロボがいる")
            case .veranda:
                #expect(kinds.contains(.robot), "\(stage.number) 面におそうじロボがいない")
            }
        }
    }

    @Test("部屋の切り替わりは 21 面・41 面。部屋の最初の面で紹介を出す")
    func rooms() {
        #expect(CatSlideRoom(stage: 1) == .livingRoom)
        #expect(CatSlideRoom(stage: 20) == .livingRoom)
        #expect(CatSlideRoom(stage: 21) == .study)
        #expect(CatSlideRoom(stage: 41) == .veranda)
        #expect(CatSlideRoom(stage: 60) == .veranda)
        #expect(CatSlideStages.all.filter(\.opensRoom).map(\.number) == [1, 21, 41])
    }

    @Test("部屋の中では、ひと休みの面を除いて最短手数が減らない")
    func difficultyRises() {
        for room in [CatSlideRoom.livingRoom, .study, .veranda] {
            let hard = CatSlideStages.all.filter { $0.room == room && !$0.isRest }.map(\.minimumMoves)
            #expect(hard == hard.sorted(), "\(room) の難しさが途中で下がる: \(hard)")
            let rests = CatSlideStages.all.filter { $0.room == room && $0.isRest }
            #expect(!rests.isEmpty, "\(room) にひと休みの面が無い")
        }
    }

    @Test("同じ盤の面は無い")
    func unique() {
        let rows = CatSlideStages.all.map { $0.rows.joined(separator: "/") }
        #expect(Set(rows).count == rows.count)
    }
}

@Suite("ねこの通り道のモジュール")
@MainActor
struct CatSlideModuleTests {
    @Test("登録口の ID と Model の gameID・遊び方ガイドは同じ")
    func idsMatch() {
        #expect(CatSlideModule().id == "catslide")
        #expect(CatSlideModule().id == CatSlideModel.gameID)
        #expect(HowToPlayGuide.catSlide.gameID == CatSlideModule().id)
        #expect(HowToPlayGuide.all.contains(.catSlide))
    }

    @Test("表示名は「ねこの通り道」、英語は Cat's Way Out。他社の作品名や商標マークを含めない")
    func displayName() {
        let module = CatSlideModule()
        #expect(module.title == "ねこの通り道")
        #expect(GameCatSlide.tr("ねこの通り道", language: .english) == "Cat's Way Out")
        #expect(!module.description.isEmpty)
        let guide = HowToPlayGuide.catSlide
        let texts = [module.title, module.description, guide.title, guide.hint] + guide.lines
            + guide.items.map(\.text) + guide.notes
        for banned in ["®", "™", "公式", "ライセンス", "Rush", "ラッシュ", "渋滞"] {
            #expect(texts.allSatisfy { !$0.contains(banned) }, "「\(banned)」を含む文言がある")
        }
    }

    @Test("遊び方は図入りで、項目ごとに図が 1 つずつある（#2044）")
    func illustratedGuide() {
        let guide = HowToPlayGuide.catSlide
        #expect(!guide.items.isEmpty)
        #expect((1...3).contains(guide.lines.count))
        #expect(CatSlideHowToFigures.items.count == guide.items.count)
        let illustrated = guide.illustrated(CatSlideHowToFigures.items)
        #expect(illustrated.items.allSatisfy { $0.figure != nil })
    }

    @Test("記録は★の合計（区分なし）。勝敗だけのゲームと違って点で残す")
    func scoreIsTotalStars() {
        #expect(GameCenterLeaderboard.score(
            gameID: CatSlideModule().id, outcome: .win, score: GameScore(metric: .points, points: 12)
        ) == nil, "順位表はまだ作らない")
    }
}
