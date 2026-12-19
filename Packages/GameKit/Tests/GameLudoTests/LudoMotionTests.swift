import Testing
import Foundation
@testable import GameLudo

/// 演出（駒が 1 マスずつ進む・サイコロが転がる・猫の反応）の途中の見せ方。盤面と出目は Model が確定させ、
/// ここは確定までに何を見せるかだけ（ルールは変えない）。
@Suite("ルドー: 演出")
struct LudoMotionTests {
    @Test("通るマスは出発の次から着地まで。陣地から出す手はスタートマスだけ")
    func walkPath() {
        #expect(LudoMotion.walkPath(LudoMove(seat: .red, piece: 0, from: 3, to: 7)) == [4, 5, 6, 7])
        #expect(LudoMotion.walkPath(LudoMove(seat: .red, piece: 0, from: LudoBoard.yard, to: 0)) == [0])
        #expect(LudoMotion.walkPath(LudoMove(seat: .red, piece: 0, from: 53, to: LudoBoard.goal)) == [54, 55, 56])
    }

    @Test("着地までは通っているマスに駒を置き、取られる駒を元のマスに残す。着地したら確定の盤面")
    func displayedBoardKeepsVictimUntilLanding() {
        // 赤の 3 → 7。緑の駒は赤から見て 7 の外周（取られて陣地へ）。
        let victimProgress = (LudoSeat.red.startTrackIndex + 7 - LudoSeat.green.startTrackIndex + 52) % 52
        let move = LudoMove(seat: .red, piece: 0, from: 3, to: 7, captures: [LudoPieceRef(seat: .green, piece: 0)])
        let final = ludoBoard([.red: [7, -1, -1, -1], .green: [-1, -1, -1, -1]])
        #expect(LudoMotion.capturedProgress(of: .green, by: move) == victimProgress)

        let start = LudoMotion.displayedBoard(final: final, move: move, step: -1)
        #expect(start.position(.red, 0) == 3)
        #expect(start.position(.green, 0) == victimProgress)
        let midway = LudoMotion.displayedBoard(final: final, move: move, step: 1)
        #expect(midway.position(.red, 0) == 5)
        #expect(midway.position(.green, 0) == victimProgress)
        #expect(LudoMotion.displayedBoard(final: final, move: move, step: 3) == final)
    }

    @Test("同じ盤面の外周は、取られた色から見ても同じマスを指す")
    func capturedProgressMatchesTrack() {
        let move = LudoMove(seat: .blue, piece: 1, from: 10, to: 20, captures: [LudoPieceRef(seat: .yellow, piece: 2)])
        let p = LudoMotion.capturedProgress(of: .yellow, by: move)!
        #expect(LudoBoard.trackIndex(seat: .yellow, progress: p) == LudoBoard.trackIndex(seat: .blue, progress: 20))
    }

    @Test("転がる途中の目は 1〜6 で、1 コマごとに必ず変わる。区切りの合計は転がる長さと同じ")
    func tumble() {
        for final in 1...6 {
            for tick in 0..<20 {
                let a = LudoMotion.flickerFace(final: final, tick: tick)
                let b = LudoMotion.flickerFace(final: final, tick: tick + 1)
                #expect((1...6).contains(a) && a != b)
            }
        }
        let total = LudoMotion.tumbleSegments.map(\.duration).reduce(0, +)
        #expect(abs(total - LudoMotion.rollDuration) < 0.001)
        #expect(LudoMotion.tumbleSegments.last?.lift == 0, "最後は着地している")
        #expect(LudoMotion.rollDuration < 0.6, "CPU が振ってから動かすまで（0.6 秒）に止まる")
    }

    @Test("猫はあなたが取ったら飛びつき、ゴールで喜び、取られたら驚く。関係の無い手では何もしない")
    func catReactions() {
        let capture = LudoMove(seat: .red, piece: 0, from: 3, to: 7, captures: [LudoPieceRef(seat: .green, piece: 0)])
        #expect(LudoCatMood.reaction(to: capture, human: .red) == .pounce)
        #expect(LudoCatMood.reaction(to: LudoMove(seat: .red, piece: 0, from: 53, to: 56), human: .red) == .cheer)
        let captured = LudoMove(seat: .green, piece: 0, from: 3, to: 7, captures: [LudoPieceRef(seat: .red, piece: 1)])
        #expect(LudoCatMood.reaction(to: captured, human: .red) == .surprised)
        let others = LudoMove(seat: .green, piece: 0, from: 3, to: 7, captures: [LudoPieceRef(seat: .blue, piece: 1)])
        #expect(LudoCatMood.reaction(to: others, human: .red) == nil)
        #expect(LudoCatMood.reaction(to: LudoMove(seat: .red, piece: 0, from: 3, to: 7), human: .red) == nil)
    }

    @Test("演出待ち: 手が確定していて演出が済んでいない間だけ true（CPU の自動進行も人間の追加ロールもこれで待つ・#3591）")
    func walkPending() {
        let a = LudoWalkKey(serial: 1, move: LudoMove(seat: .red, piece: 0, from: 3, to: 9))
        let b = LudoWalkKey(serial: 1, move: LudoMove(seat: .red, piece: 1, from: 3, to: 9))
        #expect(!LudoMotion.isWalkPending(pending: nil, finished: nil))
        #expect(LudoMotion.isWalkPending(pending: a, finished: nil))
        #expect(LudoMotion.isWalkPending(pending: b, finished: a))
        #expect(!LudoMotion.isWalkPending(pending: a, finished: a))
    }

    @Test("CPU の自動進行の task は演出待ちの間は止まる（View の配線）")
    func cpuTaskWaitsForWalk() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/GameLudo/LudoView.swift")
        let src = try String(contentsOf: url, encoding: .utf8)
        #expect(src.contains("paused: isHowToPlayOpen || showNewGame || isWalkPending"))
        #expect(src.contains("guard !isHowToPlayOpen, !showNewGame, !isWalkPending else { return }"))
    }
}
