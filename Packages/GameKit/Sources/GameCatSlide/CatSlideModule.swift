import SwiftUI
import Core

/// ねこの通り道の `GameModule` 登録口（v1.1.19）。
public struct CatSlideModule: GameModule {
    public let id = "catslide"
    public var title: String { tr("ねこの通り道") }
    public var description: String { tr("家具をずらして、ねこを日だまりの窓辺へ出そう") }
    public var icon: Image { Image(systemName: "sofa.fill") }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatSlideView(services: services))
    }

    /// 1 手でも動かした、まだ解けていない盤だけが「続き」。判定は `CatSlideModel.init` の復元と同じ。
    public func hasResumableSnapshot(in snapshots: SnapshotStore) -> Bool {
        guard let snap = snapshots.load(CatSlideSnapshot.self, for: id) else { return false }
        return CatSlideSnapshot.isResumable(snap)
    }
}
