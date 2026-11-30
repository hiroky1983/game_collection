import SwiftUI
import Core

/// 遊び方ごとの名前・1 行の遊び方・ハブのアイコン（#3569）。
extension CatSortRule {
    var gameID: String { "catsort" + rawValue }

    var title: String {
        switch self {
        case .liquid: tr("ねこは液体")
        case .queue: tr("ごはん待ちの行列")
        case .mother: tr("迷子の子猫")
        case .dango: tr("ねこ団子")
        }
    }

    /// 画面上部に出す 1 行の遊び方。
    var howTo: String {
        switch self {
        case .liquid: tr("上の同じ柄をまとめて注ごう。同じ柄か空の器にだけ入る")
        case .queue: tr("最後尾の1匹を同じ柄か空の列へ。満員でそろうとごはん")
        case .mother: tr("子猫を同じ柄の上か空き座布団へ。母猫は動かない")
        case .dango: tr("こたつの一番上を1匹ずつ。そろったこたつは丸くなる")
        }
    }

    /// ハブのカードの一言説明。
    var hubDescription: String {
        switch self {
        case .liquid: tr("とろっと注いで、同じ柄の猫を器にそろえよう")
        case .queue: tr("行列を並べ替えて、おじさんにごはんをもらおう")
        case .mother: tr("子猫をお母さんの寝床へ帰してあげよう")
        case .dango: tr("こたつに猫を積んで、同じ柄で丸くならせよう")
        }
    }

    var iconName: String {
        switch self {
        case .liquid: "drop.fill"
        case .queue: "fork.knife"
        case .mother: "heart.fill"
        case .dango: "snowflake"
        }
    }

    /// 器の呼び名（読み上げ用）。
    var containerName: String {
        switch self {
        case .liquid: tr("器")
        case .queue: tr("列")
        case .mother: tr("寝床")
        case .dango: tr("こたつ")
        }
    }
}

extension CatSortRejection {
    func message(rule: CatSortRule) -> String {
        switch self {
        case .emptySource: tr("そこには猫がいない")
        case .motherStays: tr("母猫は動かない")
        case .locked: tr("そろったこたつはもう動かない")
        case .full: tr("いっぱいで入らない")
        case .mismatch: rule == .mother ? tr("同じ柄の上か、空き座布団にだけ置ける") : tr("一番上が同じ柄か、空のところにだけ置ける")
        }
    }
}
