import SwiftUI
import Core

/// 家具 1 つの見た目（真上から見た部屋の家具）。読み上げは盤の側で付けるので、ここは装飾だけ。
///
/// 家具は種類ごとに形を描き分け、向き（横・縦）に合わせて回す代わりに、長い辺に沿って模様を並べる。
struct CatSlideFurniture: View {
    let kind: CatSlideKind
    let axis: CatSlideAxis
    let length: Int
    let cell: CGFloat

    private var horizontal: Bool { axis == .horizontal }
    private var line: CGFloat { max(1.5, cell * 0.04) }

    var body: some View {
        Group {
            switch kind {
            case .sofa: sofa
            case .bookshelf: bookshelf
            case .kotatsu: kotatsu
            case .box: box
            case .chest: chest
            case .plant: plant
            case .robot: robot
            case .cat: EmptyView()
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - ソファ（背もたれ・肘掛け・座面のクッション）

    private var sofa: some View {
        let corner = cell * 0.22
        let back = cell * 0.26
        let arm = cell * 0.2
        return ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x6FA898), Color(hex: 0x4A7F6E)], startPoint: .top, endPoint: .bottom))
            // 座面のクッション（長さぶん並べる）。
            stack(spacing: cell * 0.06) {
                ForEach(0..<length, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: cell * 0.14, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0xA8D5C6), Color(hex: 0x86BFAD)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(
                            RoundedRectangle(cornerRadius: cell * 0.14, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.35), lineWidth: line * 0.6)
                                .padding(cell * 0.05)
                        )
                }
            }
            .padding(horizontal ? EdgeInsets(top: back, leading: arm, bottom: cell * 0.08, trailing: arm)
                                : EdgeInsets(top: arm, leading: back, bottom: arm, trailing: cell * 0.08))
        }
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(Color(hex: 0x3B6A5B), lineWidth: line)
        )
    }

    // MARK: - 本棚（木の枠に色とりどりの背表紙）

    private static let spineColors: [Color] = [
        Color(hex: 0xD9695F), Color(hex: 0xF0B957), Color(hex: 0x6B9AD1), Color(hex: 0x8CC084),
        Color(hex: 0xB487C9), Color(hex: 0xE88D5A), Color(hex: 0x5FB3B0),
    ]

    private var bookshelf: some View {
        let count = length * 4
        return ZStack {
            RoundedRectangle(cornerRadius: cell * 0.1, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xA97A52), Color(hex: 0x7A5233)], startPoint: .top, endPoint: .bottom))
            stack(spacing: cell * 0.03) {
                ForEach(0..<count, id: \.self) { index in
                    RoundedRectangle(cornerRadius: cell * 0.03)
                        .fill(Self.spineColors[(index * 3 + length) % Self.spineColors.count])
                        .overlay(alignment: horizontal ? .top : .leading) {
                            Rectangle().fill(Color.white.opacity(0.35))
                                .frame(width: horizontal ? nil : cell * 0.08, height: horizontal ? cell * 0.08 : nil)
                        }
                        .padding(horizontal ? .vertical : .horizontal, index.isMultiple(of: 3) ? cell * 0.04 : 0)
                }
            }
            .padding(cell * 0.12)
        }
        .overlay(
            RoundedRectangle(cornerRadius: cell * 0.1, style: .continuous)
                .strokeBorder(Color(hex: 0x5E3F27), lineWidth: line)
        )
    }

    // MARK: - こたつ（布団のすそ・天板・みかん）

    private var kotatsu: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xE58A6E), Color(hex: 0xC4654D)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: cell * 0.3, style: .continuous)
                        .strokeBorder(Color(hex: 0xFFD9C7).opacity(0.7), style: StrokeStyle(lineWidth: line, dash: [cell * 0.12, cell * 0.08]))
                        .padding(cell * 0.06)
                )
            RoundedRectangle(cornerRadius: cell * 0.08, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xC99A66), Color(hex: 0xA97A4A)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: cell * 0.08, style: .continuous)
                        .strokeBorder(Color(hex: 0x7A5233), lineWidth: line)
                )
                .padding(cell * 0.2)
            // みかん 2 つ。
            HStack(spacing: cell * 0.04) {
                mikan
                mikan.offset(y: cell * 0.06)
            }
        }
    }

    private var mikan: some View {
        Circle()
            .fill(RadialGradient(colors: [Color(hex: 0xFFC14D), Color(hex: 0xF28B1A)], center: .topLeading, startRadius: 0, endRadius: cell * 0.2))
            .frame(width: cell * 0.2, height: cell * 0.2)
            .overlay(alignment: .top) {
                Capsule().fill(Color(hex: 0x4E9A45)).frame(width: cell * 0.07, height: cell * 0.04)
            }
    }

    // MARK: - 段ボール（ふたの合わせ目とガムテープ）

    private var box: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cell * 0.06, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xDDAE6C), Color(hex: 0xBF8C4B)], startPoint: .topLeading, endPoint: .bottomTrailing))
            // ふたの合わせ目（長い辺に沿って 1 本）とガムテープ。
            if horizontal {
                Rectangle().fill(Color(hex: 0xEED39C).opacity(0.9)).frame(height: cell * 0.2)
                Rectangle().fill(Color(hex: 0x9C6E35)).frame(height: line * 0.7)
            } else {
                Rectangle().fill(Color(hex: 0xEED39C).opacity(0.9)).frame(width: cell * 0.2)
                Rectangle().fill(Color(hex: 0x9C6E35)).frame(width: line * 0.7)
            }
            Image(systemName: "pawprint.fill")
                .resizable().scaledToFit()
                .foregroundStyle(Color(hex: 0x8A5E2C).opacity(0.55))
                .frame(width: cell * 0.26, height: cell * 0.26)
                .offset(x: horizontal ? cell * 0.55 : cell * 0.2, y: horizontal ? cell * 0.22 : cell * 0.55)
        }
        .overlay(
            RoundedRectangle(cornerRadius: cell * 0.06, style: .continuous)
                .strokeBorder(Color(hex: 0x8A5E2C), lineWidth: line)
        )
    }

    // MARK: - たんす（引き出しと取っ手）

    private var chest: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cell * 0.08, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x9C6B45), Color(hex: 0x744A2B)], startPoint: .top, endPoint: .bottom))
            stack(spacing: cell * 0.06) {
                ForEach(0..<length * 2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: cell * 0.05, style: .continuous)
                        .fill(Color(hex: 0xB8865C))
                        .overlay(
                            Circle().fill(Color(hex: 0xE9C46A))
                                .frame(width: cell * 0.1, height: cell * 0.1)
                        )
                }
            }
            .padding(cell * 0.1)
        }
        .overlay(
            RoundedRectangle(cornerRadius: cell * 0.08, style: .continuous)
                .strokeBorder(Color(hex: 0x4F311B), lineWidth: line)
        )
    }

    // MARK: - 植木鉢（動かない 1 マス）

    private var plant: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xE08A5C), Color(hex: 0xB85E35)], center: .center, startRadius: 0, endRadius: cell * 0.45))
                .overlay(Circle().strokeBorder(Color(hex: 0x8C4424), lineWidth: line))
                .padding(cell * 0.08)
            ForEach(0..<5, id: \.self) { index in
                Ellipse()
                    .fill(LinearGradient(colors: [Color(hex: 0x8ED07A), Color(hex: 0x4E9A45)], startPoint: .top, endPoint: .bottom))
                    .frame(width: cell * 0.2, height: cell * 0.42)
                    .offset(y: -cell * 0.14)
                    .rotationEffect(.degrees(Double(index) * 72 + 10))
            }
            Circle().fill(Color(hex: 0xFFE07A)).frame(width: cell * 0.12, height: cell * 0.12)
        }
    }

    // MARK: - おそうじロボ（右か下にしか進まない。進む向きに矢印）

    private var robot: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cell * 0.45, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x5B6475), Color(hex: 0x353B48)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: cell * 0.45, style: .continuous)
                        .strokeBorder(Color(hex: 0x9AA4B8), lineWidth: line)
                )
            RoundedRectangle(cornerRadius: cell * 0.32, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: line)
                .padding(cell * 0.14)
            // 進む向き（+ 側）の矢印を 2 つ。
            stack(spacing: cell * 0.18) {
                ForEach(0..<2, id: \.self) { _ in
                    Image(systemName: horizontal ? "chevron.right" : "chevron.down")
                        .resizable().scaledToFit()
                        .fontWeight(.black)
                        .foregroundStyle(Color(hex: 0x7FE3C4))
                        .frame(width: cell * 0.3, height: cell * 0.3)
                }
            }
            Circle().fill(Color(hex: 0x7FE3C4))
                .frame(width: cell * 0.1, height: cell * 0.1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: horizontal ? .trailing : .bottom)
                .padding(cell * 0.12)
        }
    }

    // MARK: - 部品

    /// 向きに沿って並べる（横向きの家具は横に、縦向きは縦に）。
    @ViewBuilder
    private func stack<Content: View>(spacing: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        if horizontal {
            HStack(spacing: spacing, content: content)
        } else {
            VStack(spacing: spacing, content: content)
        }
    }
}

/// 部屋の床と、右の壁の窓・日だまり。床と窓の外の色は部屋（`CatSlideRoom`）ごとに替わる。
struct CatSlideRoomFloor: View {
    let room: CatSlideRoom
    let cell: CGFloat
    let windowWidth: CGFloat
    let glowing: Bool

    var body: some View {
        let side = cell * CGFloat(CatSlideBoard.size)
        let floor = room.floor
        let outside = room.outside
        ZStack(alignment: .topLeading) {
            // 床（板の目は横に長い板。マスの線より薄い継ぎ目を入れる）。
            RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
                .fill(LinearGradient(colors: [floor.top, floor.bottom], startPoint: .top, endPoint: .bottom))
                .frame(width: side, height: side)
            Path { path in
                for index in 1..<CatSlideBoard.size {
                    let offset = cell * CGFloat(index)
                    path.move(to: CGPoint(x: 0, y: offset)); path.addLine(to: CGPoint(x: side, y: offset))
                }
                // 板の継ぎ目（行ごとにずらす）。
                for row in 0..<CatSlideBoard.size {
                    let x = cell * (row.isMultiple(of: 2) ? 2 : 4)
                    path.move(to: CGPoint(x: x, y: cell * CGFloat(row)))
                    path.addLine(to: CGPoint(x: x, y: cell * CGFloat(row + 1)))
                }
            }
            .stroke(floor.line.opacity(0.4), lineWidth: 1)
            // 列の目安（とても薄い点線）。
            Path { path in
                for index in 1..<CatSlideBoard.size {
                    let offset = cell * CGFloat(index)
                    path.move(to: CGPoint(x: offset, y: 0)); path.addLine(to: CGPoint(x: offset, y: side))
                }
            }
            .stroke(floor.line.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
            // 窓から差す日だまり（猫の行・右 3 マス）。
            LinearGradient(colors: [Color(hex: 0xFFE27A).opacity(0), Color(hex: 0xFFE27A).opacity(glowing ? 0.95 : 0.6)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: cell * 3, height: cell)
                .offset(x: side - cell * 3, y: cell * CGFloat(CatSlideBoard.exitRow))
            // 窓（右の壁）。外の景色の色。
            RoundedRectangle(cornerRadius: windowWidth * 0.3, style: .continuous)
                .fill(LinearGradient(colors: [outside.sky, outside.horizon, outside.ground], startPoint: .top, endPoint: .bottom))
                .overlay(
                    Image(systemName: "sun.max.fill")
                        .resizable().scaledToFit()
                        .foregroundStyle(Color(hex: 0xF4A915))
                        .padding(windowWidth * 0.18)
                        .offset(y: -cell * 0.12)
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
