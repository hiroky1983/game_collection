import Testing
@testable import GameCatJam

@Suite("ねこのおでかけの盤（読み込み・滑り・ドア）")
struct CatJamBoardTests {
    /// 横のサバ白（1 行目）、縦の黒（0〜1 行目・3 列目）、家具 1 つ。
    /// サバ白のドアは上の壁の 1〜2 列目（幅 2）、黒のドアは右の壁の 0〜1 行目（幅 2）。
    private let sample = CatJamBoard.parse([
        "...k",
        ".ggk",
        "#...",
        "....",
    ], doors: [
        CatJamDoor(.up, 1, width: 2, .gray),
        CatJamDoor(.right, 0, width: 2, .kuro),
    ])!

    @Test("文字の盤から猫・向き・家具を読む")
    func parsesBoard() {
        #expect(sample.width == 4 && sample.height == 4)
        #expect(sample.cats.count == 2)
        #expect(sample.cats[0].coat == .kuro && sample.cats[0].axis == .vertical)
        #expect(sample.cats[1].coat == .gray && sample.cats[1].axis == .horizontal)
        #expect(sample.positions == [CatJamCell(row: 0, column: 3), CatJamCell(row: 1, column: 1)])
        #expect(sample.furniture == [CatJamCell(row: 2, column: 0)])
    }

    @Test("大文字と小文字で、隣り合う同じ毛色の猫を書き分けられる")
    func upperCaseSeparatesSameCoat() throws {
        let board = try #require(CatJamBoard.parse(["ggGG", "...."], doors: [CatJamDoor(.up, 0, width: 2, .gray)]))
        #expect(board.cats.count == 2)
        #expect(board.cats.allSatisfy { $0.coat == .gray && $0.axis == .horizontal })
    }

    @Test("不正な盤は読まない（3 マスの猫・知らない文字・ドアのない毛色・壁からはみ出すドア・重なるドア）")
    func rejectsInvalidBoards() {
        let door = [CatJamDoor(.up, 0, width: 2, .gray)]
        #expect(CatJamBoard.parse(["ggg.", "...."], doors: door) == nil)
        #expect(CatJamBoard.parse(["zz..", "...."], doors: door) == nil)
        #expect(CatJamBoard.parse(["kk..", "...."], doors: door) == nil)
        #expect(CatJamBoard.parse(["gg..", "...."], doors: [CatJamDoor(.up, 3, width: 2, .gray)]) == nil)
        #expect(CatJamBoard.parse(["gg..", "...."],
                                  doors: [CatJamDoor(.up, 0, width: 2, .gray), CatJamDoor(.up, 1, width: 1, .gray)]) == nil)
        #expect(CatJamBoard.parse(["gg..", "..."], doors: door) == nil)
        #expect(CatJamBoard.parse([], doors: door) == nil)
        #expect(CatJamBoard.parse(["gg..", "...."], doors: door, sleepers: [CatJamCell(row: 1, column: 0): 2]) == nil,
                "ぐっすり猫の指定が空きマスを指している")
    }

    @Test("猫の絵は 6 色とも同梱の PNG から読める（コードで猫を描かない）")
    func everyCoatHasArt() {
        for coat in CatJamCoat.allCases {
            for pose in CatJamPose.allCases {
                #expect(CatJamArt.cgImage(coat, pose) != nil, "\(coat) の \(pose) の絵が読めない")
            }
        }
    }

    @Test("上下左右に、猫・家具・壁の手前まで滑れる")
    func reachStopsAtObstacles() throws {
        let grid = try #require(sample.occupancy())
        // サバ白（横・1 行目 1〜2 列）: 右は黒、左は 1 マス、上は 1 マス、下は 2 マス。
        #expect(sample.reach(1, .right, grid: grid) == 0)
        #expect(sample.reach(1, .left, grid: grid) == 1)
        #expect(sample.reach(1, .up, grid: grid) == 1)
        #expect(sample.reach(1, .down, grid: grid) == 2)
        // 黒（縦・3 列目 0〜1 行）: 下へ 2、左はサバ白にぶつかる。
        #expect(sample.reach(0, .down, grid: grid) == 2)
        #expect(sample.reach(0, .left, grid: grid) == 0)
    }

    @Test("家具は動かず、猫は家具を飛び越えない")
    func furnitureBlocks() throws {
        let moved = try #require(sample.applying(CatJamMove(cat: 1, direction: .left, distance: 1)))
        let grid = try #require(moved.occupancy())
        // サバ白（1 行目 0〜1 列）の下に家具（2 行目 0 列）。
        #expect(moved.reach(1, .down, grid: grid) == 0)
        #expect(moved.applying(CatJamMove(cat: 1, direction: .down, distance: 2)) == nil)
    }

    @Test("同じ毛色で、体が幅に収まるドアへ滑り込むと外へ出る（1 手）")
    func exitsThroughMatchingDoor() throws {
        // サバ白は上へ 1 マスで壁。上の壁の 1〜2 列目にサバ白のドア（幅 2）→ 外へ出られる。
        #expect(sample.exitDoor(1, .up) == CatJamDoor(.up, 1, width: 2, .gray))
        let out = try #require(sample.applying(CatJamMove(cat: 1, direction: .up, distance: 2)))
        #expect(out.positions[1] == nil)
        #expect(out.turn == 1)
        #expect(out.remainingCats == 1)
        // 黒は右の壁に接している。右の壁の 0〜1 行目に黒のドア（幅 2）→ 0 マス滑って外へ（距離 1）。
        #expect(sample.exitDoor(0, .right) != nil)
        let kuroOut = try #require(sample.applying(CatJamMove(cat: 0, direction: .right, distance: 1)))
        #expect(kuroOut.positions[0] == nil)
    }

    @Test("ドアから体がはみ出す・毛色が違う・壁まで届かないと出られない")
    func doesNotExitThroughWrongDoor() throws {
        // サバ白が左へ 1 マス（0〜1 列）ずれると、上のドア（1〜2 列）と合わない。
        let shifted = try #require(sample.applying(CatJamMove(cat: 1, direction: .left, distance: 1)))
        #expect(shifted.exitDoor(1, .up) == nil)
        #expect(shifted.applying(CatJamMove(cat: 1, direction: .up, distance: 2)) == nil)
        // 幅 1 のドアには横向きの猫は上から入れない（体の幅は 2）。
        let narrow = try #require(CatJamBoard.parse(["....", ".gg."], doors: [CatJamDoor(.up, 1, width: 1, .gray)]))
        #expect(narrow.exitDoor(0, .up) == nil)
        // 横向きの猫は左右の壁の幅 1 のドアなら頭から入れる。
        let side = try #require(CatJamBoard.parse(["....", ".gg."], doors: [CatJamDoor(.left, 1, width: 1, .gray)]))
        #expect(side.exitDoor(0, .left) != nil)
        #expect(side.exitDoor(0, .right) == nil)
        // 幅 2 ののれんには、体の幅 1 の向きでも入れる（会長 2026-12-20）。上下どちらの行に掛かっていても出られる。
        let wide = try #require(CatJamBoard.parse(["....", ".gg.", "...."], doors: [CatJamDoor(.left, 0, width: 2, .gray),
                                                                           CatJamDoor(.right, 1, width: 2, .gray)]))
        #expect(wide.exitDoor(0, .left) == CatJamDoor(.left, 0, width: 2, .gray))
        #expect(wide.exitDoor(0, .right) == CatJamDoor(.right, 1, width: 2, .gray))
        #expect(wide.applying(CatJamMove(cat: 0, direction: .left, distance: 2))?.isCleared == true)
        // 毛色が違うドア。
        let wrongCoat = try #require(CatJamBoard.parse(["gg..", "kk.."],
                                                       doors: [CatJamDoor(.up, 0, width: 2, .kuro), CatJamDoor(.down, 0, width: 2, .gray)]))
        #expect(wrongCoat.exitDoor(0, .up) == nil)
        // 途中にほかの猫がいて壁まで届かない。
        let blocked = try #require(CatJamBoard.parse(["....", "kk..", "gg.."],
                                                     doors: [CatJamDoor(.up, 0, width: 2, .gray), CatJamDoor(.down, 2, width: 2, .kuro)]))
        #expect(blocked.exitDoor(1, .up) == nil)
    }

    @Test("ぐっすり猫は、盤全体で決まった手数が指されるまで動かない")
    func sleeperWakesAfterTurns() throws {
        let board = try #require(CatJamBoard.parse(["gg..", "....", "kk.."],
                                                   doors: [CatJamDoor(.right, 0, width: 1, .gray), CatJamDoor(.right, 2, width: 1, .kuro)],
                                                   sleepers: [CatJamCell(row: 0, column: 0): 2]))
        #expect(!board.isAwake(0))
        #expect(board.turnsUntilAwake(0) == 2)
        #expect(board.applying(CatJamMove(cat: 0, direction: .down, distance: 1)) == nil)
        #expect(!board.legalMoves().contains { $0.cat == 0 })
        let one = try #require(board.applying(CatJamMove(cat: 1, direction: .up, distance: 1)))
        let two = try #require(one.applying(CatJamMove(cat: 1, direction: .down, distance: 1)))
        #expect(two.isAwake(0))
        #expect(two.applying(CatJamMove(cat: 0, direction: .right, distance: 3)) != nil)
    }

    @Test("全員出たらクリア")
    func clearedWhenAllCatsLeave() throws {
        var board = try #require(sample.applying(CatJamMove(cat: 1, direction: .up, distance: 2)))
        #expect(!board.isCleared)
        board = try #require(board.applying(CatJamMove(cat: 0, direction: .right, distance: 1)))
        #expect(board.isCleared)
        #expect(board.legalMoves().isEmpty)
    }

    @Test("指せる手は全部、盤を壊さない（重ならない・はみ出さない）")
    func legalMovesKeepBoardValid() throws {
        for stage in 1...CatJamStages.count {
            let board = CatJamStages.stage(stage).board
            for move in board.legalMoves() {
                let next = try #require(board.applying(move), "ステージ \(stage) の手 \(move) が指せない")
                #expect(next.occupancy() != nil, "ステージ \(stage) の手 \(move) で盤が壊れた")
            }
        }
    }

    @Test("1 マスの子ねこは、同じ毛色ののれんなら幅 1 でも幅 2 でも、どの壁からでも出られる")
    func kittenFitsWidthOneDoors() throws {
        let board = try #require(CatJamBoard.parse(["....", ".t..", "...."],
                                                   doors: [CatJamDoor(.up, 1, width: 1, .chatora), CatJamDoor(.left, 1, width: 1, .chatora),
                                                           CatJamDoor(.down, 0, width: 2, .chatora)]))
        #expect(board.cats.count == 1)
        #expect(board.cats[0].isKitten && board.cats[0].length == 1)
        #expect(board.exitDoor(0, .up) == CatJamDoor(.up, 1, width: 1, .chatora))
        #expect(board.exitDoor(0, .left) == CatJamDoor(.left, 1, width: 1, .chatora))
        #expect(board.exitDoor(0, .down) == CatJamDoor(.down, 0, width: 2, .chatora), "幅 2 ののれんにも収まる")
        #expect(board.exitDoor(0, .right) == nil, "右の壁にのれんが無い")
        let out = try #require(board.applying(CatJamMove(cat: 0, direction: .up, distance: 2)))
        #expect(out.isCleared)
    }

    @Test("子ねこは 1 マスぶんの場所しかふさがない")
    func kittenOccupiesOneCell() throws {
        let board = try #require(CatJamBoard.parse(["t...", "gg.."],
                                                   doors: [CatJamDoor(.right, 0, width: 1, .chatora), CatJamDoor(.right, 1, width: 1, .gray)]))
        let grid = try #require(board.occupancy())
        #expect(grid.filter { $0 >= 0 }.count == 3)
        let kitten = try #require(board.cats.firstIndex { $0.isKitten })
        #expect(board.reach(kitten, .right, grid: grid) == 3)
        #expect(board.cells(of: kitten).count == 1)
    }
}
