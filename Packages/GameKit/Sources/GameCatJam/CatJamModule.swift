import SwiftUI
import Core

/// 「ねこのおでかけ」の `GameModule` 登録口（企画倉庫のデモ・ハブの登録行はコメントアウト）。
/// 毛色ちがいの会長の猫を、同じ毛色の猫ドア（のれん）から外へ出す色合わせのスライドパズル（`CatJamView`）。
/// 「ねこの通り道」（`GameCatSlide`）の色つき版。中断データは保存しない。
public struct CatJamModule: GameModule {
    public let id = "catjam"
    public var title: String { tr("ねこのおでかけ") }
    public var description: String { tr("ねこを同じ毛色ののれんへ滑らせて、お庭へおでかけさせよう") }
    public var icon: Image { Image(systemName: "door.left.hand.open") }

    public init() {}

    @MainActor public func makeView(services: GameServices) -> AnyView {
        AnyView(CatJamView(services: services))
    }
}
