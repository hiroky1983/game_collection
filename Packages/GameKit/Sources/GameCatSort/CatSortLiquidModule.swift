import SwiftUI
import Core

/// ねこの仕分けパズル「ねこは液体」の `GameModule` 登録口（#3569・企画倉庫のモック。ハブの登録行はコメントアウトのまま）。
/// 4 案は画面とエンジンを共有し（`CatSortView`）、ルールの差分は `CatSortRule.liquid` が持つ。中断データは保存しない。
public struct CatSortLiquidModule: GameModule {
    public let id = "catsortliquid"
    private let rule = CatSortRule.liquid
    public var title: String { rule.title }
    public var description: String { rule.hubDescription }
    public var icon: Image { Image(systemName: rule.iconName) }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatSortView(rule: rule, services: services))
    }
}
