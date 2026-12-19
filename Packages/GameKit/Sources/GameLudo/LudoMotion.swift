import Foundation
import CoreGraphics

/// ルドーの演出（駒が 1 マスずつ進む・サイコロが転がる・取った／ゴールした印）の長さと、途中に見せる盤面の純関数。
///
/// 盤面と出目は Model が一度に確定させる（ルールは触らない）。ここが決めるのは「確定までの間に何を見せるか」だけで、
/// Reduce Motion のときは View がこの途中を飛ばして確定の盤面だけを出す。
enum LudoMotion {
    /// 駒の移動演出がまだ終わっていないか（手が確定していて、その演出が完了済みでない）。
    /// 人間の追加ロールの受付と CPU の自動進行の両方がこれで待つ。
    static func isWalkPending(pending: LudoWalkKey?, finished: LudoWalkKey?) -> Bool {
        pending != nil && pending != finished
    }

    /// 駒が 1 マス進む間隔（秒）。6 マスで 0.66 秒かかり、CPU の次のロール（`cpuDelay` 0.6 秒）より長いので、
    /// CPU の自動進行は `isWalkPending` が false になるまで待たせる（#3591）。
    static let stepDuration: TimeInterval = 0.11
    /// 取られた駒が陣地へ戻る動きの長さ（秒）。1 マスより長くして「飛ばされた」ことを見せる。
    static let returnDuration: TimeInterval = 0.35
    /// サイコロが転がってから止まるまで（秒）。CPU が振ってから動かすまで（0.6 秒）の中に収める。
    static let rollDuration: TimeInterval = 0.45
    /// 転がっている間に目を切り替える間隔（秒）。
    static let flickerStep: TimeInterval = 0.06
    /// 取った・ゴールした印（輪が広がって消える）の長さ（秒）。
    static let burstDuration: TimeInterval = 0.6
    /// 案内役の猫が喜ぶ・驚く顔を見せている長さ（秒）。
    static let reactionDuration: TimeInterval = 1.6

    /// 駒が通る進み具合の列（出発のマスは含まない・最後が着地）。陣地から出す手はスタートマスの 1 つだけ。
    static func walkPath(_ move: LudoMove) -> [Int] {
        guard !move.entersBoard, move.to > move.from else { return [move.to] }
        return Array((move.from + 1)...move.to)
    }

    /// 取られた駒が、取られる直前にいた位置（取られた色から見た進み具合）。取りは外周でしか起きない。
    static func capturedProgress(of victim: LudoSeat, by move: LudoMove) -> Int? {
        guard let t = LudoBoard.trackIndex(seat: move.seat, progress: move.to) else { return nil }
        return (t - victim.startTrackIndex + LudoBoard.trackLength) % LudoBoard.trackLength
    }

    /// 演出の途中に見せる盤面。`step` は `walkPath` の何番目まで進んだか（-1 は出発のマス）。
    /// 着地するまでは、取られる駒を元のマスに残す。着地したら確定の盤面（`final`）そのもの。
    static func displayedBoard(final: LudoBoard, move: LudoMove, step: Int) -> LudoBoard {
        let path = walkPath(move)
        guard step < path.count - 1 else { return final }
        var board = final
        board.progress[move.seat.rawValue][move.piece] = step < 0 ? move.from : path[step]
        for victim in move.captures {
            if let p = capturedProgress(of: victim.seat, by: move) {
                board.progress[victim.seat.rawValue][victim.piece] = p
            }
        }
        return board
    }

    /// 転がっている途中に見せる目（1〜6）。`tick` が 1 進むごとに必ず違う目になる（サイコロ役づくりと同じ作り）。
    /// 乱数は使わない（出目の乱数列を消費しない）。
    static func flickerFace(final: Int, tick: Int) -> Int {
        let raw = tick &* 7 &+ final
        return ((raw % 6) + 6) % 6 + 1
    }

    /// 転がる動きの区切り（持ち上がる高さ pt・回る角度・そこへ着くまでの秒）。合計は `rollDuration`。
    static let tumbleSegments: [(lift: CGFloat, angle: Double, duration: TimeInterval)] = [
        (-16, 200, 0.15), (0, 330, 0.13), (-5, 360, 0.09), (0, 360, 0.08),
    ]
}

/// 案内役の猫の様子（盤の下の吹き出しの横）。絵は `CoreCatArt` の会長の猫。
enum LudoCatMood: Equatable {
    /// ふだん。
    case calm
    /// あなたが相手の駒を取った。
    case pounce
    /// あなたの駒がゴールした。
    case cheer
    /// あなたの駒が取られた。
    case surprised
    /// 勝った。
    case won
    /// 負けた。
    case lost

    /// 直前の手から、猫が見せる反応。あなたに関係の無い手なら nil。
    static func reaction(to move: LudoMove, human: LudoSeat) -> LudoCatMood? {
        if move.seat == human {
            if !move.captures.isEmpty { return .pounce }
            if move.reachesGoal { return .cheer }
            return nil
        }
        return move.captures.contains { $0.seat == human } ? .surprised : nil
    }
}
