import SwiftUI
import Core

/// 会長の猫（ハチワレ）が主役のデモ「ねこのお散歩」の `GameModule` 登録口（企画倉庫・ハブの登録行はコメントアウト）。
public struct CatWalkModule: GameModule {
    public let id = "catwalk"
    public var title: String { tr("ねこのお散歩") }
    public var description: String { tr("全部の部屋を一度ずつ通る道順を見つけよう") }
    public var icon: Image { Image(systemName: "pawprint.fill") }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatWalkView(services: services))
    }
}
