import SwiftUI
import Core

/// 遊び方ごとの名前・1 行の遊び方・ハブのアイコン（#3569）。
extension CatSortRule {
    var gameID: String { "catsort" + rawValue }

    var title: String {
        switch self {
        case .liquid: tr("ねこは液体")
        }
    }

    /// 画面上部に出す 1 行の遊び方。
    var howTo: String {
        switch self {
        case .liquid: tr("上の同じ毛色をまとめて注ごう。同じ毛色か空の器にだけ入る")
        }
    }

    /// ハブのカードの一言説明。
    var hubDescription: String {
        switch self {
        case .liquid: tr("とろっと注いで、同じ毛色の猫を器にそろえよう")
        }
    }

    var iconName: String {
        switch self {
        case .liquid: "drop.fill"
        }
    }

    /// 器の呼び名（読み上げ用）。
    var containerName: String {
        switch self {
        case .liquid: tr("器")
        }
    }
}

extension CatSortRejection {
    func message(rule: CatSortRule) -> String {
        switch self {
        case .emptySource: tr("そこには猫がいない")
        case .full: tr("いっぱいで入らない")
        case .mismatch: tr("一番上が同じ毛色か、空のところにだけ置ける")
        case .yarnMismatch: tr("毛糸玉は空の器か毛糸玉の上、かごにだけ置ける")
        case .basketOnlyYarn: tr("かごには毛糸玉だけ入る")
        }
    }
}
