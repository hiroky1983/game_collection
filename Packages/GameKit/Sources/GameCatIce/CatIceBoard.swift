import SwiftUI
import Core
import CoreCatArt

/// 磨きたてのフローリングの盤。動かないマス（床・家具・ラグ・ごはん皿）の上に、段ボールと猫を位置で重ねる。
///
/// 盤の大きさは親が決めた正方形に合わせ、1 マスの辺は `min(幅 ÷ 列数, 高さ ÷ 行数)`。
/// 読み上げは盤全体を 1 つの要素にまとめる（`CatIceView` が名前と操作を付ける）。
struct CatIceBoard: View {
    let model: CatIceModel
    /// 滑っている最中か（猫を飛びつく絵にする）。
    let isSliding: Bool

    var body: some View {
        GeometryReader { geo in
            let stage = model.stage
            let cell = floor(min(geo.size.width / CGFloat(stage.width), geo.size.height / CGFloat(stage.height)))
            let boardSize = CGSize(width: cell * CGFloat(stage.width), height: cell * CGFloat(stage.height))
            ZStack(alignment: .topLeading) {
                CatIceFloor(columns: stage.width, rows: stage.height, cell: cell)
                ForEach(0..<stage.height, id: \.self) { y in
                    ForEach(0..<stage.width, id: \.self) { x in
                        let point = CatIcePoint(x: x, y: y)
                        CatIceTileView(tile: stage.tile(at: point), point: point,
                                       isEating: model.isCleared && point == stage.dish)
                            .frame(width: cell, height: cell)
                            .position(center(point, cell: cell))
                    }
                }
                ForEach(Array(model.boxes.enumerated()), id: \.offset) { _, box in
                    CatIceBox()
                        .frame(width: cell * 0.84, height: cell * 0.84)
                        .position(center(box, cell: cell))
                }
                cat(cell: cell)
                    .position(center(model.state.cat, cell: cell))
            }
            .frame(width: boardSize.width, height: boardSize.height)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .strokeBorder(Color(hex: 0x8A5A32), lineWidth: 3)
            )
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(CGFloat(model.stage.width) / CGFloat(model.stage.height), contentMode: .fit)
    }

    private func center(_ p: CatIcePoint, cell: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(p.x) + 0.5) * cell, y: (CGFloat(p.y) + 0.5) * cell)
    }

    /// 会長の猫。止まっているときは正面に座り、滑っているあいだは飛びつく絵、クリアしたらごろん。
    private func cat(cell: CGFloat) -> some View {
        let pose: CatArt.Pose = model.isCleared ? .belly : (isSliding ? .pounce : .sitFront)
        let facesLeft = isSliding && model.lastDirection == .left
        return CatArt.image(pose)
            .frame(width: cell * (pose == .pounce ? 1.25 : 1.0), height: cell * 0.98)
            .scaleEffect(x: facesLeft ? -1 : 1, y: 1)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
            .allowsHitTesting(false)
    }
}

/// 板張りの床。板の継ぎ目と、磨いたつやの斜めの光を描く。
private struct CatIceFloor: View {
    let columns: Int
    let rows: Int
    let cell: CGFloat

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0xE9C495)))
            // 板（1 行に 1 枚ずつ、色をすこし変える）。
            for row in 0..<rows {
                let rect = CGRect(x: 0, y: CGFloat(row) * cell, width: size.width, height: cell)
                let tone = row.isMultiple(of: 2) ? Color(hex: 0xEDCB9F) : Color(hex: 0xE4BC8A)
                context.fill(Path(rect), with: .color(tone))
                context.stroke(Path(CGRect(x: 0, y: rect.minY, width: size.width, height: 0.5)),
                               with: .color(Color(hex: 0xB98A5A).opacity(0.6)), lineWidth: 1)
                // 板の継ぎ目（行ごとにずらす）。
                let offset = row.isMultiple(of: 2) ? 0 : 1.5
                var x = (CGFloat(offset) + 2) * cell
                while x < size.width {
                    context.stroke(Path(CGRect(x: x, y: rect.minY, width: 0.5, height: cell)),
                                   with: .color(Color(hex: 0xB98A5A).opacity(0.45)), lineWidth: 1)
                    x += 3 * cell
                }
            }
            // つや（斜めの白い帯）。
            for index in 0..<3 {
                let start = CGFloat(index) * size.width * 0.38 + size.width * 0.05
                var shine = Path()
                shine.move(to: CGPoint(x: start, y: 0))
                shine.addLine(to: CGPoint(x: start + cell * 0.5, y: 0))
                shine.addLine(to: CGPoint(x: start + cell * 0.5 - size.height * 0.6, y: size.height))
                shine.addLine(to: CGPoint(x: start - size.height * 0.6, y: size.height))
                shine.closeSubpath()
                context.fill(shine, with: .color(.white.opacity(0.16)))
            }
        }
        .frame(width: cell * CGFloat(columns), height: cell * CGFloat(rows))
        .accessibilityHidden(true)
    }
}

/// 動かないマス 1 つ。床は何も描かない（`CatIceFloor` が描く）。
private struct CatIceTileView: View {
    let tile: CatIceTile
    let point: CatIcePoint
    let isEating: Bool

    /// 家具の絵（位置で決まった順に選ぶ。乱数は使わない）。
    private static let furniture = ["sofa.fill", "chair.lounge.fill", "lamp.floor.fill", "books.vertical.fill",
                                    "cabinet.fill", "chair.fill", "tv.fill", "bed.double.fill"]

    var body: some View {
        switch tile {
        case .floor:
            Color.clear
        case .furniture:
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(hex: 0x9C6B43))
                    .padding(1.5)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
                Image(systemName: Self.furniture[(point.x * 5 + point.y * 3) % Self.furniture.count])
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color(hex: 0xFFE9CC))
                    .padding(6)
            }
        case .rug:
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(hex: 0x7FB8A4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                        .padding(3)
                )
                .padding(2)
        case .dish:
            CatIceDish(isEating: isEating)
                .padding(3)
        }
    }
}

/// ごはん皿（カリカリが山盛り）。食べ終わると減る。
struct CatIceDish: View {
    let isEating: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                Ellipse()
                    .fill(Color(hex: 0xE2574C))
                    .frame(width: w, height: w * 0.46)
                    .offset(y: w * 0.2)
                Ellipse()
                    .fill(Color(hex: 0xF7A48E))
                    .frame(width: w * 0.8, height: w * 0.28)
                    .offset(y: w * 0.12)
                if !isEating {
                    ForEach(0..<5, id: \.self) { index in
                        Circle()
                            .fill(Color(hex: 0x9A5B2A))
                            .frame(width: w * 0.16, height: w * 0.16)
                            .offset(x: CGFloat(index - 2) * w * 0.12, y: w * (index.isMultiple(of: 2) ? 0.08 : 0.02))
                    }
                }
            }
            .frame(width: w, height: geo.size.height)
        }
    }
}

/// 段ボール箱。
struct CatIceBox: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color(hex: 0xC98F55))
            Rectangle()
                .fill(Color(hex: 0xE8C089))
                .frame(width: 6)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .strokeBorder(Color(hex: 0x8E5D2E), lineWidth: 1.5)
        }
        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
    }
}
