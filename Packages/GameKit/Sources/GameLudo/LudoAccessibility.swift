import Foundation

/// 盤の VoiceOver 読み上げ文（#188 のオセロと同じ作り）。純関数にして、View を組まずにテストできるようにする。
public enum LudoAccessibility {
    /// 駒の居場所の言い方（例: "陣地" / "スタートから 12 マス" / "ゴール前の直線 3 マス目" / "ゴール"）。
    public static func placeLabel(progress: Int) -> String {
        switch progress {
        case LudoBoard.yard: return tr("陣地")
        case LudoBoard.goal: return tr("ゴール")
        case LudoBoard.homeColumnStart...: return tr("ゴール前の直線 %lld マス目", progress - LudoBoard.homeColumnStart + 1)
        default: return tr("スタートから %lld マス", progress)
        }
    }

    /// 人間の駒 1 つの読み上げ文（例: "駒 2、スタートから 12 マス、動かせます"）。
    public static func pieceLabel(piece: Int, progress: Int, isMovable: Bool) -> String {
        var parts = [tr("駒 %lld", piece + 1), placeLabel(progress: progress)]
        if isMovable { parts.append(tr("動かせます")) }
        return parts.joined(separator: tr("、"))
    }

    /// 席ごとの要約（例: "緑、ゴール 1、陣地 2"）。
    public static func seatSummary(seat: LudoSeat, goal: Int, yard: Int) -> String {
        [seat.name, tr("ゴール %lld", goal), tr("陣地 %lld", yard)].joined(separator: tr("、"))
    }

    /// CPU の手番の締めの読み上げ文（#2280・#3062）。
    public static func cpuAnnouncement(event: LudoEvent?) -> String? {
        guard let event else { return nil }
        switch event {
        case let .moved(move):
            var text = move.entersBoard
                ? tr("%@が駒を出しました", move.seat.name)
                : move.reachesGoal
                    ? tr("%@の駒がゴールしました", move.seat.name)
                    : tr("%1$@が %2$lld マス進めました", move.seat.name, move.to - move.from)
            if !move.captures.isEmpty {
                text += tr("。%lld 個を陣地へ戻しました", move.captures.count)
            }
            return text
        case let .noMove(seat, die):
            return tr("%1$@は %2$lld で動かせません", seat.name, die)
        case let .threeSixes(seat):
            return tr("%@は 6 が 3 回続いたので交代です", seat.name)
        }
    }
}
