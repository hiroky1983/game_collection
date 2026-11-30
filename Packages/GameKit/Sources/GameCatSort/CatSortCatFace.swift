import SwiftUI
import Core

/// 猫の顔（丸い顔＋耳＋柄の塗り分け）。モックなので画像は持たず図形で描く（#3569）。
///
/// 色覚の多様性に配慮して、柄は**色だけでなく形でも**見分けられるようにする:
/// ハチワレ = 顔の下半分が逆 V 字に白い / 三毛 = 左右に違う色のぶち / 黒 = 一面の黒に黄色い目 /
/// 茶トラ = おでこに太い横じま 3 本 / 白 = 無地に縁どり / サバトラ = おでこの M 字＋ほおの細いしま。
struct CatSortCatFace: View {
    let coat: CatCoat
    /// 丸くなって眠っている（こたつでそろったとき）。目を閉じた線にする。
    var sleeping = false
    /// 首輪（迷子の子猫の母猫の目印）。
    var collar = false

    var body: some View {
        Canvas { context, size in
            CatSortCatFace.draw(coat: coat, sleeping: sleeping, collar: collar, in: CGRect(origin: .zero, size: size),
                                context: &context)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    struct Palette {
        let base: Color
        let ear: (left: Color, right: Color)
        let eye: Color
        let outline: Color
    }

    static func palette(_ coat: CatCoat) -> Palette {
        let outline = Color(hex: 0x4A3B33)
        switch coat {
        case .hachiware:
            return Palette(base: Color(hex: 0x7D838D), ear: (Color(hex: 0x7D838D), Color(hex: 0x7D838D)),
                           eye: Color(hex: 0x2E2A28), outline: outline)
        case .mike:
            return Palette(base: Color(hex: 0xFFFBF2), ear: (Color(hex: 0xE8893A), Color(hex: 0x2F2B2A)),
                           eye: Color(hex: 0x2E2A28), outline: outline)
        case .kuro:
            return Palette(base: Color(hex: 0x29272B), ear: (Color(hex: 0x29272B), Color(hex: 0x29272B)),
                           eye: Color(hex: 0xF2C230), outline: Color(hex: 0x141214))
        case .chatora:
            return Palette(base: Color(hex: 0xF3A851), ear: (Color(hex: 0xF3A851), Color(hex: 0xF3A851)),
                           eye: Color(hex: 0x2E2A28), outline: outline)
        case .shiro:
            return Palette(base: Color(hex: 0xFFFFFF), ear: (Color(hex: 0xFFFFFF), Color(hex: 0xFFFFFF)),
                           eye: Color(hex: 0x3A7BC8), outline: outline)
        case .sabatora:
            return Palette(base: Color(hex: 0xB3B09F), ear: (Color(hex: 0xB3B09F), Color(hex: 0xB3B09F)),
                           eye: Color(hex: 0x2E2A28), outline: outline)
        }
    }

    static func draw(coat: CatCoat, sleeping: Bool, collar: Bool, in rect: CGRect, context: inout GraphicsContext) {
        let w = rect.width
        let h = rect.height
        let x0 = rect.minX
        let y0 = rect.minY
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x0 + x * w, y: y0 + y * h) }
        let palette = palette(coat)
        let line = max(1, w * 0.035)

        // 耳（顔より先に描いて、付け根を顔で隠す）。
        let leftEar = Path { path in
            path.move(to: p(0.10, 0.48)); path.addLine(to: p(0.16, 0.06)); path.addLine(to: p(0.46, 0.30)); path.closeSubpath()
        }
        let rightEar = Path { path in
            path.move(to: p(0.90, 0.48)); path.addLine(to: p(0.84, 0.06)); path.addLine(to: p(0.54, 0.30)); path.closeSubpath()
        }
        for (ear, color) in [(leftEar, palette.ear.left), (rightEar, palette.ear.right)] {
            context.fill(ear, with: .color(color))
            context.stroke(ear, with: .color(palette.outline), style: StrokeStyle(lineWidth: line, lineJoin: .round))
        }
        let innerEar = Color(hex: 0xF4A7B0)
        context.fill(Path { path in
            path.move(to: p(0.17, 0.40)); path.addLine(to: p(0.20, 0.16)); path.addLine(to: p(0.36, 0.30)); path.closeSubpath()
        }, with: .color(innerEar.opacity(coat == .kuro ? 0.5 : 0.9)))
        context.fill(Path { path in
            path.move(to: p(0.83, 0.40)); path.addLine(to: p(0.80, 0.16)); path.addLine(to: p(0.64, 0.30)); path.closeSubpath()
        }, with: .color(innerEar.opacity(coat == .kuro ? 0.5 : 0.9)))

        // 顔。
        let head = Path(ellipseIn: CGRect(x: x0 + w * 0.06, y: y0 + h * 0.20, width: w * 0.88, height: h * 0.76))
        context.fill(head, with: .color(palette.base))

        // 柄（顔の形で切り抜く）。
        context.drawLayer { layer in
            layer.clip(to: head)
            switch coat {
            case .hachiware:
                // 顔の下半分が逆 V 字に白い。
                layer.fill(Path { path in
                    path.move(to: p(0.0, 1.0)); path.addLine(to: p(0.0, 0.80)); path.addLine(to: p(0.5, 0.42))
                    path.addLine(to: p(1.0, 0.80)); path.addLine(to: p(1.0, 1.0)); path.closeSubpath()
                }, with: .color(.white))
            case .mike:
                // 左に茶のぶち、右に黒のぶち。
                layer.fill(Path(ellipseIn: CGRect(x: x0 - w * 0.10, y: y0 + h * 0.12, width: w * 0.55, height: h * 0.50)),
                           with: .color(Color(hex: 0xE8893A)))
                layer.fill(Path(ellipseIn: CGRect(x: x0 + w * 0.62, y: y0 + h * 0.10, width: w * 0.45, height: h * 0.42)),
                           with: .color(Color(hex: 0x2F2B2A)))
            case .chatora:
                // おでこに太い横じま 3 本。
                let stripe = Color(hex: 0xC2671F)
                for (index, y) in [0.27, 0.36, 0.45].enumerated() {
                    let half = 0.20 - CGFloat(index) * 0.04
                    layer.fill(Path(roundedRect: CGRect(x: x0 + w * (0.5 - half), y: y0 + h * y, width: w * half * 2,
                                                        height: h * 0.055), cornerRadius: h * 0.03),
                               with: .color(stripe))
                }
            case .sabatora:
                // おでこの M 字（縦の細いしま 3 本）と、ほおの細いしま。
                let stripe = Color(hex: 0x4F4C44)
                let thin = StrokeStyle(lineWidth: max(1, w * 0.04), lineCap: .round)
                for x in [0.40, 0.50, 0.60] {
                    layer.stroke(Path { path in path.move(to: p(x, 0.24)); path.addLine(to: p(x, 0.42)) },
                                 with: .color(stripe), style: thin)
                }
                for y in [0.62, 0.72] {
                    layer.stroke(Path { path in path.move(to: p(0.04, y)); path.addLine(to: p(0.22, y - 0.02)) },
                                 with: .color(stripe), style: thin)
                    layer.stroke(Path { path in path.move(to: p(0.96, y)); path.addLine(to: p(0.78, y - 0.02)) },
                                 with: .color(stripe), style: thin)
                }
            case .kuro, .shiro:
                break
            }
        }
        context.stroke(head, with: .color(palette.outline), lineWidth: line)

        // 目。
        if sleeping {
            for cx in [0.34, 0.66] {
                context.stroke(Path { path in
                    path.addArc(center: p(cx, 0.58), radius: w * 0.07, startAngle: .degrees(20), endAngle: .degrees(160),
                                clockwise: false)
                }, with: .color(coat == .kuro ? Color(hex: 0xF2C230) : palette.outline),
                               style: StrokeStyle(lineWidth: line * 1.2, lineCap: .round))
            }
        } else {
            for cx in [0.34, 0.66] {
                let eye = CGRect(x: x0 + w * (cx - 0.065), y: y0 + h * 0.52, width: w * 0.13, height: h * 0.15)
                context.fill(Path(ellipseIn: eye), with: .color(palette.eye))
                if coat == .kuro || coat == .shiro {
                    // 色のついた目には黒目を足す。
                    context.fill(Path(ellipseIn: eye.insetBy(dx: eye.width * 0.32, dy: eye.height * 0.12)),
                                 with: .color(Color(hex: 0x141214)))
                }
                context.fill(Path(ellipseIn: CGRect(x: eye.minX + eye.width * 0.22, y: eye.minY + eye.height * 0.15,
                                                    width: eye.width * 0.3, height: eye.width * 0.3)),
                             with: .color(.white.opacity(0.9)))
            }
        }
        // 鼻。
        context.fill(Path { path in
            path.move(to: p(0.45, 0.70)); path.addLine(to: p(0.55, 0.70)); path.addLine(to: p(0.50, 0.76)); path.closeSubpath()
        }, with: .color(Color(hex: 0xE07A86)))

        if collar {
            // 母猫の首輪（赤）と金の鈴。
            context.stroke(Path { path in
                path.addArc(center: p(0.5, 0.58), radius: w * 0.40, startAngle: .degrees(55), endAngle: .degrees(125),
                            clockwise: false)
            }, with: .color(Color(hex: 0xD83A34)), style: StrokeStyle(lineWidth: w * 0.07, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: x0 + w * 0.44, y: y0 + h * 0.90, width: w * 0.12, height: w * 0.12)),
                         with: .color(Color(hex: 0xF2C230)))
        }
    }
}

extension CatCoat {
    /// 読み上げ・説明に使う柄の名前。
    var name: String {
        switch self {
        case .hachiware: tr("ハチワレ")
        case .mike: tr("三毛")
        case .kuro: tr("黒")
        case .chatora: tr("茶トラ")
        case .shiro: tr("白")
        case .sabatora: tr("サバトラ")
        }
    }
}
