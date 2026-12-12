import Foundation
import CoreGraphics

/// ねこは液体の演出（注ぐ・跳ぶ・ぷるんと揺れる・そろう）の長さと、進み具合から形を決める純関数（#3569）。
///
/// 盤は Model が一度に確定させる（ルールは触らない）。ここが決めるのは「確定までの間に何を見せるか」だけで、
/// Reduce Motion のときは View がこの途中を飛ばして確定の盤だけを出す。
enum CatSortMotion {
    /// 注ぐ（跳ぶ）動きの長さ（秒）。
    static let pourDuration: TimeInterval = 0.72 * debugSlowFactor
    /// 注ぎ終わってからぷるんと揺れて収まるまで（秒）。
    static let settleDuration: TimeInterval = 0.55 * debugSlowFactor
    /// そろったときのきらきら（秒）。
    static let sparkleDuration: TimeInterval = 1.0 * debugSlowFactor
    /// 選んだ器の層が持ち上がるまで（秒）。
    static let liftDuration: TimeInterval = 0.16
    /// 断ったときの横揺れ（秒）。
    static let shakeDuration: TimeInterval = 0.36
    /// 固体が移動先に着地する進み具合（それまでは弧の上を跳んでいる）。
    static let solidLanding: CGFloat = 0.78

    static func clamp(_ x: CGFloat) -> CGFloat { min(1, max(0, x)) }
    static func easeOut(_ x: CGFloat) -> CGFloat { 1 - (1 - x) * (1 - x) }
    static func easeInOut(_ x: CGFloat) -> CGFloat { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }

    /// 流れの先頭（顔）の位置（弧の上の 0〜1）。前半で移動先まで届く。
    static func streamHead(_ p: CGFloat) -> CGFloat { easeOut(clamp(p / 0.5)) }
    /// 流れの後ろの端。少し遅れて動き出し、最後に移動先へ吸い込まれる。
    static func streamTail(_ p: CGFloat) -> CGFloat { easeInOut(clamp((p - 0.25) / 0.75)) }
    /// 移動先に溜まった割合（流れの先頭が届いてから、後ろの端が入りきるまで）。
    static func fillFraction(_ p: CGFloat) -> CGFloat { clamp((p - 0.4) / 0.6) }
    /// 固体の跳ぶ位置（弧の上の 0〜1）。
    static func hop(_ p: CGFloat) -> CGFloat { easeInOut(clamp(p / solidLanding)) }
    /// 注ぎ終わった層の上の縁の揺れ（だんだん小さく）。
    static func settleWobble(_ s: CGFloat) -> CGFloat { sin(s * .pi * 4) * (1 - s) }
    /// 断ったときの横のずれ（pt）。
    static func shake(_ s: CGFloat) -> CGFloat { 7 * sin(s * .pi * 3) * (1 - s) }
}

extension CatSortMotion {
    /// 動作確認用: 起動引数 `-catSortSlowMotion 10` で注ぐ演出をその倍の長さにする（途中のスクショを撮るため・DEBUG だけ）。
    static let debugSlowFactor: Double = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-catSortSlowMotion"), i + 1 < args.count, let factor = Double(args[i + 1]) {
            return max(1, factor)
        }
        #endif
        return 1
    }()
}

extension CatSortMotion {
    /// 最後の 1 手を注ぎ終えてから、クリアのカードを出すまで（秒）。そろって眠る猫と会長の猫を先に見せる。
    static let clearCardDelay: TimeInterval = 1.6
}
