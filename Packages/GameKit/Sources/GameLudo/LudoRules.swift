import Foundation

/// ルドーのルール（純関数）。盤の座標は `LudoGeometry`、駒の位置の数え方は `LudoBoard` を参照。
///
/// - 陣地の駒は **6** を出したときだけ自分のスタートマスへ出せる（出すのに目を使い、進まない）。
/// - 外周 → 自分の色の直線 → ゴール。ゴールには**ちょうどの目**で入る（超える目では動かせない）。
/// - 相手の駒のマスにちょうど止まると、そのマスの相手の駒をすべて陣地へ戻す。
///   ただし**各色のスタートマスと★のマス**（`isSafe`）では取れず、色の違う駒が同居する。
/// - 自分の駒どうしは同じマスに重ねてよい（重ねても壁にはならない）。
public enum LudoRules {
    /// 3 回続けて 6 を出したら、その目は使えず手番が終わる。
    public static let maxSixesInRow = 3

    /// 外周の位置が安全マス（スタートマス・★）か。
    public static func isSafe(trackIndex: Int) -> Bool {
        LudoGeometry.startTrackIndices.contains(trackIndex) || LudoGeometry.starTrackIndices.contains(trackIndex)
    }

    /// `seat` が目 `die` で動かせる手。駒の番号の順に並ぶ（決定的）。
    public static func legalMoves(board: LudoBoard, seat: LudoSeat, die: Int) -> [LudoMove] {
        guard (1...6).contains(die) else { return [] }
        var moves: [LudoMove] = []
        for piece in 0..<LudoBoard.piecesPerSeat {
            let from = board.position(seat, piece)
            let to: Int
            if from == LudoBoard.yard {
                guard die == 6 else { continue }
                to = 0
            } else {
                guard from < LudoBoard.goal, from + die <= LudoBoard.goal else { continue }
                to = from + die
            }
            moves.append(LudoMove(seat: seat, piece: piece, from: from, to: to,
                                  captures: captures(board: board, seat: seat, landingAt: to)))
        }
        return moves
    }

    /// `seat` の駒が進み具合 `progress` に止まったときに陣地へ戻す相手の駒。
    public static func captures(board: LudoBoard, seat: LudoSeat, landingAt progress: Int) -> [LudoPieceRef] {
        guard let t = LudoBoard.trackIndex(seat: seat, progress: progress), !isSafe(trackIndex: t) else { return [] }
        var result: [LudoPieceRef] = []
        for other in LudoSeat.allCases where other != seat {
            for piece in 0..<LudoBoard.piecesPerSeat
            where LudoBoard.trackIndex(seat: other, progress: board.position(other, piece)) == t {
                result.append(LudoPieceRef(seat: other, piece: piece))
            }
        }
        return result
    }

    /// 手を適用した盤。
    public static func apply(_ move: LudoMove, to board: LudoBoard) -> LudoBoard {
        var b = board
        b.progress[move.seat.rawValue][move.piece] = move.to
        for c in move.captures {
            b.progress[c.seat.rawValue][c.piece] = LudoBoard.yard
        }
        return b
    }

    /// 6 を出したらもう 1 回振れるか（3 回続けた 6 は対象外）。
    public static func grantsExtraRoll(die: Int, sixesInRow: Int) -> Bool {
        die == 6 && sixesInRow < maxSixesInRow
    }

    /// 4 駒すべてをゴールに入れた席（先に揃った 1 席）。
    public static func winner(of board: LudoBoard) -> LudoSeat? {
        LudoSeat.allCases.first { board.hasWon($0) }
    }

    /// 中断データから読んだ盤が壊れていないか（4 席 × 4 駒・値の範囲）。
    public static func isConsistent(_ board: LudoBoard) -> Bool {
        board.progress.count == LudoSeat.allCases.count
            && board.progress.allSatisfy { row in
                row.count == LudoBoard.piecesPerSeat && row.allSatisfy { (LudoBoard.yard...LudoBoard.goal).contains($0) }
            }
    }

    /// 相手の駒に取られうるか（外周の安全でないマスで、相手の駒が 1〜6 マス後ろにいる）。CPU の評価用。
    public static func isThreatened(board: LudoBoard, seat: LudoSeat, progress: Int) -> Bool {
        threatCount(board: board, seat: seat, progress: progress) > 0
    }

    /// `seat` の駒が `progress` にいるとき、1〜6 マス後ろにいる相手の駒の数。
    /// 陣地の相手の駒も、スタートマスが 1〜6 マス後ろなら 6 で出てから狙えるが、ここでは数えない（簡単な評価）。
    static func threatCount(board: LudoBoard, seat: LudoSeat, progress: Int) -> Int {
        guard let t = LudoBoard.trackIndex(seat: seat, progress: progress), !isSafe(trackIndex: t) else { return 0 }
        var count = 0
        for other in LudoSeat.allCases where other != seat {
            for piece in 0..<LudoBoard.piecesPerSeat {
                let p = board.position(other, piece)
                guard let ot = LudoBoard.trackIndex(seat: other, progress: p) else { continue }
                let distance = (t - ot + LudoBoard.trackLength) % LudoBoard.trackLength
                // 相手が外周を回り切る（直線へ曲がる）前に届く距離だけ。
                guard (1...6).contains(distance), p + distance <= LudoBoard.lastTrackProgress else { continue }
                count += 1
            }
        }
        return count
    }
}
