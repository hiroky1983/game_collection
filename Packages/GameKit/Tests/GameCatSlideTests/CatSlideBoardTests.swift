import Testing
@testable import GameCatSlide

@Suite("ねこの通り道の盤と最短手の探索")
struct CatSlideBoardTests {
    private func board(_ rows: [String]) throws -> CatSlideBoard {
        try #require(CatSlideBoard.parse(rows), "盤の文字列が読めない")
    }

    @Test("文字列の盤を読む: 猫が先頭、長さ 3 はソファ・本棚、# は植木鉢、小文字はおそうじロボ")
    func parse() throws {
        let b = try board([
            "A.....",
            "A..B..",
            "ACCB.#",
            "...B..",
            "..aa..",
            "......",
        ])
        #expect(b.pieces[CatSlideBoard.catIndex].kind == .cat)
        #expect(b.pieces[CatSlideBoard.catIndex].lane == CatSlideBoard.exitRow)
        #expect(b.positions[CatSlideBoard.catIndex] == 1)
        let kinds = b.pieces.map(\.kind)
        #expect(kinds.contains(.bookshelf), "縦 3 マスは本棚")
        #expect(kinds.contains(.robot))
        #expect(kinds.last == .plant, "植木鉢は最後に足す")
        #expect(b.occupancy() != nil)
    }

    @Test("形の壊れた盤は読まない（猫がいない・猫が出口の段にいない・曲がった家具・長さ 4）")
    func rejectsBrokenBoards() {
        #expect(CatSlideBoard.parse(["......", "......", "......", "......", "......", "......"]) == nil)
        #expect(CatSlideBoard.parse(["CC....", "......", "......", "......", "......", "......"]) == nil)
        #expect(CatSlideBoard.parse(["......", "AA....", "CCA...", "......", "......", "......"]) == nil)
        #expect(CatSlideBoard.parse(["......", "......", "CCAAAA", "......", "......", "......"]) == nil)
        #expect(CatSlideBoard.parse(["......"]) == nil)
    }

    @Test("家具は向きに沿って、空いているところまで何マスでも滑る")
    func slideRange() throws {
        let b = try board([
            "......",
            "......",
            "CC.A..",
            "...A..",
            "BBB...",
            "......",
        ])
        let cat = CatSlideBoard.catIndex
        #expect(b.slideRange(cat) == 0...1, "猫は本棚の手前まで")
        let shelf = try #require(b.pieces.firstIndex { $0.axis == .vertical })
        #expect(b.slideRange(shelf) == -2...2)
        let sofa = try #require(b.pieces.firstIndex { $0.kind == .sofa })
        #expect(b.slideRange(sofa) == 0...3)
        #expect(b.blocker(of: cat, towardPositive: true) == shelf)
        #expect(b.blocker(of: cat, towardPositive: false) == nil, "壁に当たったときは nil")
    }

    @Test("植木鉢は動かず、おそうじロボは前にしか進まない")
    func gimmicks() throws {
        let b = try board([
            "......",
            "......",
            "CC.#..",
            "..aa..",
            ".b....",
            ".b....",
        ])
        let plant = try #require(b.pieces.firstIndex { $0.kind == .plant })
        #expect(b.slideRange(plant) == 0...0)
        let robots = b.pieces.indices.filter { b.pieces[$0].kind == .robot }
        #expect(robots.count == 2)
        for robot in robots {
            #expect(b.slideRange(robot).lowerBound == 0, "おそうじロボは戻れない")
        }
        let horizontal = try #require(robots.first { b.pieces[$0].axis == .horizontal })
        #expect(b.slideRange(horizontal) == 0...2)
        #expect(!b.legalMoves().contains { $0.piece == plant })
    }

    @Test("動かすと位置が変わり、範囲の外へは動かせない")
    func applying() throws {
        let b = try board([
            "......",
            "......",
            "CC....",
            "......",
            "......",
            "......",
        ])
        let moved = try #require(b.applying(CatSlideMove(piece: CatSlideBoard.catIndex, delta: 4)))
        #expect(moved.isSolved)
        #expect(b.applying(CatSlideMove(piece: CatSlideBoard.catIndex, delta: 5)) == nil)
        #expect(b.applying(CatSlideMove(piece: CatSlideBoard.catIndex, delta: -1)) == nil)
        #expect(b.with(positions: [9]) == nil, "盤の外の位置は受け付けない")
    }

    @Test("最短手を探す: 道をあけてから猫を出す")
    func solver() throws {
        let b = try board([
            "......",
            "...A..",
            "CC.A..",
            "...A..",
            "......",
            "......",
        ])
        let path = try #require(CatSlideSolver.solve(b))
        #expect(path.count == 2)
        #expect(CatSlideSolver.minimumMoves(b) == 2)
        let first = try #require(CatSlideSolver.nextMove(b))
        #expect(first.piece != CatSlideBoard.catIndex, "先に本棚をどける")
        var current = b
        for move in path { current = try #require(current.applying(move)) }
        #expect(current.isSolved)
    }

    @Test("おそうじロボが出口の段をふさいだら解けない（ヒントは出ない）")
    func deadEnd() throws {
        let b = try board([
            "......",
            "......",
            "CC.aa.",
            "......",
            "......",
            "......",
        ])
        #expect(CatSlideSolver.solve(b) == nil)
        #expect(CatSlideSolver.nextMove(b) == nil)
    }

    @Test("解けている盤では次の一手を出さない")
    func solvedHasNoHint() throws {
        let b = try board([
            "......",
            "......",
            "....CC",
            "......",
            "......",
            "......",
        ])
        #expect(b.isSolved)
        #expect(CatSlideSolver.nextMove(b) == nil)
        #expect(CatSlideSolver.minimumMoves(b) == 0)
    }

    @Test("★は最短なら 3、少し多めなら 2、それより多いと 1")
    func stars() {
        #expect(CatSlideRating.stars(moves: 4, minimum: 4) == 3)
        #expect(CatSlideRating.stars(moves: 6, minimum: 4) == 2)
        #expect(CatSlideRating.stars(moves: 7, minimum: 4) == 1)
        #expect(CatSlideRating.stars(moves: 15, minimum: 10) == 2)
        #expect(CatSlideRating.stars(moves: 16, minimum: 10) == 1)
        #expect(CatSlideRating.stars(moves: 1, minimum: 1) == 3)
        #expect(CatSlideRating.stars(moves: 3, minimum: 1) == 2)
    }
}
