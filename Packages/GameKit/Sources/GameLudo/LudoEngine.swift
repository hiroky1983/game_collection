import Foundation
import CoreEngine

/// CPU の駒選び。`CPUStrength` の 4 段階（入門 / 簡単 / ふつう / むずかしい）に対応する。
///
/// | 段階 | 中身 |
/// |---|---|
/// | 入門（-1） | 動かせる駒から無作為に 1 つ |
/// | 簡単（0） | 一番進んだ駒を動かす |
/// | ふつう（1） | ゴール ＞ 取る ＞ 安全マスへ ＞ 陣地から出す ＞ 一番進んだ駒 の順で選ぶ |
/// | むずかしい（2） | ふつうの順に、止まった先で取られる危険と、いまの場所から逃げる得まで足す |
///
/// 開始シートの説明（`LudoNewGameSheet`）はこの表と一致させること（#416）。
public struct LudoEngine: Sendable {
    public let level: Int
    /// 入門の無作為選択に使う乱数の種。nil なら毎回変わる。
    public let seed: UInt64?

    public init(level: Int, seed: UInt64? = nil) {
        self.level = level
        self.seed = seed
    }

    /// 出た目で動かす手。動かせなければ nil。
    public func bestMove(board: LudoBoard, seat: LudoSeat, die: Int) -> LudoMove? {
        let moves = LudoRules.legalMoves(board: board, seat: seat, die: die)
        guard !moves.isEmpty else { return nil }
        if moves.count == 1 { return moves[0] }
        switch CPUStrength.strength(for: level) {
        case .novice:
            var rng = SplitMix64(seed: seed ?? UInt64.random(in: 0...UInt64.max))
            return moves[Int(rng.next() % UInt64(moves.count))]
        case .easy:
            return argmax(moves) { Double($0.from) }
        case .normal:
            return argmax(moves) { Self.priorityScore($0) }
        case .hard:
            return argmax(moves) { Self.priorityScore($0) + Self.safetyScore($0, board: board) }
        }
    }

    /// 同点なら**先に並んだ手**（駒の番号の小さいほう）を選ぶ。同じ局面・同じ目なら同じ手になる。
    private func argmax(_ moves: [LudoMove], _ score: (LudoMove) -> Double) -> LudoMove {
        var best = moves[0], bestScore = -Double.infinity
        for m in moves {
            let v = score(m)
            if v > bestScore { bestScore = v; best = m }
        }
        return best
    }

    /// ふつうの優先順位を点数にしたもの。段の差（1000 / 500 / 200 / 150）が進み具合（最大 56）より大きいので、
    /// 上の段の条件を満たす手が必ず勝ち、同じ段の中では進んだ駒が勝つ。
    static func priorityScore(_ move: LudoMove) -> Double {
        var score = Double(max(0, move.from))
        if move.reachesGoal { score += 1000 }
        if !move.captures.isEmpty { score += 500 + Double(move.captures.count - 1) * 50 }
        if !move.entersBoard, landsSafe(move) { score += 200 }
        if move.entersBoard { score += 150 }
        return score
    }

    /// 止まった先が安全か（★・スタートマス・自分の色の直線）。
    static func landsSafe(_ move: LudoMove) -> Bool {
        guard move.to < LudoBoard.goal else { return false }
        if move.to >= LudoBoard.homeColumnStart { return true }
        guard let t = LudoBoard.trackIndex(seat: move.seat, progress: move.to) else { return false }
        return LudoRules.isSafe(trackIndex: t)
    }

    /// むずかしいの上乗せ: 動いた後に狙われる駒の数だけ減らし、いま狙われている駒を逃がせば足す。
    /// 進んだ駒ほど取られたときに失うものが大きいので、進み具合で重みを付ける。
    static func safetyScore(_ move: LudoMove, board: LudoBoard) -> Double {
        let after = LudoRules.apply(move, to: board)
        let lossWeight = 3 + Double(max(0, move.to)) * 0.08
        var score = 0.0
        score -= Double(LudoRules.threatCount(board: after, seat: move.seat, progress: move.to)) * 120 * lossWeight / 3
        if move.from >= 0 {
            let before = LudoRules.threatCount(board: board, seat: move.seat, progress: move.from)
            score += Double(before) * 90 * (3 + Double(move.from) * 0.08) / 3
        }
        return score
    }
}
