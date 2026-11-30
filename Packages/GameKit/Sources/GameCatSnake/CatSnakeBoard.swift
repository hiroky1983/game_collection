import SwiftUI
import Core
import CoreCatArt

/// 盤に描く猫の顔つき。
enum CatSnakeMood: Hashable {
    case normal, stuck, full

    var pose: CatArt.Pose {
        switch self {
        case .normal: .faceNormal
        case .stuck: .faceWow
        case .full: .faceNormal
        }
    }
}

/// おじさんの家の床（家具・おやつ）と、のびる猫を 1 枚の `Canvas` に描く。
///
/// 猫は `previousBody` → `body` を `progress`（0〜1）で補間した位置に描く（1 手で 1 マスすべる）。
/// 頭は `CatArt` の顔の絵、胴はハチワレ柄の帯（灰色の背に白のふち）と、しっぽの先・赤い首輪と金の鈴をコードで描く。
/// 装飾なので VoiceOver には盤全体を 1 つの要素として別に読ませる（`CatSnakeView`）。
struct CatSnakeBoard: View {
    let room: CatSnakeStage
    let state: CatSnakeState
    let previousBody: [Int]
    let progress: Double
    let mood: CatSnakeMood

    var body: some View {
        Canvas { context, size in
            let cell = min(size.width / CGFloat(room.width), size.height / CGFloat(room.height))
            let origin = CGPoint(x: (size.width - cell * CGFloat(room.width)) / 2,
                                 y: (size.height - cell * CGFloat(room.height)) / 2)
            drawFloor(&context, cell: cell, origin: origin)
            drawFurniture(&context, cell: cell, origin: origin)
            drawTreats(&context, cell: cell, origin: origin)
            drawCat(&context, cell: cell, origin: origin)
        }
    }

    // MARK: - 床・家具・おやつ

    private func rect(_ index: Int, cell: CGFloat, origin: CGPoint) -> CGRect {
        let p = room.point(index)
        return CGRect(x: origin.x + CGFloat(p.x) * cell, y: origin.y + CGFloat(p.y) * cell, width: cell, height: cell)
    }

    private func drawFloor(_ context: inout GraphicsContext, cell: CGFloat, origin: CGPoint) {
        let whole = CGRect(x: origin.x, y: origin.y, width: cell * CGFloat(room.width), height: cell * CGFloat(room.height))
        context.fill(Path(roundedRect: whole, cornerRadius: cell * 0.18), with: .color(Color(hex: 0xF3DDB5)))
        // 板張りの床（1 マスおきに少し濃い板）。
        for index in 0..<room.cellCount where (room.point(index).x + room.point(index).y) % 2 == 1 {
            context.fill(Path(rect(index, cell: cell, origin: origin)), with: .color(Color(hex: 0xE9CFA1).opacity(0.7)))
        }
        for y in 1..<room.height {
            var line = Path()
            line.move(to: CGPoint(x: whole.minX, y: whole.minY + CGFloat(y) * cell))
            line.addLine(to: CGPoint(x: whole.maxX, y: whole.minY + CGFloat(y) * cell))
            context.stroke(line, with: .color(Color(hex: 0xC9A47A).opacity(0.35)), lineWidth: 1)
        }
        context.stroke(Path(roundedRect: whole, cornerRadius: cell * 0.18), with: .color(Color(hex: 0x8A6440)),
                       lineWidth: max(2, cell * 0.08))
    }

    /// 家具はマスごとに絵柄を変える（ソファ・椅子・本棚など。並びはマスの番号で決まり、遊ぶたびに変わらない）。
    private static let furnitureSymbols = ["sofa.fill", "chair.fill", "books.vertical.fill", "lamp.table.fill",
                                           "cabinet.fill", "shippingbox.fill"]

    private func drawFurniture(_ context: inout GraphicsContext, cell: CGFloat, origin: CGPoint) {
        for index in room.blocked.sorted() {
            let box = rect(index, cell: cell, origin: origin).insetBy(dx: cell * 0.05, dy: cell * 0.05)
            let shape = Path(roundedRect: box, cornerRadius: cell * 0.14)
            context.fill(shape, with: .color(Color(hex: 0xB98A5E)))
            context.stroke(shape, with: .color(Color(hex: 0x7A5434)), lineWidth: max(1, cell * 0.05))
            var symbol = context.resolve(Image(systemName: Self.furnitureSymbols[(index * 7 + 3) % Self.furnitureSymbols.count]))
            symbol.shading = .color(Color(hex: 0xF6E7CF))
            context.draw(symbol, in: box.insetBy(dx: cell * 0.2, dy: cell * 0.2))
        }
    }

    private func drawTreats(_ context: inout GraphicsContext, cell: CGFloat, origin: CGPoint) {
        for (index, treat) in state.treats {
            let box = rect(index, cell: cell, origin: origin)
            // 小皿。
            let plate = box.insetBy(dx: cell * 0.14, dy: cell * 0.14)
            context.fill(Path(ellipseIn: plate), with: .color(.white.opacity(0.75)))
            context.stroke(Path(ellipseIn: plate), with: .color(Color(hex: 0xC9A47A).opacity(0.6)), lineWidth: 1)
            switch treat {
            case .niboshi:
                var fish = context.resolve(Image(systemName: "fish.fill"))
                fish.shading = .color(Color(hex: 0x6F8AA3))
                context.draw(fish, in: box.insetBy(dx: cell * 0.24, dy: cell * 0.28))
            case .pouch:
                let pouch = CGRect(x: box.midX - cell * 0.15, y: box.midY - cell * 0.24, width: cell * 0.3, height: cell * 0.48)
                let shape = Path(roundedRect: pouch, cornerRadius: cell * 0.06)
                context.fill(shape, with: .color(Color(hex: 0xEE8FA8)))
                // 切り口のギザギザ代わりの帯と、まん中の白い札。
                context.fill(Path(CGRect(x: pouch.minX, y: pouch.minY, width: pouch.width, height: pouch.height * 0.18)),
                             with: .color(Color(hex: 0xC9607E)))
                context.fill(Path(roundedRect: pouch.insetBy(dx: pouch.width * 0.22, dy: pouch.height * 0.34)
                                    .offsetBy(dx: 0, dy: pouch.height * 0.06),
                                  cornerRadius: cell * 0.03),
                             with: .color(.white.opacity(0.9)))
            }
        }
    }

    // MARK: - 猫

    private func center(_ index: Int, cell: CGFloat, origin: CGPoint) -> CGPoint {
        let p = room.point(index)
        return CGPoint(x: origin.x + (CGFloat(p.x) + 0.5) * cell, y: origin.y + (CGFloat(p.y) + 0.5) * cell)
    }

    /// 胴の各節の今の位置。伸びた手では、新しいしっぽは前のしっぽの位置から動かない。
    private func joints(cell: CGFloat, origin: CGPoint) -> [CGPoint] {
        let t = CGFloat(max(0, min(1, progress)))
        let from = previousBody.isEmpty ? state.body : previousBody
        return state.body.enumerated().map { index, cellIndex in
            let start = center(index < from.count ? from[index] : from[from.count - 1], cell: cell, origin: origin)
            let end = center(cellIndex, cell: cell, origin: origin)
            return CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)
        }
    }

    private func drawCat(_ context: inout GraphicsContext, cell: CGFloat, origin: CGPoint) {
        let points = joints(cell: cell, origin: origin)
        guard let head = points.first else { return }
        var band = Path()
        band.move(to: head)
        for point in points.dropFirst() { band.addLine(to: point) }
        let round = StrokeStyle(lineWidth: cell * 0.68, lineCap: .round, lineJoin: .round)
        // 影 → 白のふち → 灰色の背（ハチワレ）。
        context.stroke(band.offsetBy(dx: 0, dy: cell * 0.05), with: .color(.black.opacity(0.12)), style: round)
        context.stroke(band, with: .color(.white), style: round)
        context.stroke(band, with: .color(Color(hex: 0x8C8F96)),
                       style: StrokeStyle(lineWidth: cell * 0.42, lineCap: .round, lineJoin: .round))
        // 背中の縞（濃い灰色の短い線を節ごとに）。
        for (a, b) in zip(points.dropFirst(), points.dropFirst(2)) {
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            let normal = unitNormal(from: a, to: b)
            var stripe = Path()
            stripe.move(to: CGPoint(x: mid.x - normal.dx * cell * 0.14, y: mid.y - normal.dy * cell * 0.14))
            stripe.addLine(to: CGPoint(x: mid.x + normal.dx * cell * 0.14, y: mid.y + normal.dy * cell * 0.14))
            context.stroke(stripe, with: .color(Color(hex: 0x6B6E75)),
                           style: StrokeStyle(lineWidth: cell * 0.07, lineCap: .round))
        }
        drawTail(&context, points: points, cell: cell)
        drawCollar(&context, points: points, cell: cell)
        // 頭（顔の絵）。
        let size = cell * 1.18
        let aspect = CatArt.aspect(mood.pose)
        let faceRect = CGRect(x: head.x - size * aspect / 2, y: head.y - size / 2 - cell * 0.06, width: size * aspect, height: size)
        if let image = CatArt.cgImage(mood.pose) {
            context.draw(Image(decorative: image, scale: 1), in: faceRect)
        } else {
            var symbol = context.resolve(Image(systemName: "cat.fill"))
            symbol.shading = .color(Color(hex: 0x6B6E75))
            context.draw(symbol, in: faceRect)
        }
    }

    /// しっぽの先（最後の節から外へ、くるんと曲がった灰色の線）。
    private func drawTail(_ context: inout GraphicsContext, points: [CGPoint], cell: CGFloat) {
        guard points.count >= 2 else { return }
        let end = points[points.count - 1]
        let before = points[points.count - 2]
        var direction = CGVector(dx: end.x - before.x, dy: end.y - before.y)
        let length = max(0.001, hypot(direction.dx, direction.dy))
        direction = CGVector(dx: direction.dx / length, dy: direction.dy / length)
        let normal = CGVector(dx: -direction.dy, dy: direction.dx)
        let base = CGPoint(x: end.x + direction.dx * cell * 0.22, y: end.y + direction.dy * cell * 0.22)
        let tip = CGPoint(x: end.x + direction.dx * cell * 0.5 + normal.dx * cell * 0.22,
                          y: end.y + direction.dy * cell * 0.5 + normal.dy * cell * 0.22)
        let control = CGPoint(x: end.x + direction.dx * cell * 0.55 - normal.dx * cell * 0.06,
                              y: end.y + direction.dy * cell * 0.55 - normal.dy * cell * 0.06)
        var tail = Path()
        tail.move(to: base)
        tail.addQuadCurve(to: tip, control: control)
        context.stroke(tail, with: .color(.white), style: StrokeStyle(lineWidth: cell * 0.2, lineCap: .round))
        context.stroke(tail, with: .color(Color(hex: 0x6B6E75)), style: StrokeStyle(lineWidth: cell * 0.13, lineCap: .round))
    }

    /// 頭のすぐ後ろの赤い首輪と金の鈴。
    private func drawCollar(_ context: inout GraphicsContext, points: [CGPoint], cell: CGFloat) {
        guard points.count >= 2 else { return }
        let head = points[0]
        let next = points[1]
        let distance = hypot(next.x - head.x, next.y - head.y)
        guard distance > 0.01 else { return }
        let along = CGVector(dx: (next.x - head.x) / distance, dy: (next.y - head.y) / distance)
        let normal = unitNormal(from: head, to: next)
        let middle = CGPoint(x: head.x + along.dx * cell * 0.42, y: head.y + along.dy * cell * 0.42)
        var collar = Path()
        collar.move(to: CGPoint(x: middle.x - normal.dx * cell * 0.3, y: middle.y - normal.dy * cell * 0.3))
        collar.addLine(to: CGPoint(x: middle.x + normal.dx * cell * 0.3, y: middle.y + normal.dy * cell * 0.3))
        context.stroke(collar, with: .color(Color(hex: 0xD83A3A)), style: StrokeStyle(lineWidth: cell * 0.1, lineCap: .round))
        let bell = CGRect(x: middle.x - cell * 0.08, y: middle.y - cell * 0.08, width: cell * 0.16, height: cell * 0.16)
        context.fill(Path(ellipseIn: bell), with: .color(Color(hex: 0xF2C230)))
        context.stroke(Path(ellipseIn: bell), with: .color(Color(hex: 0xA77B12)), lineWidth: max(0.5, cell * 0.02))
    }

    private func unitNormal(from a: CGPoint, to b: CGPoint) -> CGVector {
        let length = max(0.001, hypot(b.x - a.x, b.y - a.y))
        return CGVector(dx: -(b.y - a.y) / length, dy: (b.x - a.x) / length)
    }
}

