import CoreGraphics
import ImageIO
import SwiftUI

/// 会長の猫（グレーと白のハチワレ・赤い首輪に金の鈴）の絵を、猫が主役のゲームで共有する（ねこ第二弾のデモ）。
///
/// 絵は「おじさんちのねこさがし」（#2250）と同じ 9 枚の複製（出所と利用条件は
/// `docs/design/cat-puzzle-2250/README.md`「猫の絵の出所」）。長辺 192px。
/// GameCatPuzzle はまだ自分の `CatPuzzleArt` を使っている（出荷済みのゲームはこのデモでは触らない）。
///
/// 色違い: 「ねこは液体」（GameCatSort・#3569）は、この絵からグレーの毛と首輪の色だけを塗り替えた色違い
/// （6 毛色 × 寝る・伸び・顔）を `Scripts/generate-catsort-coats.py` で作って自分のリソースに同梱している。
/// 出所と利用条件はこの絵と同じ扱い。ここの 9 枚は塗り替えない（元の絵のまま）。
public enum CatArt {
    public enum Pose: String, CaseIterable, Sendable {
        /// 正面の顔。
        case faceNormal = "face_normal"
        /// びっくり顔。
        case faceWow = "face_wow"
        /// 寝ている・お腹を見せる・飛びかかる・伸び。
        case sleep, belly, pounce, stretch
        /// 立ち上がる・横向きに座る・正面に座る。
        case sitUp = "sit_up"
        case sitSide = "sit_side"
        case sitFront = "sit_front"
    }

    /// GameKit は macOS でもビルドされる（`swift test`）ので UIImage は使わず ImageIO で読む。
    private static let images: [Pose: CGImage] = {
        var out: [Pose: CGImage] = [:]
        for pose in Pose.allCases {
            if let url = Bundle.module.url(forResource: "cat_\(pose.rawValue)", withExtension: "png", subdirectory: "Cats"),
               let src = CGImageSourceCreateWithURL(url as CFURL, nil),
               let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                out[pose] = cg
            }
        }
        return out
    }()

    /// `Canvas` に描くときの絵。読めなければ nil（呼び出し側が記号に退避する）。
    public static func cgImage(_ pose: Pose) -> CGImage? { images[pose] }

    /// 絵の縦横比（幅 ÷ 高さ）。読めなければ 1。
    public static func aspect(_ pose: Pose) -> CGFloat {
        guard let cg = images[pose], cg.height > 0 else { return 1 }
        return CGFloat(cg.width) / CGFloat(cg.height)
    }

    /// 装飾なので VoiceOver は読まない。読み込めなかったときは SF Symbol に退避する。
    @ViewBuilder
    public static func image(_ pose: Pose) -> some View {
        if let cg = images[pose] {
            Image(decorative: cg, scale: 1).resizable().scaledToFit()
        } else {
            Image(systemName: "cat.fill").resizable().scaledToFit()
        }
    }
}
