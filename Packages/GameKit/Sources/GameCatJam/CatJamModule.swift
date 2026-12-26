import SwiftUI
import Core

/// ねこのおでかけの `GameModule` 登録口（v1.1.19）。
/// 毛色ちがいの会長の猫を、同じ毛色ののれんへ滑らせてお庭へおでかけさせる（`CatJamView`）。
public struct CatJamModule: GameModule {
    public let id = "catjam"
    public var title: String { tr("ねこのおでかけ") }
    public var description: String { tr("ペンキまみれのねこを同じ色の洗い場へ滑らせて、きれいにしてあげよう") }
    public var icon: Image { Image(systemName: "door.left.hand.open") }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatJamView(services: services))
    }

    /// 1 手でも動かした、まだ解けていない盤だけが「続き」。判定は `CatJamModel.init` の復元と同じ。
    public func hasResumableSnapshot(in snapshots: SnapshotStore) -> Bool {
        guard let snap = snapshots.load(CatJamSnapshot.self, for: id) else { return false }
        return CatJamSnapshot.isResumable(snap)
    }
}
