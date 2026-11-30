import SwiftUI
import Core

/// 会長の猫（ハチワレ）が主役のデモ「のびーるねこ」の `GameModule` 登録口（企画倉庫・ハブの登録行はコメントアウト）。
public struct CatSnakeModule: GameModule {
    public let id = "catsnake"
    public var title: String { tr("のびーるねこ") }
    public var description: String { tr("おやつを食べてのびるねこ。自分にぶつからずに全部食べよう") }
    public var icon: Image { Image(systemName: "fish.fill") }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatSnakeView(services: services))
    }
}
