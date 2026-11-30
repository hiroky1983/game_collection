import SwiftUI
import Core
import CoreCatArt

/// 家具 1 つの見た目（色の面＋記号）。読み上げは盤の側（`CatSlideView`）で付けるので、ここは装飾だけ。
struct CatSlideFurniture: View {
    let kind: CatSlideKind
    let axis: CatSlideAxis
    let cell: CGFloat

    var body: some View {
        let corner = cell * 0.18
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [palette.top, palette.bottom], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: corner * 0.7, style: .continuous)
                .fill(palette.inner)
                .padding(cell * 0.12)
            detail
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .foregroundStyle(palette.symbol)
                .frame(width: cell * 0.44, height: cell * 0.44)
        }
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(palette.bottom.opacity(0.9), lineWidth: max(1.5, cell * 0.04))
        )
        .accessibilityHidden(true)
    }

    /// 種類ごとの小さな模様（ソファの肘掛け・本棚の段・こたつの天板の縁・段ボールのテープ）。
    @ViewBuilder private var detail: some View {
        switch kind {
        case .sofa:
            // 両端の肘掛け（向きに沿った端に置く）。
            let arm = cell * 0.22
            if axis == .horizontal {
                HStack { armRest(width: arm, height: nil); Spacer(); armRest(width: arm, height: nil) }
                    .padding(cell * 0.06)
            } else {
                VStack { armRest(width: nil, height: arm); Spacer(); armRest(width: nil, height: arm) }
                    .padding(cell * 0.06)
            }
        case .bookshelf:
            // 棚板（向きに直交する細い線）。
            if axis == .vertical {
                VStack(spacing: cell * 0.5) {
                    ForEach(0..<4, id: \.self) { _ in Rectangle().fill(palette.bottom.opacity(0.5)).frame(height: 2) }
                }
                .padding(.horizontal, cell * 0.14)
            } else {
                HStack(spacing: cell * 0.5) {
                    ForEach(0..<4, id: \.self) { _ in Rectangle().fill(palette.bottom.opacity(0.5)).frame(width: 2) }
                }
                .padding(.vertical, cell * 0.14)
            }
        case .kotatsu:
            // 布団のすそ（四隅の丸み）。
            RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous)
                .strokeBorder(palette.bottom.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                .padding(cell * 0.2)
        case .box:
            // 真ん中のガムテープ（向きに沿って 1 本）。
            if axis == .horizontal {
                Rectangle().fill(Color(hex: 0xE8C98E).opacity(0.85)).frame(height: cell * 0.16)
            } else {
                Rectangle().fill(Color(hex: 0xE8C98E).opacity(0.85)).frame(width: cell * 0.16)
            }
        case .cat:
            EmptyView()
        }
    }

    private func armRest(width: CGFloat?, height: CGFloat?) -> some View {
        RoundedRectangle(cornerRadius: cell * 0.1, style: .continuous)
            .fill(palette.bottom.opacity(0.55))
            .frame(width: width, height: height)
    }

    private var symbol: String {
        switch kind {
        case .sofa: "sofa.fill"
        case .bookshelf: "books.vertical.fill"
        case .kotatsu: "flame.fill"
        case .box: "shippingbox.fill"
        case .cat: "cat.fill"
        }
    }

    private var palette: (top: Color, bottom: Color, inner: Color, symbol: Color) {
        switch kind {
        case .sofa: (Color(hex: 0x7FB3A3), Color(hex: 0x4E8775), Color(hex: 0x9CC8BA), Color.white.opacity(0.9))
        case .bookshelf: (Color(hex: 0xA97A52), Color(hex: 0x7A5233), Color(hex: 0xC4976C), Color.white.opacity(0.85))
        case .kotatsu: (Color(hex: 0xE58A6E), Color(hex: 0xB65A44), Color(hex: 0xF2A98F), Color(hex: 0xFFE3A3))
        case .box: (Color(hex: 0xD9A866), Color(hex: 0xAF7D3E), Color(hex: 0xE6BE84), Color(hex: 0x7A5420))
        case .cat: (Color(hex: 0xFFF3D6), Color(hex: 0xE7C98F), Color(hex: 0xFFF8E6), Color.gray)
        }
    }
}

/// 会長の猫（横 2 マス）。寝そべった絵を座布団に載せる。クリアしたら日だまりでくつろぐ絵に替える。
struct CatSlideCatPiece: View {
    let pose: CatArt.Pose
    let cell: CGFloat
    let basking: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous)
                .fill(basking ? Color(hex: 0xFFE7A0) : Color(hex: 0xF6D9E0))
                .padding(.vertical, cell * 0.1)
            RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous)
                .strokeBorder(basking ? Color(hex: 0xF0B940) : Color(hex: 0xD98AA0), lineWidth: max(1.5, cell * 0.05))
                .padding(.vertical, cell * 0.1)
            CatArt.image(pose)
                .padding(.horizontal, cell * 0.08)
                .padding(.vertical, cell * 0.02)
        }
        .accessibilityHidden(true)
    }
}

/// 部屋の床と、右の壁の窓・日だまり。マスの線は薄く、猫の行の右端だけ明るく塗る。
struct CatSlideRoom: View {
    let cell: CGFloat
    let windowWidth: CGFloat
    let glowing: Bool

    var body: some View {
        let side = cell * CGFloat(CatSlideBoard.size)
        ZStack(alignment: .topLeading) {
            // 床（板の目）。
            RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xF3DDB8), Color(hex: 0xE6C796)], startPoint: .top, endPoint: .bottom))
                .frame(width: side, height: side)
            Path { path in
                for index in 1..<CatSlideBoard.size {
                    let offset = cell * CGFloat(index)
                    path.move(to: CGPoint(x: offset, y: 0)); path.addLine(to: CGPoint(x: offset, y: side))
                    path.move(to: CGPoint(x: 0, y: offset)); path.addLine(to: CGPoint(x: side, y: offset))
                }
            }
            .stroke(Color(hex: 0xC9A26A).opacity(0.45), lineWidth: 1)
            // 窓から差す日だまり（猫の行・右 3 マス）。
            LinearGradient(colors: [Color(hex: 0xFFE27A).opacity(0), Color(hex: 0xFFE27A).opacity(glowing ? 0.95 : 0.6)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: cell * 3, height: cell)
                .offset(x: side - cell * 3, y: cell * CGFloat(CatSlideBoard.exitRow))
            // 窓（右の壁）。
            RoundedRectangle(cornerRadius: windowWidth * 0.3, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xBFE6FF), Color(hex: 0xFFF3B0)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    Image(systemName: "sun.max.fill")
                        .resizable().scaledToFit()
                        .foregroundStyle(Color(hex: 0xF4A915))
                        .padding(windowWidth * 0.18)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: windowWidth * 0.3, style: .continuous)
                        .strokeBorder(Color(hex: 0x8B6A45), lineWidth: 2)
                )
                .frame(width: windowWidth, height: cell * 0.96)
                .offset(x: side + 2, y: cell * CGFloat(CatSlideBoard.exitRow) + cell * 0.02)
        }
        .frame(width: side + windowWidth + 2, height: side, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}
