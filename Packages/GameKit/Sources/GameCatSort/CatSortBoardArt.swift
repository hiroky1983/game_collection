import SwiftUI
import Core

// MARK: - 並べ方

/// 盤の中の器の並べ方（#3569）。描く（`CatSortBoardPainter`）のとタップの的（`CatSortView`）が同じ計算を使う。
///
/// 器は 1〜3 段に並べ、器がいちばん大きく描ける段数を選ぶ（上の段は木の棚、いちばん下は畳の上）。
/// `unit` は猫 1 匹ぶんの層の高さ。猫は器の中で横に広がって溜まる（液体）ので、層は高さより幅が広い。
struct CatSortLayout {
    let size: CGSize
    let count: Int
    let capacity: Int
    let rows: Int
    let perRow: Int
    let unit: CGFloat

    /// 器の中の幅・器の外側を含めた幅（いちばん厚い猫ベッドで計る）・上の余白（耳・持ち上げ）・下の余白。
    static let innerWidth: CGFloat = 1.75
    static let outerWidth: CGFloat = 2.4
    static let headroom: CGFloat = 0.95
    static let footing: CGFloat = 0.55
    /// 大きすぎると器がまばらに見えるので、層の高さに上限を置く。
    static let maxUnit: CGFloat = 46

    init(size: CGSize, count: Int, capacity: Int) {
        self.size = size
        self.count = count
        self.capacity = capacity
        func unit(rows: Int) -> CGFloat {
            let perRow = Int((Double(count) / Double(rows)).rounded(.up))
            let columnWidth = size.width / CGFloat(max(1, perRow))
            let rowHeight = size.height / CGFloat(rows)
            return min(columnWidth * 0.94 / Self.outerWidth,
                       rowHeight / (CGFloat(capacity) + Self.headroom + Self.footing))
        }
        // 段を増やしても大きくならないなら増やさない（同じ大きさなら段の少ないほう）。
        var best = 1
        for candidate in 2...3 where candidate <= count && unit(rows: candidate) > unit(rows: best) * 1.05 {
            best = candidate
        }
        rows = best
        perRow = Int((Double(count) / Double(best)).rounded(.up))
        self.unit = max(10, min(Self.maxUnit, unit(rows: best)))
    }

    func row(_ index: Int) -> Int { index / perRow }

    /// 器を置く床（棚・畳）の高さ。
    func floorY(row: Int) -> CGFloat {
        CGFloat(row + 1) * size.height / CGFloat(rows) - unit * 0.28
    }

    /// 器の中心の x。段ごとに器の数で均等に割る（最後の段の器が少なくても真ん中に寄せる）。
    func centerX(_ index: Int) -> CGFloat {
        let row = row(index)
        let inRow = min(perRow, count - row * perRow)
        let column = index - row * perRow
        let width = size.width / CGFloat(perRow)
        let offset = (size.width - width * CGFloat(inRow)) / 2
        return offset + width * (CGFloat(column) + 0.5)
    }

    /// 器の内側（猫が入る所）。下端は器の底。
    func inner(_ index: Int) -> CGRect {
        let bottom = floorY(row: row(index)) - unit * 0.22
        let width = unit * Self.innerWidth
        let height = unit * CGFloat(capacity)
        return CGRect(x: centerX(index) - width / 2, y: bottom - height, width: width, height: height)
    }

    /// タップの的（その器の列の全体）。
    func hitRect(_ index: Int) -> CGRect {
        let row = row(index)
        let width = size.width / CGFloat(perRow)
        let rowHeight = size.height / CGFloat(rows)
        return CGRect(x: centerX(index) - width / 2, y: CGFloat(row) * rowHeight, width: width, height: rowHeight)
    }
}

// MARK: - 器の見た目

/// 器の見た目（中身の定員はどれも同じ）。理科の器具に見えないよう、猫の暮らしにある物にする（会長 2026-12）。
enum CatSortVesselStyle: CaseIterable {
    /// 土鍋（猫鍋）。
    case donabe
    /// 猫の形の器（耳つき）。
    case catBowl
    /// ドーナツ型の猫ベッド。
    case catBed
    /// 洗濯かご。
    case laundry
    /// 毛糸玉のかご（毛糸玉だけ入る）。
    case yarnBasket

    /// ふつうの器は並び順で見た目を回す（同じ見た目が隣り合わないように）。
    static func style(for index: Int, board: CatSortBoard) -> CatSortVesselStyle {
        if board.isBasket(index) { return .yarnBasket }
        let potIndex = board.vessels[..<index].filter { $0 == .pot }.count
        return [.donabe, .catBowl, .catBed, .laundry][potIndex % 4]
    }

    /// 壁の厚み（猫 1 匹の高さに対する比）。
    var wall: CGFloat {
        switch self {
        case .donabe: 0.2
        case .catBowl: 0.17
        case .catBed: 0.3
        case .laundry: 0.14
        case .yarnBasket: 0.18
        }
    }

    /// 内側の底の丸み。
    var bottomRadius: CGFloat {
        switch self {
        case .donabe: 0.5
        case .catBowl: 0.42
        case .catBed: 0.56
        case .laundry: 0.16
        case .yarnBasket: 0.3
        }
    }

    /// 読み上げの呼び名。
    var name: String {
        switch self {
        case .donabe: tr("土鍋")
        case .catBowl: tr("猫の器")
        case .catBed: tr("猫ベッド")
        case .laundry: tr("洗濯かご")
        case .yarnBasket: tr("毛糸のかご")
        }
    }
}

// MARK: - 盤を描く

/// 盤の 1 コマぶんの状態（いまの盤・選んだ器・注ぐ演出の進み具合など）。`CatSortView` が時刻から作る。
struct CatSortFrame {
    var board: CatSortBoard
    var selected: Int?
    /// 選んだ器の持ち上げ（0〜1）と、持ち上げた猫のぷるぷる（-1〜1）。
    var lift: CGFloat = 0
    var liftWobble: CGFloat = 0
    /// 注いでいる手と、注ぎ始めてからの秒数。nil なら注いでいない（収まった・Reduce Motion）。
    var pour: CatSortLastMove?
    var pourElapsed: TimeInterval = 0
    /// 揺らして断っている器と横のずれ（pt）。
    var shakeIndex: Int?
    var shakeOffset: CGFloat = 0
    /// そろった直後のきらきら（0〜1。1 で消える）と、その器。
    var sparkleIndex: Int?
    var sparkle: CGFloat = 1
    var dark = false

    /// 注いでいる `index` 番目（移動元の一番上が 0）の段階。
    func pourPhase(_ index: Int) -> CatSortPourPhase {
        pour == nil ? .settled : CatSortMotion.phase(index: index, elapsed: pourElapsed)
    }
}

/// 盤の絵（部屋・器・中身・注ぐ途中の猫）を 1 枚の `Canvas` に描く。猫は会長の猫の色違いの絵（`CatSortCatArt`）で、
/// 器の中では 1 匹ずつ寝て丸くなり、器の形に合わせて体を少しつぶして収まる（猫は液体）。
enum CatSortBoardPainter {
    static func draw(_ frame: CatSortFrame, layout: CatSortLayout, context: inout GraphicsContext) {
        drawRoom(layout: layout, dark: frame.dark, context: &context)
        for index in frame.board.stacks.indices {
            var vessel = context
            if frame.shakeIndex == index { vessel.translateBy(x: frame.shakeOffset, y: 0) }
            drawVessel(index, frame: frame, layout: layout, context: &vessel)
        }
        if let pour = frame.pour {
            // 器の外を伸びていく猫は、器より手前に描く。
            for order in 0..<pour.count {
                if case .arc(let t) = frame.pourPhase(order) {
                    drawFlying(pour, t: t, layout: layout, context: &context)
                }
            }
        }
        if let index = frame.sparkleIndex, frame.sparkle < 1 {
            drawSparkles(around: layout.inner(index), unit: layout.unit, progress: frame.sparkle, context: &context)
        }
    }

    // MARK: 部屋

    /// 部屋（壁・窓・棚・畳）。器より目立たないよう、彩度と明暗の差を抑える。
    static func drawRoom(layout: CatSortLayout, dark: Bool, context: inout GraphicsContext) {
        let size = layout.size
        let u = layout.unit
        let all = CGRect(origin: .zero, size: size)
        context.fill(Path(all), with: .linearGradient(
            Gradient(colors: dark ? [Color(hex: 0x3A3442), Color(hex: 0x2B2731)] : [Color(hex: 0xFCF3E2), Color(hex: 0xF2E0C2)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        // 窓（昼は障子ごしの空、夜は月）。左上に小さく。
        let window = CGRect(x: size.width * 0.06, y: u * 0.25, width: min(size.width * 0.3, u * 3.4),
                            height: min(size.height * 0.28, u * 2.2))
        context.fill(Path(roundedRect: window, cornerRadius: u * 0.06),
                     with: .linearGradient(Gradient(colors: dark ? [Color(hex: 0x1D2A4A), Color(hex: 0x2E3E66)]
                                                                 : [Color(hex: 0xCDE7F2), Color(hex: 0xEAF5F5)]),
                                           startPoint: CGPoint(x: window.minX, y: window.minY),
                                           endPoint: CGPoint(x: window.minX, y: window.maxY)))
        if dark {
            let moon = CGRect(x: window.maxX - window.width * 0.32, y: window.minY + window.height * 0.15,
                              width: window.height * 0.32, height: window.height * 0.32)
            context.fill(Path(ellipseIn: moon.insetBy(dx: -moon.width * 0.4, dy: -moon.width * 0.4)),
                         with: .radialGradient(Gradient(colors: [Color(hex: 0xFFF3C4).opacity(0.35), .clear]),
                                               center: CGPoint(x: moon.midX, y: moon.midY), startRadius: 0,
                                               endRadius: moon.width))
            context.fill(Path(ellipseIn: moon), with: .color(Color(hex: 0xFFF1C2)))
        }
        // 障子の桟。
        let frameColor = dark ? Color(hex: 0x5A4632) : Color(hex: 0xB8875A)
        var lattice = Path()
        for i in 1..<3 {
            let x = window.minX + window.width * CGFloat(i) / 3
            lattice.move(to: CGPoint(x: x, y: window.minY)); lattice.addLine(to: CGPoint(x: x, y: window.maxY))
        }
        let midY = window.midY
        lattice.move(to: CGPoint(x: window.minX, y: midY)); lattice.addLine(to: CGPoint(x: window.maxX, y: midY))
        context.stroke(lattice, with: .color(frameColor.opacity(0.75)), lineWidth: max(1, u * 0.05))
        context.stroke(Path(roundedRect: window, cornerRadius: u * 0.06), with: .color(frameColor), lineWidth: max(2, u * 0.1))

        // 上の段の器を載せる木の棚。
        for shelfRow in 0..<(layout.rows - 1) {
            let y = layout.floorY(row: shelfRow)
            let shelf = CGRect(x: size.width * 0.03, y: y - u * 0.02, width: size.width * 0.94, height: u * 0.2)
            context.fill(Path(CGRect(x: shelf.minX, y: shelf.maxY, width: shelf.width, height: u * 0.12)),
                         with: .color(.black.opacity(dark ? 0.25 : 0.08)))
            context.fill(Path(roundedRect: shelf, cornerRadius: u * 0.04),
                         with: .linearGradient(Gradient(colors: dark ? [Color(hex: 0x7A5A3C), Color(hex: 0x5C412A)]
                                                                     : [Color(hex: 0xC99868), Color(hex: 0xA87648)]),
                                               startPoint: CGPoint(x: 0, y: shelf.minY), endPoint: CGPoint(x: 0, y: shelf.maxY)))
            for x in [shelf.minX + shelf.width * 0.12, shelf.maxX - shelf.width * 0.12] {
                context.fill(Path { path in
                    path.move(to: CGPoint(x: x - u * 0.1, y: shelf.maxY))
                    path.addLine(to: CGPoint(x: x + u * 0.1, y: shelf.maxY))
                    path.addLine(to: CGPoint(x: x, y: shelf.maxY + u * 0.35))
                    path.closeSubpath()
                }, with: .color(dark ? Color(hex: 0x5C412A) : Color(hex: 0xA87648)))
            }
        }

        // 畳（下の段の床）。縁（へり）の帯と、い草の目。
        let floorTop = layout.floorY(row: layout.rows - 1) - u * 0.55
        let floor = CGRect(x: 0, y: floorTop, width: size.width, height: size.height - floorTop)
        context.fill(Path(floor), with: .linearGradient(
            Gradient(colors: dark ? [Color(hex: 0x4F5238), Color(hex: 0x41432E)] : [Color(hex: 0xDCD8A2), Color(hex: 0xCFCB8E)]),
            startPoint: CGPoint(x: 0, y: floor.minY), endPoint: CGPoint(x: 0, y: floor.maxY)))
        var weave = Path()
        var y = floor.minY + u * 0.18
        while y < floor.maxY {
            weave.move(to: CGPoint(x: 0, y: y)); weave.addLine(to: CGPoint(x: size.width, y: y))
            y += max(3, u * 0.09)
        }
        context.stroke(weave, with: .color(.black.opacity(dark ? 0.12 : 0.06)), lineWidth: 0.6)
        context.fill(Path(CGRect(x: 0, y: floor.minY, width: size.width, height: max(3, u * 0.1))),
                     with: .color(dark ? Color(hex: 0x24301F) : Color(hex: 0x3E5A3A)))
        context.fill(Path(CGRect(x: size.width * 0.5 - 1, y: floor.minY, width: 2, height: floor.height)),
                     with: .color(.black.opacity(dark ? 0.18 : 0.08)))
    }

    // MARK: 器

    static func innerPath(_ inner: CGRect, style: CatSortVesselStyle, unit u: CGFloat) -> Path {
        let r = min(inner.width / 2, style.bottomRadius * u)
        return UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: r, bottomTrailingRadius: r,
                                      topTrailingRadius: 0, style: .continuous).path(in: inner)
    }

    static func outerPath(_ inner: CGRect, style: CatSortVesselStyle, unit u: CGFloat) -> Path {
        let t = style.wall * u
        let outer = CGRect(x: inner.minX - t, y: inner.minY - t * 0.2, width: inner.width + t * 2,
                           height: inner.height + t * 1.2)
        let r = min(outer.width / 2, style.bottomRadius * u + t)
        let top = style == .catBed ? t * 0.8 : t * 0.35
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: r, bottomTrailingRadius: r,
                                      topTrailingRadius: top, style: .continuous).path(in: outer)
    }

    static func drawVessel(_ index: Int, frame: CatSortFrame, layout: CatSortLayout, context: inout GraphicsContext) {
        let u = layout.unit
        let board = frame.board
        let style = CatSortVesselStyle.style(for: index, board: board)
        let inner = layout.inner(index)
        let innerShape = innerPath(inner, style: style, unit: u)
        let outerShape = outerPath(inner, style: style, unit: u)
        let outerRect = outerShape.boundingRect

        // 床の影。
        context.fill(Path(ellipseIn: CGRect(x: outerRect.minX - u * 0.05, y: outerRect.maxY - u * 0.1,
                                            width: outerRect.width + u * 0.1, height: u * 0.22)),
                     with: .color(.black.opacity(frame.dark ? 0.35 : 0.14)))
        drawBack(style: style, inner: inner, outer: outerRect, unit: u, context: &context)
        // 内側の奥（奥の壁の模様も描いて、透明な器に見えないようにする）。
        context.fill(innerShape, with: .linearGradient(
            Gradient(colors: [style.interior.opacity(0.85), style.interior]),
            startPoint: CGPoint(x: inner.minX, y: inner.minY), endPoint: CGPoint(x: inner.minX, y: inner.maxY)))
        drawInteriorPattern(style: style, inner: inner, shape: innerShape, unit: u, context: &context)

        // 中身（器の形で切り抜く。上へはみ出す耳・頭は切らない）。
        var contents = context
        var clip = innerShape
        clip.addRect(CGRect(x: inner.minX - u, y: inner.minY - u * 3, width: inner.width + u * 2, height: u * 3))
        contents.clip(to: clip)
        drawContents(index, frame: frame, inner: inner, unit: u, context: &contents)

        drawWalls(style: style, inner: innerShape, outer: outerShape, innerRect: inner, unit: u, context: &context)
        if frame.selected == index {
            context.stroke(outerShape, with: .color(Color(hex: 0xF2B33D)), lineWidth: max(3, u * 0.12))
            context.stroke(outerShape, with: .color(Color(hex: 0xFFE7A6).opacity(0.8)), lineWidth: max(1, u * 0.04))
        }
    }

    /// 器の奥の壁の模様（洗濯かごの穴・かごの編み目・土鍋の釉薬の筋・ベッドの毛足）。
    private static func drawInteriorPattern(style: CatSortVesselStyle, inner: CGRect, shape: Path, unit u: CGFloat,
                                            context: inout GraphicsContext) {
        var layer = context
        layer.clip(to: shape)
        switch style {
        case .laundry:
            var holes = Path()
            var y = inner.minY + u * 0.2
            var row = 0
            while y < inner.maxY {
                var x = inner.minX + u * (row % 2 == 0 ? 0.12 : 0.3)
                while x < inner.maxX {
                    holes.addRoundedRect(in: CGRect(x: x, y: y, width: u * 0.24, height: u * 0.12),
                                         cornerSize: CGSize(width: u * 0.05, height: u * 0.05))
                    x += u * 0.36
                }
                y += u * 0.26
                row += 1
            }
            layer.fill(holes, with: .color(Color(hex: 0x5F9DBF).opacity(0.45)))
        case .yarnBasket:
            var weave = Path()
            var y = inner.minY
            while y < inner.maxY {
                weave.move(to: CGPoint(x: inner.minX, y: y)); weave.addLine(to: CGPoint(x: inner.maxX, y: y))
                y += u * 0.16
            }
            layer.stroke(weave, with: .color(Color(hex: 0x4E3017).opacity(0.6)), lineWidth: max(1, u * 0.05))
        case .donabe:
            var rings = Path()
            for i in 1...3 {
                let y = inner.minY + CGFloat(i) * u * 0.18
                rings.move(to: CGPoint(x: inner.minX, y: y)); rings.addLine(to: CGPoint(x: inner.maxX, y: y))
            }
            layer.stroke(rings, with: .color(Color(hex: 0x8A6448).opacity(0.5)), lineWidth: max(1, u * 0.03))
        case .catBed:
            // ふわふわの毛足（短い斜めの線）。
            var fur = Path()
            var y = inner.minY + u * 0.1
            while y < inner.maxY {
                var x = inner.minX + u * 0.08
                while x < inner.maxX {
                    fur.move(to: CGPoint(x: x, y: y)); fur.addLine(to: CGPoint(x: x + u * 0.05, y: y - u * 0.07))
                    x += u * 0.17
                }
                y += u * 0.17
            }
            layer.stroke(fur, with: .color(Color(hex: 0xD9A898).opacity(0.7)), lineWidth: max(0.8, u * 0.025))
        case .catBowl:
            // 器の底に肉球の模様。
            let pad = CGPoint(x: inner.midX, y: inner.maxY - u * 0.45)
            layer.fill(Path(ellipseIn: CGRect(x: pad.x - u * 0.16, y: pad.y - u * 0.08, width: u * 0.32, height: u * 0.24)),
                       with: .color(Color(hex: 0xF4A7B0).opacity(0.6)))
            for (dx, dy) in [(-0.2, -0.18), (-0.07, -0.27), (0.07, -0.27), (0.2, -0.18)] {
                layer.fill(Path(ellipseIn: CGRect(x: pad.x + u * dx - u * 0.06, y: pad.y + u * dy - u * 0.06,
                                                  width: u * 0.12, height: u * 0.12)),
                           with: .color(Color(hex: 0xF4A7B0).opacity(0.6)))
            }
        }
    }

    /// 器の後ろ側（取っ手の奥・毛糸かごの編み棒など、中身より奥に見せる物）。
    private static func drawBack(style: CatSortVesselStyle, inner: CGRect, outer: CGRect, unit u: CGFloat,
                                 context: inout GraphicsContext) {
        switch style {
        case .yarnBasket:
            // かごに挿した編み棒 2 本。
            for (dx, angle) in [(-0.25, -0.35), (0.3, 0.28)] {
                let base = CGPoint(x: inner.midX + u * dx, y: inner.minY + u * 0.3)
                let tip = CGPoint(x: base.x + sin(angle) * u * 1.0, y: base.y - cos(angle) * u * 1.0)
                context.stroke(Path { path in path.move(to: base); path.addLine(to: tip) },
                               with: .color(Color(hex: 0x9C6B3E)), style: StrokeStyle(lineWidth: u * 0.07, lineCap: .round))
                context.fill(Path(ellipseIn: CGRect(x: tip.x - u * 0.07, y: tip.y - u * 0.07, width: u * 0.14, height: u * 0.14)),
                             with: .color(Color(hex: 0xE2574C)))
            }
        default:
            break
        }
    }

    /// 器の壁（外形から内側を抜いた帯）と飾り。
    private static func drawWalls(style: CatSortVesselStyle, inner: Path, outer: Path, innerRect: CGRect, unit u: CGFloat,
                                  context: inout GraphicsContext) {
        var band = outer
        band.addPath(inner)
        let fill = FillStyle(eoFill: true)
        let rect = outer.boundingRect
        let t = style.wall * u
        let line = max(1, u * 0.045)
        func gradient(_ top: UInt32, _ bottom: UInt32) -> GraphicsContext.Shading {
            .linearGradient(Gradient(colors: [Color(hex: top), Color(hex: bottom)]),
                            startPoint: CGPoint(x: rect.minX, y: rect.minY), endPoint: CGPoint(x: rect.maxX, y: rect.maxY))
        }
        switch style {
        case .donabe:
            // 飴色の釉薬に白い斑点。縁は素焼きの明るい色。左右に小さな取っ手。
            for side in [-1.0, 1.0] {
                let x = side < 0 ? rect.minX - u * 0.16 : rect.maxX - u * 0.06
                let handle = CGRect(x: x, y: innerRect.minY + u * 0.12, width: u * 0.22, height: u * 0.3)
                context.fill(Path(roundedRect: handle, cornerRadius: u * 0.1), with: .color(Color(hex: 0x4A2A1C)))
            }
            context.fill(band, with: gradient(0x7A4A30, 0x4A2A1C), style: fill)
            context.drawLayer { layer in
                layer.clip(to: band, style: fill)
                var dots = Path()
                var seed: UInt32 = 7
                for _ in 0..<26 {
                    seed = seed &* 1_103_515_245 &+ 12_345
                    let fx = CGFloat(seed % 1000) / 1000
                    seed = seed &* 1_103_515_245 &+ 12_345
                    let fy = CGFloat(seed % 1000) / 1000
                    dots.addEllipse(in: CGRect(x: rect.minX + fx * rect.width, y: rect.minY + fy * rect.height,
                                               width: u * 0.05, height: u * 0.05))
                }
                layer.fill(dots, with: .color(Color(hex: 0xF2E3C8).opacity(0.55)))
            }
            context.fill(Path(roundedRect: CGRect(x: rect.minX, y: rect.minY - u * 0.04, width: t * 1.1, height: u * 0.16),
                              cornerRadius: u * 0.06), with: .color(Color(hex: 0xE8D3B0)))
            context.fill(Path(roundedRect: CGRect(x: rect.maxX - t * 1.1, y: rect.minY - u * 0.04, width: t * 1.1,
                                                  height: u * 0.16), cornerRadius: u * 0.06), with: .color(Color(hex: 0xE8D3B0)))
            context.stroke(outer, with: .color(Color(hex: 0x2E1A10)), lineWidth: line)
        case .catBowl:
            // 猫の形の器: 縁の両端に三角の耳。白い陶器に、壁のひげ。
            for side in [-1.0, 1.0] {
                let baseX = side < 0 ? rect.minX + t * 0.2 : rect.maxX - t * 0.2
                let ear = Path { path in
                    path.move(to: CGPoint(x: baseX, y: rect.minY + u * 0.08))
                    path.addLine(to: CGPoint(x: baseX - side * u * 0.02, y: rect.minY - u * 0.36))
                    path.addLine(to: CGPoint(x: baseX + side * u * 0.36, y: rect.minY + u * 0.02))
                    path.closeSubpath()
                }
                context.fill(ear, with: .color(Color(hex: 0xFFF4E2)))
                context.stroke(ear, with: .color(Color(hex: 0x9C7A57)), style: StrokeStyle(lineWidth: line, lineJoin: .round))
                let innerEar = Path { path in
                    path.move(to: CGPoint(x: baseX + side * u * 0.05, y: rect.minY + u * 0.02))
                    path.addLine(to: CGPoint(x: baseX + side * u * 0.03, y: rect.minY - u * 0.22))
                    path.addLine(to: CGPoint(x: baseX + side * u * 0.22, y: rect.minY))
                    path.closeSubpath()
                }
                context.fill(innerEar, with: .color(Color(hex: 0xF4A7B0)))
            }
            context.fill(band, with: gradient(0xFFF8EC, 0xEBD9BE), style: fill)
            // 壁のひげ（左右 2 本ずつ）。
            for side in [-1.0, 1.0] {
                let x = side < 0 ? rect.minX + t * 0.5 : rect.maxX - t * 0.5
                var whiskers = Path()
                for dy in [0.0, 0.16] {
                    let y = innerRect.maxY - u * (0.55 - dy)
                    whiskers.move(to: CGPoint(x: x - t * 0.35, y: y)); whiskers.addLine(to: CGPoint(x: x + t * 0.35, y: y + u * 0.04))
                }
                context.stroke(whiskers, with: .color(Color(hex: 0x9C7A57)), lineWidth: max(0.8, u * 0.025))
            }
            context.stroke(outer, with: .color(Color(hex: 0x9C7A57)), lineWidth: line)
        case .catBed:
            // ドーナツ型の猫ベッド: ふかふかの縁（両端の丸いクッション）と縫い目。
            context.fill(band, with: gradient(0xEDB9A6, 0xCF8E7C), style: fill)
            context.drawLayer { layer in
                layer.clip(to: band, style: fill)
                let stitch = innerPath(innerRect.insetBy(dx: -t * 0.5, dy: -t * 0.5).offsetBy(dx: 0, dy: t * 0.1),
                                       style: .catBed, unit: u)
                layer.stroke(stitch, with: .color(.white.opacity(0.7)),
                             style: StrokeStyle(lineWidth: max(0.8, u * 0.03), dash: [u * 0.08, u * 0.07]))
            }
            for side in [-1.0, 1.0] {
                let cx = side < 0 ? rect.minX + t * 0.5 : rect.maxX - t * 0.5
                let bolster = CGRect(x: cx - t * 0.62, y: rect.minY - t * 0.45, width: t * 1.24, height: t * 1.1)
                context.fill(Path(ellipseIn: bolster), with: .linearGradient(
                    Gradient(colors: [Color(hex: 0xF7D2C4), Color(hex: 0xE0A08E)]),
                    startPoint: CGPoint(x: bolster.minX, y: bolster.minY), endPoint: CGPoint(x: bolster.maxX, y: bolster.maxY)))
                context.stroke(Path(ellipseIn: bolster), with: .color(Color(hex: 0x9E5F50)), lineWidth: line)
            }
            context.stroke(outer, with: .color(Color(hex: 0x9E5F50)), lineWidth: line)
        case .laundry:
            // 洗濯かご: 水色の樹脂に、縦長の穴。上の縁は太い。
            context.fill(band, with: gradient(0x9ACDE4, 0x6FAFD0), style: fill)
            context.drawLayer { layer in
                layer.clip(to: band, style: fill)
                var holes = Path()
                var y = innerRect.minY + u * 0.25
                while y < rect.maxY {
                    for x in [rect.minX + t * 0.5, rect.maxX - t * 0.5] {
                        holes.addRoundedRect(in: CGRect(x: x - t * 0.18, y: y, width: t * 0.36, height: u * 0.22),
                                             cornerSize: CGSize(width: t * 0.15, height: t * 0.15))
                    }
                    y += u * 0.36
                }
                var bottomY = rect.maxY - t * 0.5
                bottomY = max(bottomY, innerRect.maxY + t * 0.2)
                var x = innerRect.minX + u * 0.15
                while x < innerRect.maxX - u * 0.1 {
                    holes.addRoundedRect(in: CGRect(x: x, y: bottomY - t * 0.18, width: u * 0.16, height: t * 0.36),
                                         cornerSize: CGSize(width: t * 0.15, height: t * 0.15))
                    x += u * 0.28
                }
                layer.fill(holes, with: .color(Color(hex: 0x3F7FA3).opacity(0.7)))
            }
            let rim = CGRect(x: rect.minX - u * 0.04, y: rect.minY - u * 0.06, width: rect.width + u * 0.08, height: u * 0.16)
            context.fill(Path(roundedRect: rim, cornerRadius: u * 0.06), with: .color(Color(hex: 0xB5DDEE)))
            context.stroke(Path(roundedRect: rim, cornerRadius: u * 0.06), with: .color(Color(hex: 0x3F7FA3)), lineWidth: line)
            context.stroke(outer, with: .color(Color(hex: 0x3F7FA3)), lineWidth: line)
        case .yarnBasket:
            // 籐の編みかご（斜めの編み目）。
            context.fill(band, with: gradient(0xC8935A, 0x9A6436), style: fill)
            context.drawLayer { layer in
                layer.clip(to: band, style: fill)
                var weave = Path()
                var x = rect.minX - rect.height
                while x < rect.maxX {
                    weave.move(to: CGPoint(x: x, y: rect.maxY)); weave.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
                    weave.move(to: CGPoint(x: x, y: rect.minY)); weave.addLine(to: CGPoint(x: x + rect.height, y: rect.maxY))
                    x += u * 0.14
                }
                layer.stroke(weave, with: .color(Color(hex: 0x6E4322).opacity(0.55)), lineWidth: max(0.8, u * 0.03))
            }
            let rim = CGRect(x: rect.minX - u * 0.03, y: rect.minY - u * 0.05, width: rect.width + u * 0.06, height: u * 0.14)
            context.fill(Path(roundedRect: rim, cornerRadius: u * 0.07), with: .color(Color(hex: 0xB57E47)))
            context.stroke(Path(roundedRect: rim, cornerRadius: u * 0.07), with: .color(Color(hex: 0x6E4322)), lineWidth: line)
            context.stroke(outer, with: .color(Color(hex: 0x6E4322)), lineWidth: line)
        }
    }

    // MARK: 中身

    /// 器の中に描く物 1 つ（`position` は下から何番目か。動いている途中は小数）。
    struct Placed {
        let item: CatSortItem
        var position: CGFloat
        /// 正なら横に広がって低く、負なら縦に伸びて細く（底を支点に）。
        var squash: CGFloat = 0
        var flipped = false
        var dx: CGFloat = 0
    }

    /// 器の口の少し上（器の中を上がりきった・滑り込み始める所）の段。
    static func rimPosition(capacity: Int) -> CGFloat { CGFloat(capacity) + 0.3 }

    private static func drawContents(_ index: Int, frame: CatSortFrame, inner: CGRect, unit u: CGFloat,
                                     context: inout GraphicsContext) {
        let board = frame.board
        let stack = board.stacks[index]
        let rim = rimPosition(capacity: board.capacity)
        var placed: [Placed] = []
        var allSettled = true
        let receiving = frame.pour.map { $0.to == index } ?? false
        let pourBase = stack.count - (frame.pour?.count ?? 0)
        for (position, item) in stack.enumerated() {
            var entry = Placed(item: item, position: CGFloat(position), flipped: position % 2 == 1)
            if receiving, position >= pourBase {
                // 注がれている猫: 着いた順に上から滑り込み、着地でむにっと縮む。
                let phase = frame.pourPhase(position - pourBase)
                if phase != .settled { allSettled = false }
                switch phase {
                case .waiting, .rise, .arc:
                    continue
                case .drop(let t):
                    entry.position = rim + (CGFloat(position) - rim) * CatSortMotion.easeIn(t)
                    entry.squash = -0.3 * (1 - t)
                case .landing(let s):
                    entry.squash = CatSortMotion.landingSquash(s)
                case .settled:
                    break
                }
            }
            placed.append(entry)
        }
        if let pour = frame.pour, pour.from == index {
            // 移動元: まだ出ていない猫は元の場所で待ち、出る猫は体を縦に伸ばしながら口まで上がる。
            for order in 0..<pour.count {
                let position = CGFloat(stack.count + pour.count - 1 - order)
                let flipped = Int(position) % 2 == 1
                switch frame.pourPhase(order) {
                case .waiting:
                    placed.append(Placed(item: pour.item, position: position, flipped: flipped))
                case .rise(let t):
                    placed.append(Placed(item: pour.item, position: position + (rim - position) * CatSortMotion.easeIn(t),
                                         squash: -0.3 * t, flipped: flipped))
                default:
                    break
                }
            }
        }
        // 選んだ器: 一番上の同じ毛色のまとまりが、ぷるんと上へ伸びる。
        if frame.selected == index, frame.lift > 0 {
            let run = board.topRunLength(index)
            for i in placed.indices where Int(placed[i].position) >= stack.count - run {
                placed[i].position += 0.4 * frame.lift
                placed[i].squash = -0.1 * frame.lift + 0.04 * frame.liftWobble
            }
        }
        // そろった器: 同じ毛色の猫が同じ向きに寄り添って眠る。そろった直後は少しふくらんでから収まる。
        let cuddling = board.isComplete(index) && (!receiving || allSettled)
        if cuddling {
            let pop = frame.sparkleIndex == index && frame.sparkle < 1 ? sin(frame.sparkle * .pi) * 0.1 : 0
            for i in placed.indices {
                placed[i].flipped = false
                placed[i].dx = (Int(placed[i].position) % 2 == 0 ? -0.07 : 0.07) * u
                placed[i].squash = 0.04 + pop
            }
        }
        for entry in placed.sorted(by: { $0.position < $1.position }) {
            drawPlaced(entry, inner: inner, unit: u, context: &context)
        }
        if cuddling { drawZzz(above: inner, unit: u, context: &context) }
    }

    /// 器の中の物 1 つ。猫は寝て丸くなった絵を、器の幅に合わせて少し押し込んで描く（体がとなりと少し重なる）。
    static func drawPlaced(_ entry: Placed, inner: CGRect, unit u: CGFloat, context: inout GraphicsContext) {
        let bottom = inner.maxY - entry.position * u
        let q = entry.squash
        switch entry.item {
        case .cat(let coat):
            let width = inner.width * 1.02 * (1 + q)
            let height = u * 1.14 * (1 - q)
            let rect = CGRect(x: inner.midX + entry.dx - width / 2, y: bottom + u * 0.08 - height, width: width, height: height)
            CatSortCatArt.draw(coat, .sleep, in: rect, flipped: entry.flipped,
                               charm: CatSortCatArt.charmDiameter(unit: u), context: &context)
        case .boxed, .yarn:
            var layer = context
            layer.translateBy(x: inner.midX, y: bottom)
            layer.scaleBy(x: 1 + q, y: 1 - q)
            layer.translateBy(x: -inner.midX, y: -bottom)
            let slot = CGRect(x: inner.minX + entry.dx, y: bottom - u, width: inner.width, height: u)
            if case .boxed(let coat) = entry.item {
                CatSortCatArt.drawBoxed(coat: coat, in: slot, unit: u, context: &layer)
            } else {
                drawYarn(in: slot, unit: u, rotation: 0, context: &layer)
            }
        }
    }

    /// 毛糸玉（赤い玉に巻いた糸の筋と、ほどけた糸）。
    static func drawYarn(in rect: CGRect, unit u: CGFloat, rotation: Double, context: inout GraphicsContext) {
        let d = u * 0.86
        let ball = CGRect(x: rect.midX - d / 2, y: rect.maxY - d - u * 0.06, width: d, height: d)
        var layer = context
        layer.translateBy(x: ball.midX, y: ball.midY)
        layer.rotate(by: .radians(rotation))
        layer.translateBy(x: -ball.midX, y: -ball.midY)
        // ほどけた糸。
        layer.stroke(Path { path in
            path.move(to: CGPoint(x: ball.maxX - d * 0.1, y: ball.midY + d * 0.25))
            path.addQuadCurve(to: CGPoint(x: ball.maxX + d * 0.1, y: ball.maxY + d * 0.02),
                              control: CGPoint(x: ball.maxX + d * 0.25, y: ball.midY + d * 0.3))
        }, with: .color(Color(hex: 0xC93E3E)), style: StrokeStyle(lineWidth: max(1, u * 0.04), lineCap: .round))
        let shape = Path(ellipseIn: ball)
        layer.fill(shape, with: .radialGradient(Gradient(colors: [Color(hex: 0xF07A6E), Color(hex: 0xC93E3E)]),
                                                center: CGPoint(x: ball.minX + d * 0.35, y: ball.minY + d * 0.3),
                                                startRadius: 0, endRadius: d * 0.7))
        layer.drawLayer { inner in
            inner.clip(to: shape)
            var strands = Path()
            for i in 0..<4 {
                let offset = CGFloat(i) * d * 0.22 - d * 0.3
                strands.move(to: CGPoint(x: ball.minX + offset, y: ball.minY - d * 0.1))
                strands.addQuadCurve(to: CGPoint(x: ball.minX + offset + d * 0.5, y: ball.maxY + d * 0.1),
                                     control: CGPoint(x: ball.minX + offset + d * 0.55, y: ball.midY))
            }
            for i in 0..<3 {
                let y = ball.minY + d * (0.3 + CGFloat(i) * 0.2)
                strands.move(to: CGPoint(x: ball.midX, y: y - d * 0.1))
                strands.addQuadCurve(to: CGPoint(x: ball.maxX + d * 0.1, y: y + d * 0.15),
                                     control: CGPoint(x: ball.maxX, y: y - d * 0.1))
            }
            inner.stroke(strands, with: .color(Color(hex: 0x8E2424).opacity(0.55)), lineWidth: max(0.8, u * 0.03))
        }
        layer.stroke(shape, with: .color(Color(hex: 0x7A1F1F)), lineWidth: max(1, u * 0.04))
    }

    /// 寝息の「z」2 つ。Canvas の中で文字を組まない（#2905）ので、線で描く。
    private static func drawZzz(above inner: CGRect, unit u: CGFloat, context: inout GraphicsContext) {
        for (i, (dx, dy, size)) in [(0.45, -0.75, 0.2), (0.66, -1.0, 0.15)].enumerated() {
            let s = u * size
            let c = CGPoint(x: inner.midX + u * dx, y: inner.minY + u * dy)
            let z = Path { path in
                path.move(to: CGPoint(x: c.x - s / 2, y: c.y - s / 2))
                path.addLine(to: CGPoint(x: c.x + s / 2, y: c.y - s / 2))
                path.addLine(to: CGPoint(x: c.x - s / 2, y: c.y + s / 2))
                path.addLine(to: CGPoint(x: c.x + s / 2, y: c.y + s / 2))
            }
            context.stroke(z, with: .color(Color(hex: 0x6C7FB8).opacity(i == 0 ? 0.85 : 0.6)),
                           style: StrokeStyle(lineWidth: max(1.5, s * 0.28), lineCap: .round, lineJoin: .round))
        }
    }

    // MARK: 注ぐ途中（器の外）

    /// 器の外の道（移動元の口の上から弧を描いて移動先の口の上へ）。両端は器の中を上がりきった・滑り込み始める所。
    static func pourCurve(_ pour: CatSortLastMove, layout: CatSortLayout) -> (start: CGPoint, control: CGPoint, end: CGPoint) {
        let u = layout.unit
        let from = layout.inner(pour.from)
        let to = layout.inner(pour.to)
        // 口の上の段（`rimPosition`）に寝ている猫の、体の真ん中の高さ。
        let above = (rimPosition(capacity: layout.capacity) - CGFloat(layout.capacity) + 0.5) * u
        let start = CGPoint(x: from.midX, y: from.minY - above)
        let end = CGPoint(x: to.midX, y: to.minY - above)
        // 上の段どうしでも盤の上にはみ出しすぎないよう、弧の頂点は盤の上端から少し下で止める。
        let control = CGPoint(x: (start.x + end.x) / 2, y: max(u * 0.4, min(start.y, end.y) - u * 1.2))
        return (start, control, end)
    }

    static func bezier(_ curve: (start: CGPoint, control: CGPoint, end: CGPoint), _ t: CGFloat) -> CGPoint {
        let a = (1 - t) * (1 - t)
        let b = 2 * (1 - t) * t
        let c = t * t
        return CGPoint(x: a * curve.start.x + b * curve.control.x + c * curve.end.x,
                       y: a * curve.start.y + b * curve.control.y + c * curve.end.y)
    }

    /// 器の外を移っていく 1 匹（1 個）。猫は伸びの絵で、餅のように縦に伸びながら弧を描く。毛糸玉・箱入り猫は跳ぶ。
    private static func drawFlying(_ pour: CatSortLastMove, t: CGFloat, layout: CatSortLayout, context: inout GraphicsContext) {
        let u = layout.unit
        let curve = pourCurve(pour, layout: layout)
        let eased = CatSortMotion.easeInOut(t)
        let point = bezier(curve, eased)
        let ahead = bezier(curve, min(1, eased + 0.02))
        let behind = bezier(curve, max(0, eased - 0.02))
        let leftward = curve.end.x < curve.start.x
        switch pour.item {
        case .cat(let coat):
            let stretch = CatSortMotion.arcStretch(t)
            let width = u * 1.4 * (1 + 0.2 * stretch)
            let height = width / CatSortCatArt.aspect(.stretch) * (1 + stretch)
            // 進む向きに少し傾ける（顔が先頭）。
            var angle = atan2(ahead.y - behind.y, ahead.x - behind.x)
            if leftward { angle -= .pi }
            var layer = context
            // 盤の上端で切れないよう、頭の上まで盤の中に収める（上の段どうしは天井沿いに滑っていく）。
            layer.translateBy(x: point.x, y: max(point.y, height * 0.5 + u * 0.05))
            layer.rotate(by: .radians(Double(angle) * 0.45))
            let rect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
            CatSortCatArt.draw(coat, .stretch, in: rect, flipped: leftward,
                               charm: CatSortCatArt.charmDiameter(unit: u), context: &layer)
        case .yarn:
            let rect = CGRect(x: point.x - u * 0.875, y: point.y - u * 0.5, width: u * 1.75, height: u)
            drawYarn(in: rect, unit: u, rotation: Double(t) * 4 * .pi * (leftward ? -1 : 1), context: &context)
        case .boxed(let coat):
            let rect = CGRect(x: point.x - u * 0.875, y: point.y - u * 0.5, width: u * 1.75, height: u)
            CatSortCatArt.drawBoxed(coat: coat, in: rect, unit: u, context: &context)
        }
    }

    /// そろったときのきらきら（器のまわりに星が広がって消える）。
    private static func drawSparkles(around inner: CGRect, unit u: CGFloat, progress: CGFloat, context: inout GraphicsContext) {
        let center = CGPoint(x: inner.midX, y: inner.minY - u * 0.2)
        let radius = u * (0.6 + 1.0 * progress)
        let alpha = 1 - progress
        for i in 0..<8 {
            let angle = Double(i) / 8 * 2 * .pi - .pi / 2
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius * 0.75)
            let s = u * (i % 2 == 0 ? 0.16 : 0.11)
            let star = Path { path in
                path.move(to: CGPoint(x: point.x, y: point.y - s))
                path.addQuadCurve(to: CGPoint(x: point.x + s, y: point.y), control: point)
                path.addQuadCurve(to: CGPoint(x: point.x, y: point.y + s), control: point)
                path.addQuadCurve(to: CGPoint(x: point.x - s, y: point.y), control: point)
                path.addQuadCurve(to: CGPoint(x: point.x, y: point.y - s), control: point)
            }
            context.fill(star, with: .color(Color(hex: i % 2 == 0 ? 0xF5C542 : 0xF28CA0).opacity(alpha)))
        }
    }
}

extension CatSortVesselStyle {
    /// 器の内側の奥の色。
    var interior: Color {
        switch self {
        case .donabe: Color(hex: 0x6B4A36)
        case .catBowl: Color(hex: 0xE9DCC6)
        case .catBed: Color(hex: 0xF3D9CC)
        case .laundry: Color(hex: 0xD6ECF5)
        case .yarnBasket: Color(hex: 0x7A4E2A)
        }
    }
}
