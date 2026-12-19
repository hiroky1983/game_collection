import Testing
import Foundation
@testable import GameLudo

/// 盤を手で組む。`seat` ごとに駒 4 つの進み具合（省略は陣地）。
func ludoBoard(_ rows: [LudoSeat: [Int]]) -> LudoBoard {
    var b = LudoBoard()
    for (seat, row) in rows {
        for (i, p) in row.enumerated() { b.progress[seat.rawValue][i] = p }
    }
    return b
}

/// 相手の駒を外周の絶対位置 `trackIndex` に置くための進み具合。
func ludoProgress(of seat: LudoSeat, atTrack trackIndex: Int) -> Int {
    (trackIndex - seat.startTrackIndex + LudoBoard.trackLength) % LudoBoard.trackLength
}

@Suite("ルドー: 盤の座標")
struct LudoGeometryTests {
    private func isInYard(_ c: LudoGeometry.Cell) -> Bool {
        (c.row < 6 || c.row > 8) && (c.col < 6 || c.col > 8)
    }

    @Test("外周は 52 マスで重複がなく、隣どうしは 1 マスずつつながって 1 周する（斜めは内側の角の 4 か所だけ）")
    func trackIsALoop() {
        let track = LudoGeometry.track
        #expect(track.count == 52)
        #expect(Set(track).count == 52)
        var diagonals = 0
        for i in track.indices {
            let a = track[i], b = track[(i + 1) % track.count]
            let dr = abs(a.row - b.row), dc = abs(a.col - b.col)
            #expect(max(dr, dc) == 1, "\(i) → \(i + 1) がつながっていない")
            if dr == 1 && dc == 1 {
                diagonals += 1
                // 斜めの一歩は中央の 3 × 3 の角をまたぐところ（例: (6, 5) → (5, 6)）だけ。
                #expect([a.row, b.row].contains(6) || [a.row, b.row].contains(8))
            }
            #expect(!isInYard(a), "\(i) が陣地の中にある")
            #expect(!((6...8).contains(a.row) && (6...8).contains(a.col)), "\(i) が中央のゴールにある")
        }
        #expect(diagonals == 4)
    }

    @Test("各色のスタートマスは自分の陣地の隣、ゴールの直線は外周の最後のマスから中央へつながる")
    func startsAndHomeColumns() {
        for seat in LudoSeat.allCases {
            let start = LudoGeometry.track[seat.startTrackIndex]
            let o = LudoGeometry.yardOrigin(seat)
            let touchesYard = (o.row..<(o.row + 6)).contains(start.row) || (o.col..<(o.col + 6)).contains(start.col)
            #expect(touchesYard, "\(seat) のスタートマスが陣地の隣でない")

            let column = LudoGeometry.homeColumn(seat)
            #expect(column.count == 5)
            let last = LudoGeometry.track[LudoBoard.trackIndex(seat: seat, progress: LudoBoard.lastTrackProgress)!]
            #expect(abs(last.row - column[0].row) + abs(last.col - column[0].col) == 1, "\(seat) の直線の入口がずれている")
            for i in 1..<column.count {
                #expect(abs(column[i].row - column[i - 1].row) + abs(column[i].col - column[i - 1].col) == 1)
            }
            let end = column[4]
            #expect((5...9).contains(end.row) && (5...9).contains(end.col), "\(seat) の直線が中央に届いていない")
            #expect(column.allSatisfy { !LudoGeometry.track.contains($0) }, "直線が外周と重なっている")
        }
    }

    @Test("★はスタートから 8 マス先の 4 か所で、スタートマスとは重ならない")
    func stars() {
        #expect(LudoGeometry.starTrackIndices == [8, 21, 34, 47])
        #expect(LudoGeometry.startTrackIndices == [0, 13, 26, 39])
        #expect(LudoGeometry.starTrackIndices.isDisjoint(with: LudoGeometry.startTrackIndices))
        #expect(LudoSeat.red.startTrackIndex == 39)
    }

    @Test("駒の中心は盤の中に収まり、陣地・ゴールの置き場は駒ごとに違う")
    func centers() {
        for seat in LudoSeat.allCases {
            for progress in LudoBoard.yard...LudoBoard.goal {
                let c = LudoGeometry.center(seat: seat, piece: 0, progress: progress)
                #expect((0...15).contains(c.x) && (0...15).contains(c.y))
            }
            let yards = (0..<4).map { LudoGeometry.center(seat: seat, piece: $0, progress: LudoBoard.yard) }
            #expect(Set(yards.map { "\($0.x),\($0.y)" }).count == 4)
            let goals = (0..<4).map { LudoGeometry.center(seat: seat, piece: $0, progress: LudoBoard.goal) }
            #expect(Set(goals.map { "\($0.x),\($0.y)" }).count == 4)
        }
    }

    @Test("同じマスに重なった駒は小さく 2 × 2 に並べる")
    func stackedLayout() {
        let b = ludoBoard([.red: [5, 5, -1, -1]])
        let placed = LudoPieceLayout.place(board: b)
        #expect(placed.count == 16)
        let reds = placed.filter { $0.ref.seat == .red && $0.ref.piece < 2 }
        #expect(reds.allSatisfy { $0.scale == LudoPieceLayout.stackedScale })
        #expect(reds[0].center != reds[1].center)
    }

    @Test("5 駒以上の同居は格子に並べ、駒の直径が格子間隔以下で重ならない（2〜4 駒の配置は変えない）")
    func manyStackedPiecesDoNotOverlap() {
        // 赤 4 + 青 4 + 黄 4 + 緑 4 = 16 駒をスタートマスに集める（5〜16 駒の各数を確かめる）。
        for count in 5...16 {
            var layout: [LudoSeat: [Int]] = [:]
            var left = count
            for seat in LudoSeat.allCases {
                let n = min(4, left); left -= n
                guard n > 0 else { continue }
                layout[seat] = Array(repeating: ludoProgress(of: seat, atTrack: 5), count: n) + Array(repeating: -1, count: 4 - n)
            }
            let b = ludoBoard(layout)
            let placed = LudoPieceLayout.place(board: b)
            let atSquare = placed.filter { b.progress[$0.ref.seat.rawValue][$0.ref.piece] != LudoBoard.yard }
            #expect(atSquare.count == count, "\(count) 駒")
            // マスの中心（格子は最初の行・列が埋まるので、駒の位置の最小と最大の中点が中心）。
            let xs = atSquare.map(\.center.x), ys = atSquare.map(\.center.y)
            let cx = (xs.min()! + xs.max()!) / 2, cy = (ys.min()! + ys.max()!) / 2
            for (i, a) in atSquare.enumerated() {
                for other in atSquare[(i + 1)...] {
                    let dist = hypot(a.center.x - other.center.x, a.center.y - other.center.y)
                    #expect(dist >= (a.scale + other.scale) / 2 - 1e-9, "\(count) 駒: 隣の駒と重なる")
                }
                // 駒がマス（1 × 1）からはみ出さない。
                #expect(abs(a.center.x - cx) + a.scale / 2 <= 0.5 + 1e-9)
                #expect(abs(a.center.y - cy) + a.scale / 2 <= 0.5 + 1e-9)
            }
        }
        // 2 駒の配置は従来のまま。
        let two = LudoPieceLayout.place(board: ludoBoard([.red: [5, 5, -1, -1]])).filter { $0.ref.seat == .red && $0.ref.piece < 2 }
        #expect(two.count == 2)
        #expect(two.allSatisfy { $0.scale == LudoPieceLayout.stackedScale })
    }
}

@Suite("ルドー: ルール")
struct LudoRulesTests {
    @Test("陣地の駒は 6 でだけスタートマスへ出せる")
    func enterOnlyWithSix() {
        let b = LudoBoard()
        for die in 1...5 {
            #expect(LudoRules.legalMoves(board: b, seat: .red, die: die).isEmpty)
        }
        let moves = LudoRules.legalMoves(board: b, seat: .red, die: 6)
        #expect(moves.count == 4)
        #expect(moves.allSatisfy { $0.from == LudoBoard.yard && $0.to == 0 && $0.entersBoard })
    }

    @Test("出た目だけ進む。ゴールはちょうどの目でだけ入れ、超える目では動かせない")
    func exactGoal() {
        let b = ludoBoard([.red: [10, 53, 56, -1]])
        let three = LudoRules.legalMoves(board: b, seat: .red, die: 3)
        #expect(three.map(\.piece) == [0, 1])
        #expect(three.first { $0.piece == 0 }?.to == 13)
        #expect(three.first { $0.piece == 1 }?.to == LudoBoard.goal)
        #expect(three.first { $0.piece == 1 }?.reachesGoal == true)
        let four = LudoRules.legalMoves(board: b, seat: .red, die: 4)
        #expect(four.map(\.piece) == [0], "53 から 4 はゴールを超えるので動かせない・ゴールの駒は動かない")
    }

    @Test("外周の最後から自分の色の直線へ曲がる（他の色の直線には入らない）")
    func turnIntoHomeColumn() {
        let b = ludoBoard([.red: [48]])
        let move = LudoRules.legalMoves(board: b, seat: .red, die: 5).first!
        #expect(move.to == 53)
        #expect(LudoBoard.trackIndex(seat: .red, progress: 53) == nil)
        let cell = LudoGeometry.center(seat: .red, piece: 0, progress: 53)
        #expect(cell == CGPoint(x: 7.5, y: 11.5))
    }

    @Test("相手の駒のマスにちょうど止まると、その駒を陣地へ戻す")
    func capture() {
        // 赤の 3 → 7 は外周の 46。緑を 46 に置く。
        let greenAt = ludoProgress(of: .green, atTrack: 46)
        let b = ludoBoard([.red: [3], .green: [greenAt, 10]])
        let move = LudoRules.legalMoves(board: b, seat: .red, die: 4).first { $0.piece == 0 }!
        #expect(move.captures == [LudoPieceRef(seat: .green, piece: 0)])
        let after = LudoRules.apply(move, to: b)
        #expect(after.position(.red, 0) == 7)
        #expect(after.position(.green, 0) == LudoBoard.yard)
        #expect(after.position(.green, 1) == 10, "ほかの駒は動かない")
    }

    @Test("同じマスにいる相手の駒はまとめて戻す（色が違っても）")
    func captureMany() {
        let t = 46
        let b = ludoBoard([.red: [3], .green: [ludoProgress(of: .green, atTrack: t), ludoProgress(of: .green, atTrack: t)],
                           .blue: [ludoProgress(of: .blue, atTrack: t)]])
        let move = LudoRules.legalMoves(board: b, seat: .red, die: 4).first { $0.piece == 0 }!
        #expect(move.captures.count == 3)
        let after = LudoRules.apply(move, to: b)
        #expect(after.yardCount(.green) == 4 && after.yardCount(.blue) == 4)
    }

    @Test("★とスタートマスでは取れない（同居する）")
    func safeSquares() {
        // 赤 3 → 8 は外周の 47（★）。
        let star = ludoBoard([.red: [3], .yellow: [ludoProgress(of: .yellow, atTrack: 47)]])
        let toStar = LudoRules.legalMoves(board: star, seat: .red, die: 5).first { $0.piece == 0 }!
        #expect(LudoRules.isSafe(trackIndex: 47))
        #expect(toStar.captures.isEmpty)
        // 赤 9 → 13 は外周の 0（緑のスタートマス）。
        let start = ludoBoard([.red: [9], .green: [0]])
        let toStart = LudoRules.legalMoves(board: start, seat: .red, die: 4).first { $0.piece == 0 }!
        #expect(toStart.captures.isEmpty)
        // 陣地から出たスタートマスに相手がいても取らない。
        let entering = ludoBoard([.green: [ludoProgress(of: .green, atTrack: 39)]])
        #expect(LudoRules.legalMoves(board: entering, seat: .red, die: 6).allSatisfy { $0.captures.isEmpty })
    }

    @Test("自分の色の直線とゴールにいる駒は取られない")
    func homeColumnIsUntouchable() {
        let b = ludoBoard([.red: [52]])
        for seat in LudoSeat.allCases where seat != .red {
            #expect(LudoRules.captures(board: b, seat: seat, landingAt: 30).isEmpty)
        }
    }

    @Test("6 はもう 1 回振れるが、3 回続いた 6 は対象外")
    func extraRoll() {
        #expect(LudoRules.grantsExtraRoll(die: 6, sixesInRow: 1))
        #expect(LudoRules.grantsExtraRoll(die: 6, sixesInRow: 2))
        #expect(!LudoRules.grantsExtraRoll(die: 6, sixesInRow: 3))
        #expect(!LudoRules.grantsExtraRoll(die: 5, sixesInRow: 0))
    }

    @Test("4 駒すべてゴールで勝ち")
    func winner() {
        #expect(LudoRules.winner(of: LudoBoard()) == nil)
        #expect(LudoRules.winner(of: ludoBoard([.yellow: [56, 56, 56, 56]])) == .yellow)
        #expect(LudoRules.winner(of: ludoBoard([.yellow: [56, 56, 56, 55]])) == nil)
    }

    @Test("中断データの盤の検査")
    func consistency() {
        #expect(LudoRules.isConsistent(LudoBoard()))
        #expect(!LudoRules.isConsistent(LudoBoard(progress: [[0, 0, 0]])))
        #expect(!LudoRules.isConsistent(ludoBoard([.red: [57]])))
        #expect(!LudoRules.isConsistent(ludoBoard([.red: [-2]])))
    }

    @Test("1〜6 マス後ろに相手の駒がいる安全でないマスは狙われている")
    func threats() {
        // 赤の 7（外周 46）の 3 マス後ろ（外周 43）に青。
        let b = ludoBoard([.red: [7], .blue: [ludoProgress(of: .blue, atTrack: 43)]])
        #expect(LudoRules.isThreatened(board: b, seat: .red, progress: 7))
        #expect(!LudoRules.isThreatened(board: b, seat: .red, progress: 8), "★は狙われない")
        // 外周を回り切る直前の相手は、直線へ曲がるので届かない。
        // 青の 49（外周 23）から 赤の外周 27 は 4 マス先だが、青は 50 を越えると直線へ曲がる。
        let blueNearHome = ludoBoard([.red: [ludoProgress(of: .red, atTrack: 27)], .blue: [49]])
        #expect(!LudoRules.isThreatened(board: blueNearHome, seat: .red, progress: ludoProgress(of: .red, atTrack: 27)))
    }
}
