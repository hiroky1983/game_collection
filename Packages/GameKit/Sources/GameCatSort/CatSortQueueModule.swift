import SwiftUI
import Core

/// ねこの仕分けパズル「ごはん待ちの行列」の `GameModule` 登録口（#3569・企画倉庫のモック。ハブの登録行はコメントアウトのまま）。
/// 4 案は画面とエンジンを共有し（`CatSortView`）、ルールの差分は `CatSortRule.queue` が持つ。中断データは保存しない。
public struct CatSortQueueModule: GameModule {
    public let id = "catsortqueue"
    private let rule = CatSortRule.queue
    public var title: String { rule.title }
    public var description: String { rule.hubDescription }
    public var icon: Image { Image(systemName: rule.iconName) }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatSortView(rule: rule, services: services))
    }
}
