import SwiftUI
import Core

/// ねこの仕分けパズル「ねこ団子」の `GameModule` 登録口（#3569・企画倉庫のモック。ハブの登録行はコメントアウトのまま）。
/// 4 案は画面とエンジンを共有し（`CatSortView`）、ルールの差分は `CatSortRule.dango` が持つ。中断データは保存しない。
public struct CatSortDangoModule: GameModule {
    public let id = "catsortdango"
    private let rule = CatSortRule.dango
    public var title: String { rule.title }
    public var description: String { rule.hubDescription }
    public var icon: Image { Image(systemName: rule.iconName) }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatSortView(rule: rule, services: services))
    }
}
