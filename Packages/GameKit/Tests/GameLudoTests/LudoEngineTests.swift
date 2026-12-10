import Testing
import Foundation
import CoreEngine
@testable import GameLudo

@Suite("ルドー: CPU の駒選び")
struct LudoEngineTests {
    private let normal = LudoEngine(level: CPUStrength.normal.rawValue)

    @Test("動かせなければ nil、1 つだけならそれ")
    func trivial() {
        #expect(normal.bestMove(board: LudoBoard(), seat: .green, die: 3) == nil)
        let b = ludoBoard([.green: [5]])
        #expect(normal.bestMove(board: b, seat: .green, die: 3)?.piece == 0)
    }

    @Test("ふつう: ゴールに入れる手を最優先")
    func goalFirst() {
        // 駒 0 は 53 → 56（ゴール）。駒 1 は 10 → 13（黄のスタート = 安全マス）。
        let b = ludoBoard([.green: [53, 10]])
        let move = normal.bestMove(board: b, seat: .green, die: 3)
        #expect(move?.piece == 0 && move?.reachesGoal == true)
    }

    @Test("ふつう: 取る ＞ 安全マス ＞ 陣地から出す ＞ 一番進んだ駒")
    func priorities() {
        // 緑の 2 → 8 は★（外周 8）。緑の 20 → 26 は青のスタート（安全）。緑の 30 → 36 に黄を置けば取れる。
        let yellowAt36 = ludoProgress(of: .yellow, atTrack: 36)
        let captureBoard = ludoBoard([.green: [2, 30, -1, 40], .yellow: [yellowAt36]])
        #expect(normal.bestMove(board: captureBoard, seat: .green, die: 6)?.piece == 1, "取れる手が最優先（ゴール以外で）")

        let safeBoard = ludoBoard([.green: [2, 30, -1, 40]])
        #expect(normal.bestMove(board: safeBoard, seat: .green, die: 6)?.piece == 0, "取れないなら★へ")

        let enterBoard = ludoBoard([.green: [3, 30, -1, 40]])
        #expect(normal.bestMove(board: enterBoard, seat: .green, die: 6)?.piece == 2, "安全マスへ行けないなら陣地から出す")

        let advanceBoard = ludoBoard([.green: [3, 30, 41, 40]])
        #expect(normal.bestMove(board: advanceBoard, seat: .green, die: 2)?.piece == 2, "残りは一番進んだ駒")
    }

    @Test("簡単: 一番進んだ駒を動かす（取れる手があっても）")
    func easyMostAdvanced() {
        let yellowAt36 = ludoProgress(of: .yellow, atTrack: 36)
        let b = ludoBoard([.green: [2, 30, -1, 40], .yellow: [yellowAt36]])
        let easy = LudoEngine(level: CPUStrength.easy.rawValue)
        #expect(easy.bestMove(board: b, seat: .green, die: 6)?.piece == 3)
    }

    @Test("入門: 合法な手から選び、種が同じなら同じ手")
    func noviceIsLegalAndSeeded() {
        let b = ludoBoard([.green: [2, 30, -1, 40]])
        let legal = LudoRules.legalMoves(board: b, seat: .green, die: 6)
        let a = LudoEngine(level: CPUStrength.novice.rawValue, seed: 42).bestMove(board: b, seat: .green, die: 6)
        let again = LudoEngine(level: CPUStrength.novice.rawValue, seed: 42).bestMove(board: b, seat: .green, die: 6)
        #expect(a != nil && legal.contains(a!))
        #expect(a == again)
    }

    @Test("むずかしい: 取られる場所へは進まず、狙われている駒を逃がす")
    func hardAvoidsDanger() {
        let hard = LudoEngine(level: CPUStrength.hard.rawValue)
        // 緑の駒 0（外周 10）は 1 マス後ろの青に狙われている。3 で黄のスタート（外周 13・安全）へ逃がす。
        let escape = ludoBoard([.green: [10, 15], .blue: [ludoProgress(of: .blue, atTrack: 9)]])
        #expect(hard.bestMove(board: escape, seat: .green, die: 3)?.piece == 0)

        // 青が外周 12。駒 1 の 15 → 16 は青の 4 マス先で狙われる。駒 0 の 4 → 5 は青の後ろなので安全。
        // ふつうは一番進んだ駒 1 を動かし、むずかしいは危険を見て駒 0 を動かす。
        let threat = ludoBoard([.green: [4, 15], .blue: [ludoProgress(of: .blue, atTrack: 12)]])
        #expect(normal.bestMove(board: threat, seat: .green, die: 1)?.piece == 1)
        #expect(hard.bestMove(board: threat, seat: .green, die: 1)?.piece == 0)
    }

    @Test("CPU 同士で最後まで遊べる（どの強さでも盤が壊れず、誰かが勝つ）")
    func selfPlayTerminates() {
        for level in CPUStrength.allCases.map(\.rawValue) {
            var rng = SplitMix64(seed: UInt64(100 + level))
            var b = LudoBoard()
            var seat = LudoSeat.red
            var turns = 0
            while LudoRules.winner(of: b) == nil, turns < 5000 {
                var sixes = 0
                while true {
                    let die = Int(rng.next() % 6) + 1
                    sixes = die == 6 ? sixes + 1 : 0
                    if sixes >= LudoRules.maxSixesInRow { break }
                    if let m = LudoEngine(level: level, seed: rng.next()).bestMove(board: b, seat: seat, die: die) {
                        b = LudoRules.apply(m, to: b)
                        #expect(LudoRules.isConsistent(b))
                    }
                    if LudoRules.winner(of: b) != nil || !LudoRules.grantsExtraRoll(die: die, sixesInRow: sixes) { break }
                }
                seat = seat.next
                turns += 1
            }
            #expect(LudoRules.winner(of: b) != nil, "強さ \(level) で決着しなかった")
        }
    }
}
