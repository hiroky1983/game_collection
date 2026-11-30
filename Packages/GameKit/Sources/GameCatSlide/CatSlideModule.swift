import SwiftUI
import Core

/// 会長の猫（ハチワレ）が主役のデモ「ねこの通り道」の `GameModule` 登録口（企画倉庫・ハブの登録行はコメントアウト）。
/// 家具をずらして猫を窓辺へ出すスライドパズル（`CatSlideView`）。中断データは保存しない。
public struct CatSlideModule: GameModule {
    public let id = "catslide"
    public var title: String { tr("ねこの通り道") }
    public var description: String { tr("家具をずらして、ねこを日だまりの窓辺へ出そう") }
    public var icon: Image { Image(systemName: "sofa.fill") }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatSlideView(services: services))
    }
}
