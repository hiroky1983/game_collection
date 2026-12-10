import SwiftUI
import Core

/// ルドー（#3376）の `GameModule` 登録口。
///
/// 企画倉庫から v1.1.18 でハブに公開。
///
/// 名前は一般名の「ルドー」。他社のアプリ名・絵は使わない（Issue #3376）。
public struct LudoModule: GameModule {
    // **文字列リテラルで書く**（`LudoModel.gameID` を参照しない）。LP の顔ぶれ照合
    // （`Scripts/check-lp-game-list.sh`）が `public let id = "..."` を静的に読み取るため。
    // `LudoModel.gameID` との一致は `LudoModuleTests` が機械的に確かめる。
    public let id = "ludo"
    public var title: String { tr("ルドー") }
    public var description: String { tr("サイコロで 4 つの駒をゴールへ！CPU 3 人と対戦") }
    public var icon: Image { Image(systemName: "die.face.6.fill") }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(LudoView(services: services))
    }
}
