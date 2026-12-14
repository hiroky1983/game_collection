import CoreGraphics
import ImageIO
import SwiftUI
import Core

/// 器の中の猫の絵（#3569）。**猫は会長の猫（CoreCatArt）の色違いの絵だけを使い、コードで猫を描かない**（会長 2026-12）。
///
/// 絵は `Resources/Cats/catsort_<毛色>_<ポーズ>.png`。`Scripts/generate-catsort-coats.py` が CoreCatArt の絵
/// （出所と利用条件は CoreCatArt と同じ＝docs/design/cat-puzzle-2250/README.md「猫の絵の出所」）から、グレーの毛だけを
/// 塗り替え、首輪の色を毛色ごとに変えて書き出す。ポーズは器の中（寝て丸くなる）・注ぐとき（伸び）・箱入り（顔）の 3 つ。
///
/// 色が見分けにくい人のために、毛色ごとに**首輪の色**と**首輪のチャームの形**（▲■★♥◆●）も変える。チャームは 5 色以上の盤だけに出す。
/// 寝ている・伸びている絵は首輪があごの下に隠れるので、チャームは描くときにあごの下へ重ねる（形の目印はここで描く）。
enum CatSortCatArt {
    enum Pose: String, CaseIterable {
        /// 寝て丸くなる（器の中の猫）。
        case sleep
        /// 伸び（注ぐときに隣の器へ伸びていく）。
        case stretch
        /// 正面の顔（段ボール箱から顔を出す）。
        case face = "face_normal"

        /// チャームを付ける所（絵の幅・高さに対する割合。絵の向きのまま）。
        var charmAnchor: CGPoint {
            switch self {
            case .sleep: CGPoint(x: 0.22, y: 0.74)
            case .stretch: CGPoint(x: 0.74, y: 0.78)
            case .face: CGPoint(x: 0.69, y: 0.90)
            }
        }
    }

    /// チャームの形（毛色ごとに 1 つ）。
    enum CharmShape {
        case circle, triangle, square, star, heart, diamond
    }

    /// GameKit は macOS でもビルドされる（`swift test`）ので UIImage は使わず ImageIO で読む。
    private static let images: [String: CGImage] = {
        var out: [String: CGImage] = [:]
        for coat in CatCoat.allCases {
            for pose in Pose.allCases {
                let name = fileName(coat, pose)
                if let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Cats"),
                   let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                   let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                    out[name] = image
                }
            }
        }
        return out
    }()

    static func fileName(_ coat: CatCoat, _ pose: Pose) -> String { "catsort_\(coat.fileKey)_\(pose.rawValue)" }

    /// 絵（読めなければ nil）。
    static func cgImage(_ coat: CatCoat, _ pose: Pose) -> CGImage? { images[fileName(coat, pose)] }

    /// 絵の縦横比（幅 ÷ 高さ）。
    static func aspect(_ pose: Pose) -> CGFloat {
        guard let image = cgImage(.gray, pose), image.height > 0 else { return 1 }
        return CGFloat(image.width) / CGFloat(image.height)
    }

    // MARK: - 描く

    /// 色違いの猫の絵を `rect` いっぱいに描く（縦横の拡大率が違ってよい＝器に合わせて体をつぶす・伸ばす）。
    /// `flipped` は左右反転。`charm` はチャームの直径（0 なら付けない）。
    static func draw(_ coat: CatCoat, _ pose: Pose, in rect: CGRect, flipped: Bool = false, charm: CGFloat = 0,
                     context: inout GraphicsContext) {
        var layer = context
        if flipped {
            layer.translateBy(x: rect.midX, y: 0)
            layer.scaleBy(x: -1, y: 1)
            layer.translateBy(x: -rect.midX, y: 0)
        }
        if let image = cgImage(coat, pose) {
            layer.draw(Image(decorative: image, scale: 1).interpolation(.high).antialiased(true), in: rect)
        } else {
            layer.draw(Image(systemName: "cat.fill"), in: rect)
        }
        guard charm > 0 else { return }
        let anchor = pose.charmAnchor
        let x = flipped ? rect.maxX - rect.width * anchor.x : rect.minX + rect.width * anchor.x
        drawCharm(coat, at: CGPoint(x: x, y: rect.minY + rect.height * anchor.y), diameter: charm, context: &context)
    }

    /// 首輪のチャーム（首輪の色の丸い札に、白い形）。
    static func drawCharm(_ coat: CatCoat, at center: CGPoint, diameter d: CGFloat, context: inout GraphicsContext) {
        let tag = CGRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d)
        context.fill(Path(ellipseIn: tag.insetBy(dx: -d * 0.08, dy: -d * 0.08)), with: .color(.white))
        context.fill(Path(ellipseIn: tag), with: .color(coat.collarColor))
        context.stroke(Path(ellipseIn: tag.insetBy(dx: -d * 0.08, dy: -d * 0.08)),
                       with: .color(Color(hex: 0x3A2E28).opacity(0.75)), lineWidth: max(0.8, d * 0.07))
        context.fill(charmPath(coat.charm, in: tag.insetBy(dx: d * 0.17, dy: d * 0.17)), with: .color(.white))
    }

    static func charmPath(_ shape: CharmShape, in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        switch shape {
        case .circle:
            return Path(ellipseIn: r.insetBy(dx: r.width * 0.08, dy: r.height * 0.08))
        case .square:
            return Path(r.insetBy(dx: r.width * 0.1, dy: r.height * 0.1))
        case .triangle:
            return Path { path in
                path.move(to: p(0.5, 0.0)); path.addLine(to: p(1.0, 0.92)); path.addLine(to: p(0.0, 0.92)); path.closeSubpath()
            }
        case .diamond:
            return Path { path in
                path.move(to: p(0.5, 0.0)); path.addLine(to: p(0.92, 0.5)); path.addLine(to: p(0.5, 1.0))
                path.addLine(to: p(0.08, 0.5)); path.closeSubpath()
            }
        case .star:
            return Path { path in
                let c = CGPoint(x: r.midX, y: r.midY + r.height * 0.05)
                let outer = r.width * 0.55
                let inner = outer * 0.45
                for i in 0..<10 {
                    let radius = i % 2 == 0 ? outer : inner
                    let angle = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
                    let point = CGPoint(x: c.x + cos(angle) * radius, y: c.y + sin(angle) * radius)
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                path.closeSubpath()
            }
        case .heart:
            return Path { path in
                path.move(to: p(0.5, 0.98))
                path.addCurve(to: p(0.0, 0.32), control1: p(0.18, 0.74), control2: p(0.0, 0.56))
                path.addArc(center: p(0.25, 0.3), radius: r.width * 0.25, startAngle: .degrees(180), endAngle: .degrees(0),
                            clockwise: false)
                path.addArc(center: p(0.75, 0.3), radius: r.width * 0.25, startAngle: .degrees(180), endAngle: .degrees(0),
                            clockwise: false)
                path.addCurve(to: p(0.5, 0.98), control1: p(1.0, 0.56), control2: p(0.82, 0.74))
                path.closeSubpath()
            }
        }
    }

    // MARK: - 箱入り猫

    /// 段ボール箱に入った猫 1 匹。`rect` は 1 匹ぶんの枠。猫は色違いの顔の絵で、首輪が箱のふちの上に見えるように出す。
    /// `charm` は首輪の目印の直径（0 なら出さない）。
    static func drawBoxed(coat: CatCoat, in rect: CGRect, unit u: CGFloat, charm: CGFloat, context: inout GraphicsContext) {
        let box = CGRect(x: rect.minX + u * 0.04, y: rect.minY + u * 0.40, width: rect.width - u * 0.08,
                         height: rect.height - u * 0.42)
        // 顔（箱より先に描いて、体を箱の前面で隠す）。
        let faceWidth = u * 0.98
        let faceHeight = faceWidth / aspect(.face)
        let face = CGRect(x: rect.midX - faceWidth / 2, y: box.minY + faceHeight * 0.1 - faceHeight,
                          width: faceWidth, height: faceHeight)
        draw(coat, .face, in: face, context: &context)

        let cardboard = Color(hex: 0xC9965E)
        let edge = Color(hex: 0x8A5F33)
        // 開いたふた（左右に倒れた三角）。
        for flip in [-1.0, 1.0] {
            let x = flip < 0 ? box.minX : box.maxX
            context.fill(Path { path in
                path.move(to: CGPoint(x: x, y: box.minY))
                path.addLine(to: CGPoint(x: x + flip * u * 0.16, y: box.minY - u * 0.18))
                path.addLine(to: CGPoint(x: x - flip * u * 0.22, y: box.minY - u * 0.10))
                path.closeSubpath()
            }, with: .color(Color(hex: 0xB88450)))
        }
        let front = Path(roundedRect: box, cornerRadius: u * 0.05)
        context.fill(front, with: .linearGradient(Gradient(colors: [Color(hex: 0xD8A86E), cardboard]),
                                                  startPoint: CGPoint(x: box.minX, y: box.minY),
                                                  endPoint: CGPoint(x: box.minX, y: box.maxY)))
        // ガムテープ（縦）。
        context.fill(Path(CGRect(x: box.midX - u * 0.08, y: box.minY, width: u * 0.16, height: box.height)),
                     with: .color(Color(hex: 0xE9D2A6).opacity(0.85)))
        context.stroke(front, with: .color(edge), lineWidth: max(1, u * 0.04))
        context.stroke(Path { path in
            path.move(to: CGPoint(x: box.minX, y: box.minY + u * 0.07))
            path.addLine(to: CGPoint(x: box.maxX, y: box.minY + u * 0.07))
        }, with: .color(edge.opacity(0.6)), lineWidth: max(0.8, u * 0.025))
        // 肉球のスタンプ。
        let pad = CGPoint(x: box.minX + box.width * 0.24, y: box.midY + u * 0.08)
        context.fill(Path(ellipseIn: CGRect(x: pad.x - u * 0.07, y: pad.y - u * 0.04, width: u * 0.14, height: u * 0.11)),
                     with: .color(edge.opacity(0.55)))
        for (dx, dy) in [(-0.08, -0.09), (0.0, -0.12), (0.08, -0.09)] {
            context.fill(Path(ellipseIn: CGRect(x: pad.x + u * dx - u * 0.03, y: pad.y + u * dy - u * 0.03,
                                                width: u * 0.06, height: u * 0.06)), with: .color(edge.opacity(0.55)))
        }
        // 首輪のチャームは箱の右肩に掛ける（顔の絵の首輪は箱のふちすれすれで小さいので、形の目印は大きめに出す）。
        guard charm > 0 else { return }
        drawCharm(coat, at: CGPoint(x: box.maxX - u * 0.26, y: box.minY + u * 0.22), diameter: charm, context: &context)
    }

    /// チャームの直径（猫 1 匹の基準の高さ `u` から）。小さい画面でも形が読めるよう 11pt を下限にする。
    static func charmDiameter(unit u: CGFloat) -> CGFloat { max(11, u * 0.36) }

    /// 首輪の目印を出し始める毛色の数（5 色目から）。
    static let charmCoatThreshold = 5
}

extension CatCoat {
    /// 絵のファイル名に使う名前（`Scripts/generate-catsort-coats.py` の COATS と同じ）。
    var fileKey: String {
        switch self {
        case .gray: "gray"
        case .chatora: "chatora"
        case .kuro: "kuro"
        case .cream: "cream"
        case .blue: "blue"
        case .choco: "choco"
        }
    }

    /// 読み上げ・説明に使う毛色の名前。
    var name: String {
        switch self {
        case .gray: tr("サバ白")
        case .chatora: tr("茶トラ")
        case .kuro: tr("黒")
        case .cream: tr("クリーム")
        case .blue: tr("ブルー")
        case .choco: tr("チョコ")
        }
    }

    /// 首輪の色（絵の首輪と同じ。`Scripts/generate-catsort-coats.py` の COATS と合わせる）。
    var collarColor: Color {
        switch self {
        case .gray: Color(hex: 0xC8262C)
        case .chatora: Color(hex: 0x2F6FD8)
        case .kuro: Color(hex: 0xE0AE0A)
        case .cream: Color(hex: 0x2E9E4A)
        case .blue: Color(hex: 0xE45E9C)
        case .choco: Color(hex: 0x8A4FD0)
        }
    }

    /// 首輪のチャームの形（色を使わない目印）。
    var charm: CatSortCatArt.CharmShape {
        switch self {
        case .gray: .triangle
        case .kuro: .square
        case .cream: .star
        case .choco: .heart
        case .chatora: .diamond
        case .blue: .circle
        }
    }
}
