import SwiftUI
import Core

/// 器の中の柄違いの猫の描き方（#3569）。**猫の絵はここ 1 か所だけ**で描く（差し替えるときはこのファイルを替える）。
///
/// 盤（`CatSortBoardCanvas`）は「どの柄を・どの枠に・どの状態で」描くかだけを決めて、ここの関数を呼ぶ。
/// - `drawLiquid` / `drawLiquidFace`: 器の形に沿って溜まった、とろっとした猫の層（同じ柄の液体の連続を 1 つの層にまとめる）と、その顔。
/// - `drawBoxed`: 段ボール箱に入った猫（固体）。
/// - `drawSleepingBlob`: そろって一体化し、丸くなって眠る猫（ごほうび）。
/// - `drawStreamHead`: 注いでいる途中の、流れの先頭の顔。
/// - `drawFace`: 顔（耳・目・柄）。上の 4 つが使う。
///
/// 色覚の多様性に配慮して、柄は**色だけでなく形でも**見分けられるようにする:
/// ハチワレ = 顔の下半分が逆 V 字に白く、体に白い胸当て / 三毛 = 白地に茶と黒の大きなぶち /
/// 黒 = 一面の黒に黄色い目 / 茶トラ = おでこと体に太いしま / 白 = 無地に青い目 / サバトラ = おでこの M 字と体の細いしま。
enum CatSortCatArt {
    struct Palette {
        let base: Color
        /// 体の影の側・しま・輪郭。
        let deep: Color
        let ear: (left: Color, right: Color)
        let eye: Color
        let outline: Color
    }

    static func palette(_ coat: CatCoat) -> Palette {
        let outline = Color(hex: 0x4A3B33)
        switch coat {
        case .hachiware:
            return Palette(base: Color(hex: 0x7D838D), deep: Color(hex: 0x5E636C),
                           ear: (Color(hex: 0x7D838D), Color(hex: 0x7D838D)), eye: Color(hex: 0x2E2A28), outline: outline)
        case .mike:
            return Palette(base: Color(hex: 0xFFFBF2), deep: Color(hex: 0xE3D9C8),
                           ear: (Color(hex: 0xE8893A), Color(hex: 0x2F2B2A)), eye: Color(hex: 0x2E2A28), outline: outline)
        case .kuro:
            return Palette(base: Color(hex: 0x2B292E), deep: Color(hex: 0x18161A),
                           ear: (Color(hex: 0x2B292E), Color(hex: 0x2B292E)), eye: Color(hex: 0xF2C230),
                           outline: Color(hex: 0x100E10))
        case .chatora:
            return Palette(base: Color(hex: 0xF3A851), deep: Color(hex: 0xC2671F),
                           ear: (Color(hex: 0xF3A851), Color(hex: 0xF3A851)), eye: Color(hex: 0x2E2A28), outline: outline)
        case .shiro:
            return Palette(base: Color(hex: 0xFFFFFF), deep: Color(hex: 0xE6E2DC),
                           ear: (Color(hex: 0xFFFFFF), Color(hex: 0xFFFFFF)), eye: Color(hex: 0x3A7BC8), outline: outline)
        case .sabatora:
            return Palette(base: Color(hex: 0xB3B09F), deep: Color(hex: 0x4F4C44),
                           ear: (Color(hex: 0xB3B09F), Color(hex: 0xB3B09F)), eye: Color(hex: 0x2E2A28), outline: outline)
        }
    }

    // MARK: - 液体の猫の層

    /// 同じ柄の液体の猫 `count` 匹ぶんの層。`rect` は層の枠（下端は器の底。器の形での切り抜きは呼び出し側）。
    /// 上の縁はふくらんだ丸い背中にし、顔（耳・目）を層の上端からのぞかせる。猫 1 匹ごとに、丸めたしっぽの線で区切る。
    /// `wobble` は上の縁のぷるんとした揺れ（-1〜1）。`isBottom` は器の底の層（底の丸みまで塗る）。
    /// 顔は別に `drawLiquidFace` で、全部の層の体を描いたあとに描く（上の層に隠れないように）。
    static func drawLiquid(coat: CatCoat, count: Int, in rect: CGRect, unit u: CGFloat, wobble: CGFloat = 0,
                           isBottom: Bool = true, context: inout GraphicsContext) {
        let palette = palette(coat)
        let line = max(1, u * 0.04)
        // 上の縁: 真ん中が盛り上がった丸い背中。揺れは真ん中の高さを上下させる。
        let dome = u * (0.22 + 0.12 * wobble)
        let bottom = isBottom ? rect.maxY + u : rect.maxY
        let body = Path { path in
            path.move(to: CGPoint(x: rect.minX, y: bottom))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + u * 0.28))
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY - dome),
                              control: CGPoint(x: rect.minX + rect.width * 0.04, y: rect.minY - dome))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + u * 0.28),
                              control: CGPoint(x: rect.maxX - rect.width * 0.04, y: rect.minY - dome))
            path.addLine(to: CGPoint(x: rect.maxX, y: bottom))
            path.closeSubpath()
        }
        context.fill(body, with: .color(palette.base))
        context.drawLayer { layer in
            layer.clip(to: body)
            drawCoatPattern(coat, palette: palette, in: rect, unit: u, count: count, context: &layer)
            // 毛のつや（左上を明るく、下を少し暗く）。
            layer.fill(Path(rect.insetBy(dx: 0, dy: -u)),
                       with: .linearGradient(Gradient(colors: [.white.opacity(coat == .kuro ? 0.16 : 0.22), .clear,
                                                               .black.opacity(0.10)]),
                                             startPoint: CGPoint(x: rect.minX, y: rect.minY - dome),
                                             endPoint: CGPoint(x: rect.maxX * 0.4 + rect.minX * 0.6, y: rect.maxY)))
            // 1 匹ごとの区切り: 丸めたしっぽ（左右交互）。
            for index in 0..<count {
                let bottom = rect.maxY - CGFloat(index) * u
                let fromLeft = index % 2 == 0
                drawCurledTail(palette: palette, coat: coat, bottom: bottom, rect: rect, unit: u, fromLeft: fromLeft,
                               context: &layer)
            }
        }
        context.stroke(body, with: .color(palette.outline.opacity(0.8)), lineWidth: line)
    }

    /// 層の顔。いちばん上の層（`emerging`）は背中から頭を出して前足をそろえ、下に埋もれた層は層の中から顔をのぞかせる。
    static func drawLiquidFace(coat: CatCoat, in rect: CGRect, unit u: CGFloat, emerging: Bool, wobble: CGFloat = 0,
                               context: inout GraphicsContext) {
        let head = min(rect.width * 0.56, u * 1.05)
        let dome = u * (0.22 + 0.12 * wobble)
        let top = emerging ? rect.minY - dome - head * 0.42 : rect.minY - head * 0.12
        let faceRect = CGRect(x: rect.midX - head / 2, y: top, width: head, height: head)
        drawFace(coat: coat, in: faceRect, context: &context)
        if emerging {
            drawPaws(palette: palette(coat), coat: coat, below: faceRect, unit: head, context: &context)
        }
    }

    /// 体の柄（層の中に描く）。形でも見分けられるよう、柄ごとに模様の形を変える。
    private static func drawCoatPattern(_ coat: CatCoat, palette: Palette, in rect: CGRect, unit u: CGFloat, count: Int,
                                        context: inout GraphicsContext) {
        switch coat {
        case .hachiware:
            // 白い胸当て（1 匹ごとに下側の真ん中）。
            for index in 0..<count {
                let bottom = rect.maxY - CGFloat(index) * u
                context.fill(Path(ellipseIn: CGRect(x: rect.midX - u * 0.36, y: bottom - u * 0.62, width: u * 0.72,
                                                    height: u * 0.75)), with: .color(.white))
            }
        case .mike:
            // 白地に茶と黒の大きなぶち（1 匹ごとに位置を変える）。
            for index in 0..<count {
                let bottom = rect.maxY - CGFloat(index) * u
                let flip: CGFloat = index % 2 == 0 ? 1 : -1
                context.fill(Path(ellipseIn: CGRect(x: rect.midX - u * 0.15 * flip - u * 0.42, y: bottom - u * 0.95,
                                                    width: u * 0.62, height: u * 0.5)),
                             with: .color(Color(hex: 0xE8893A)))
                context.fill(Path(ellipseIn: CGRect(x: rect.midX + u * 0.32 * flip - u * 0.22, y: bottom - u * 0.55,
                                                    width: u * 0.48, height: u * 0.42)),
                             with: .color(Color(hex: 0x2F2B2A)))
            }
        case .chatora:
            // 太いしま（少し傾けた帯）。
            let stripe = palette.deep.opacity(0.85)
            var x = rect.minX - u * 0.2
            while x < rect.maxX + u * 0.2 {
                context.fill(Path { path in
                    path.move(to: CGPoint(x: x, y: rect.minY - u * 0.4))
                    path.addLine(to: CGPoint(x: x + u * 0.16, y: rect.minY - u * 0.4))
                    path.addLine(to: CGPoint(x: x + u * 0.06, y: rect.maxY + u))
                    path.addLine(to: CGPoint(x: x - u * 0.10, y: rect.maxY + u))
                    path.closeSubpath()
                }, with: .color(stripe))
                x += u * 0.36
            }
        case .sabatora:
            // 細いしま（数が多い）。
            let thin = StrokeStyle(lineWidth: max(1, u * 0.045), lineCap: .round)
            var x = rect.minX - u * 0.1
            while x < rect.maxX + u * 0.1 {
                context.stroke(Path { path in
                    path.move(to: CGPoint(x: x, y: rect.minY - u * 0.4))
                    path.addQuadCurve(to: CGPoint(x: x, y: rect.maxY + u),
                                      control: CGPoint(x: x + u * 0.12, y: rect.midY))
                }, with: .color(palette.deep.opacity(0.8)), style: thin)
                x += u * 0.17
            }
        case .shiro:
            // 無地。ほんのり桃色のお腹。
            for index in 0..<count {
                let bottom = rect.maxY - CGFloat(index) * u
                context.fill(Path(ellipseIn: CGRect(x: rect.midX - u * 0.3, y: bottom - u * 0.5, width: u * 0.6,
                                                    height: u * 0.4)), with: .color(Color(hex: 0xFBE3E3).opacity(0.7)))
            }
        case .kuro:
            break
        }
    }

    /// 1 匹ぶんの下端に沿って丸めたしっぽ（体の区切りの線を兼ねる）。
    private static func drawCurledTail(palette: Palette, coat: CatCoat, bottom: CGFloat, rect: CGRect, unit u: CGFloat,
                                       fromLeft: Bool, context: inout GraphicsContext) {
        let startX = fromLeft ? rect.minX - u * 0.05 : rect.maxX + u * 0.05
        let endX = fromLeft ? rect.midX + u * 0.18 : rect.midX - u * 0.18
        let y = bottom - u * 0.12
        let tail = Path { path in
            path.move(to: CGPoint(x: startX, y: y + u * 0.04))
            path.addQuadCurve(to: CGPoint(x: endX, y: y - u * 0.02), control: CGPoint(x: (startX + endX) / 2, y: y + u * 0.14))
            path.addQuadCurve(to: CGPoint(x: endX + (fromLeft ? -u * 0.06 : u * 0.06), y: y - u * 0.16),
                              control: CGPoint(x: endX + (fromLeft ? u * 0.08 : -u * 0.08), y: y - u * 0.10))
        }
        let width = u * 0.13
        context.stroke(tail, with: .color(palette.outline.opacity(0.55)),
                       style: StrokeStyle(lineWidth: width + max(1, u * 0.05), lineCap: .round, lineJoin: .round))
        let tailColor: Color = switch coat {
        case .hachiware: palette.base
        case .mike: Color(hex: 0xE8893A)
        default: palette.base
        }
        context.stroke(tail, with: .color(tailColor), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        if coat == .chatora || coat == .sabatora {
            // しまのしっぽ（輪を 2 本）。
            context.stroke(tail, with: .color(palette.deep),
                           style: StrokeStyle(lineWidth: width, lineCap: .butt, dash: [u * 0.05, u * 0.12]))
        }
    }

    /// 顔の下にそろえた前足 2 本。
    private static func drawPaws(palette: Palette, coat: CatCoat, below face: CGRect, unit u: CGFloat,
                                 context: inout GraphicsContext) {
        let pawColor: Color = coat == .hachiware ? .white : palette.base
        for dx in [-0.17, 0.17] {
            let paw = CGRect(x: face.midX + u * dx - u * 0.1, y: face.maxY - u * 0.10, width: u * 0.2, height: u * 0.13)
            context.fill(Path(ellipseIn: paw), with: .color(pawColor))
            context.stroke(Path(ellipseIn: paw), with: .color(palette.outline.opacity(0.7)), lineWidth: max(0.8, u * 0.025))
        }
    }

    // MARK: - 箱入り猫

    /// 段ボール箱に入った猫 1 匹。箱のふちにあごを乗せて顔を出す。`rect` は 1 匹ぶんの枠（顔もこの中に収め、上の層に隠れないようにする）。
    static func drawBoxed(coat: CatCoat, in rect: CGRect, unit u: CGFloat, context: inout GraphicsContext) {
        let box = CGRect(x: rect.minX + u * 0.04, y: rect.minY + u * 0.40, width: rect.width - u * 0.08,
                         height: rect.height - u * 0.42)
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
        // 顔（箱のふちにあごを乗せる）と、ふちに掛けた前足。
        let head = u * 0.8
        let face = CGRect(x: rect.midX - head / 2, y: rect.minY - u * 0.04, width: head, height: head)
        drawFace(coat: coat, in: face, context: &context)
        drawPaws(palette: palette(coat), coat: coat, below: face, unit: head, context: &context)
    }

    // MARK: - そろった猫（一体化して眠る）

    /// 同じ柄でそろった器いっぱいの、ひとかたまりの猫。上に大きな寝顔、下にしっぽを巻く。`breath` は寝息（0〜1）。
    static func drawSleepingBlob(coat: CatCoat, count: Int, in rect: CGRect, unit u: CGFloat, breath: CGFloat,
                                 context: inout GraphicsContext) {
        let palette = palette(coat)
        let rise = u * 0.06 * breath
        let top = rect.minY - u * 0.10 - rise
        let body = Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY + u))
            path.addLine(to: CGPoint(x: rect.minX, y: top + u * 0.5))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: top + u * 0.5), control: CGPoint(x: rect.midX, y: top - u * 0.45))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY + u))
            path.closeSubpath()
        }
        context.fill(body, with: .color(palette.base))
        context.drawLayer { layer in
            layer.clip(to: body)
            drawCoatPattern(coat, palette: palette, in: rect, unit: u, count: count, context: &layer)
            layer.fill(Path(rect.insetBy(dx: 0, dy: -u)),
                       with: .linearGradient(Gradient(colors: [.white.opacity(coat == .kuro ? 0.18 : 0.25), .clear]),
                                             startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                             endPoint: CGPoint(x: rect.midX, y: rect.midY)))
            // 大きく巻いたしっぽ（底に沿って 1 本）。
            let tail = Path { path in
                path.move(to: CGPoint(x: rect.maxX + u * 0.05, y: rect.maxY - u * 0.30))
                path.addQuadCurve(to: CGPoint(x: rect.minX + u * 0.25, y: rect.maxY - u * 0.28),
                                  control: CGPoint(x: rect.midX, y: rect.maxY + u * 0.05))
                path.addQuadCurve(to: CGPoint(x: rect.minX + u * 0.30, y: rect.maxY - u * 0.62),
                                  control: CGPoint(x: rect.minX, y: rect.maxY - u * 0.45))
            }
            layer.stroke(tail, with: .color(palette.outline.opacity(0.5)),
                         style: StrokeStyle(lineWidth: u * 0.2, lineCap: .round))
            layer.stroke(tail, with: .color(coat == .mike ? Color(hex: 0xE8893A) : palette.base),
                         style: StrokeStyle(lineWidth: u * 0.15, lineCap: .round))
        }
        context.stroke(body, with: .color(palette.outline.opacity(0.8)), lineWidth: max(1, u * 0.04))
        let head = min(rect.width * 0.95, u * 1.05)
        let face = CGRect(x: rect.midX - head / 2, y: top - head * 0.42, width: head, height: head)
        drawFace(coat: coat, in: face, sleeping: true, context: &context)
    }

    // MARK: - 注いでいる流れ

    /// 流れの体（道 `path` に沿って器から器へ伸びた猫）。流れの上でも柄が分かるよう、しま・ぶち・胸の白を線で重ねる。
    static func drawStream(coat: CatCoat, along path: Path, thickness: CGFloat, context: inout GraphicsContext) {
        let palette = palette(coat)
        func stroke(_ color: Color, _ width: CGFloat, dash: [CGFloat] = [], cap: CGLineCap = .round) {
            context.stroke(path, with: .color(color),
                           style: StrokeStyle(lineWidth: width, lineCap: cap, lineJoin: .round, dash: dash))
        }
        stroke(palette.outline.opacity(0.8), thickness + max(2, thickness * 0.14))
        stroke(palette.base, thickness)
        switch coat {
        case .hachiware:
            stroke(.white, thickness * 0.4)
        case .mike:
            stroke(Color(hex: 0xE8893A), thickness * 0.75, dash: [thickness * 0.9, thickness * 1.6], cap: .butt)
            stroke(Color(hex: 0x2F2B2A), thickness * 0.55, dash: [thickness * 0.6, thickness * 1.9], cap: .butt)
        case .chatora:
            stroke(palette.deep, thickness, dash: [thickness * 0.25, thickness * 0.35], cap: .butt)
        case .sabatora:
            stroke(palette.deep.opacity(0.8), thickness, dash: [thickness * 0.08, thickness * 0.18], cap: .butt)
        case .kuro, .shiro:
            break
        }
        // 毛のつや。
        stroke(.white.opacity(coat == .kuro ? 0.18 : 0.28), thickness * 0.18)
    }

    /// 流れの先頭の顔（伸びた猫の頭）。
    static func drawStreamHead(coat: CatCoat, at center: CGPoint, size: CGFloat, context: inout GraphicsContext) {
        drawFace(coat: coat, in: CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size),
                 surprised: true, context: &context)
    }

    // MARK: - 顔

    /// 顔（丸い顔＋耳＋柄の塗り分け＋ほお・ひげ）。`sleeping` は閉じた目、`surprised` は丸い目と開いた口。
    static func drawFace(coat: CatCoat, in rect: CGRect, sleeping: Bool = false, surprised: Bool = false,
                         context: inout GraphicsContext) {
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
                for (index, y) in [0.27, 0.36, 0.45].enumerated() {
                    let half = 0.20 - CGFloat(index) * 0.04
                    layer.fill(Path(roundedRect: CGRect(x: x0 + w * (0.5 - half), y: y0 + h * y, width: w * half * 2,
                                                        height: h * 0.055), cornerRadius: h * 0.03),
                               with: .color(palette.deep))
                }
            case .sabatora:
                // おでこの M 字（縦の細いしま 3 本）と、ほおの細いしま。
                let thin = StrokeStyle(lineWidth: max(1, w * 0.04), lineCap: .round)
                for x in [0.40, 0.50, 0.60] {
                    layer.stroke(Path { path in path.move(to: p(x, 0.24)); path.addLine(to: p(x, 0.42)) },
                                 with: .color(palette.deep), style: thin)
                }
                for y in [0.62, 0.72] {
                    layer.stroke(Path { path in path.move(to: p(0.04, y)); path.addLine(to: p(0.22, y - 0.02)) },
                                 with: .color(palette.deep), style: thin)
                    layer.stroke(Path { path in path.move(to: p(0.96, y)); path.addLine(to: p(0.78, y - 0.02)) },
                                 with: .color(palette.deep), style: thin)
                }
            case .kuro, .shiro:
                break
            }
            // 顔の立体感（上を明るく）。
            layer.fill(Path(rect), with: .radialGradient(Gradient(colors: [.white.opacity(0.22), .clear]),
                                                         center: p(0.38, 0.38), startRadius: 0, endRadius: w * 0.5))
        }
        context.stroke(head, with: .color(palette.outline), lineWidth: line)

        // ほお。
        if coat != .kuro {
            for cx in [0.22, 0.78] {
                context.fill(Path(ellipseIn: CGRect(x: x0 + w * (cx - 0.08), y: y0 + h * 0.70, width: w * 0.16, height: h * 0.08)),
                             with: .color(Color(hex: 0xF08A96).opacity(0.45)))
            }
        }

        // 目。
        let eyeLine = coat == .kuro ? Color(hex: 0xF2C230) : palette.outline
        if sleeping {
            for cx in [0.34, 0.66] {
                context.stroke(Path { path in
                    path.addArc(center: p(cx, 0.58), radius: w * 0.07, startAngle: .degrees(20), endAngle: .degrees(160),
                                clockwise: false)
                }, with: .color(eyeLine), style: StrokeStyle(lineWidth: line * 1.2, lineCap: .round))
            }
        } else {
            for cx in [0.34, 0.66] {
                let size = surprised ? 0.15 : 0.13
                let eye = CGRect(x: x0 + w * (cx - size / 2), y: y0 + h * 0.52, width: w * size, height: h * (size + 0.02))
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
        // 鼻と口。
        context.fill(Path { path in
            path.move(to: p(0.45, 0.70)); path.addLine(to: p(0.55, 0.70)); path.addLine(to: p(0.50, 0.76)); path.closeSubpath()
        }, with: .color(Color(hex: 0xE07A86)))
        if surprised {
            context.fill(Path(ellipseIn: CGRect(x: x0 + w * 0.45, y: y0 + h * 0.78, width: w * 0.10, height: h * 0.08)),
                         with: .color(Color(hex: 0x7A3B3B)))
        } else {
            context.stroke(Path { path in
                path.move(to: p(0.40, 0.78)); path.addQuadCurve(to: p(0.50, 0.77), control: p(0.45, 0.83))
                path.addQuadCurve(to: p(0.60, 0.78), control: p(0.55, 0.83))
            }, with: .color(eyeLine.opacity(0.8)), style: StrokeStyle(lineWidth: max(0.8, line * 0.8), lineCap: .round))
        }
        // ひげ（大きく描くときだけ）。
        if w > 26 {
            let whisker = (coat == .kuro ? Color.white : palette.outline).opacity(0.45)
            for (dy, slope) in [(0.0, -0.03), (0.05, 0.02)] {
                context.stroke(Path { path in
                    path.move(to: p(0.24, 0.74 + dy)); path.addLine(to: p(0.0, 0.74 + dy + slope))
                    path.move(to: p(0.76, 0.74 + dy)); path.addLine(to: p(1.0, 0.74 + dy + slope))
                }, with: .color(whisker), lineWidth: max(0.6, w * 0.015))
            }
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
