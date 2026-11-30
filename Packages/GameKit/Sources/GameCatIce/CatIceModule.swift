import SwiftUI
import Core

/// 会長の猫（ハチワレ）が主役のデモ「つるつるフローリング」の `GameModule` 登録口（企画倉庫・ハブの登録行はコメントアウト）。
public struct CatIceModule: GameModule {
    public let id = "catice"
    public var title: String { tr("つるつるフローリング") }
    public var description: String { tr("止まるまで滑るねこを、ごはん皿の上で止めよう") }
    public var icon: Image { Image(systemName: "snowflake") }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatIceView(services: services))
    }
}
