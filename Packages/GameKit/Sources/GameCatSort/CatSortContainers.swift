import SwiftUI
import Core
import CoreOjisanPixel

/// 縦に積む器の見た目（#3569）。中身（猫の列）は下に寄せて重ねる。
/// ねこは液体 = 土鍋 / 迷子の子猫 = かごの寝床（一番下に首輪の母猫）か空き座布団 / ねこ団子 = こたつ。
struct CatSortContainer<Content: View>: View {
    let rule: CatSortRule
    let mother: CatCoat?
    let capacity: Int
    let catSize: CGFloat
    let isSelected: Bool
    let isComplete: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ZStack(alignment: .bottom) {
                vessel
                VStack(spacing: 0) {
                    content()
                    if let mother {
                        CatSortCatFace(coat: mother, collar: true)
                            .frame(width: catSize * 1.3, height: catSize * 1.3)
                    }
                }
                .padding(.bottom, bottomInset)
            }
            .overlay(alignment: .top) { badge }
        }
        .padding(.horizontal, 3)
    }

    private var vesselHeight: CGFloat {
        let cats = CGFloat(capacity) * catSize * 1.04
        switch rule {
        case .mother: return cats + (mother == nil ? catSize * 0.4 : catSize * 1.45)
        case .dango: return cats + catSize * 0.95
        case .liquid, .queue: return cats + catSize * 0.35
        }
    }

    private var bottomInset: CGFloat {
        switch rule {
        case .mother: return mother == nil ? catSize * 0.25 : catSize * 0.1
        case .dango: return catSize * 0.75
        case .liquid, .queue: return catSize * 0.18
        }
    }

    private var highlight: Color { Color(hex: 0xE0A030) }

    @ViewBuilder private var vessel: some View {
        switch rule {
        case .liquid:
            // 土鍋（底の丸い深い器）。縁と持ち手を付ける。
            UnevenRoundedRectangle(topLeadingRadius: catSize * 0.2, bottomLeadingRadius: catSize * 0.7,
                                   bottomTrailingRadius: catSize * 0.7, topTrailingRadius: catSize * 0.2, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xF6E7D2), Color(hex: 0xE9CFAE)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    UnevenRoundedRectangle(topLeadingRadius: catSize * 0.2, bottomLeadingRadius: catSize * 0.7,
                                           bottomTrailingRadius: catSize * 0.7, topTrailingRadius: catSize * 0.2, style: .continuous)
                        .strokeBorder(isSelected ? highlight : Color(hex: 0x8C5A3C), lineWidth: isSelected ? 4 : 3)
                )
                .overlay(alignment: .top) {
                    HStack {
                        Capsule().fill(Color(hex: 0x8C5A3C)).frame(width: catSize * 0.28, height: catSize * 0.14)
                        Spacer()
                        Capsule().fill(Color(hex: 0x8C5A3C)).frame(width: catSize * 0.28, height: catSize * 0.14)
                    }
                    .offset(y: catSize * 0.1)
                    .padding(.horizontal, -catSize * 0.12)
                }
                .frame(width: catSize * 1.22, height: vesselHeight)
        case .mother:
            if mother != nil {
                // かごの寝床。
                RoundedRectangle(cornerRadius: catSize * 0.35, style: .continuous)
                    .fill(Color(hex: 0xF3DDB8))
                    .overlay(
                        RoundedRectangle(cornerRadius: catSize * 0.35, style: .continuous)
                            .strokeBorder(isSelected ? highlight : Color(hex: 0xB9834A),
                                          style: StrokeStyle(lineWidth: isSelected ? 4 : 3, dash: isSelected ? [] : [5, 3]))
                    )
                    .frame(width: catSize * 1.5, height: vesselHeight)
            } else {
                // 空き座布団（紫の四角い座布団。上に子猫を重ねられる）。
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: catSize * 0.15, style: .continuous)
                        .fill(Color(hex: 0x8C7BE0))
                        .overlay(
                            RoundedRectangle(cornerRadius: catSize * 0.15, style: .continuous)
                                .strokeBorder(isSelected ? highlight : Color(hex: 0x5E4FB0), lineWidth: isSelected ? 4 : 2)
                        )
                        .frame(width: catSize * 1.3, height: catSize * 0.32)
                }
                .frame(width: catSize * 1.3, height: vesselHeight)
                .background(
                    RoundedRectangle(cornerRadius: catSize * 0.2, style: .continuous)
                        .fill(isSelected ? highlight.opacity(0.18) : Color.white.opacity(0.25))
                )
            }
        case .dango:
            // こたつ（天板と、格子柄の掛け布団）。猫はこたつの上に積み重なる。
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: catSize * 0.06).fill(Color(hex: 0x8C5A3C))
                    .frame(width: catSize * 1.45, height: catSize * 0.12)
                CatSortKotatsuQuilt()
                    .frame(width: catSize * 1.6, height: catSize * 0.6)
            }
            .frame(width: catSize * 1.6, height: vesselHeight)
            .background(
                RoundedRectangle(cornerRadius: catSize * 0.25, style: .continuous)
                    .fill(isSelected ? highlight.opacity(0.25) : (isComplete ? Color(hex: 0xFFD9A8).opacity(0.55) : Color.white.opacity(0.35)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: catSize * 0.25, style: .continuous)
                    .strokeBorder(isSelected ? highlight : Color.clear, lineWidth: 3)
            )
        case .queue:
            EmptyView()
        }
    }

    /// そろった器の印（こたつは「すやすや」と固定の鍵、ほかは丸に✓）。
    @ViewBuilder private var badge: some View {
        if isComplete && !(rule == .mother && mother == nil) {
            HStack(spacing: 2) {
                Image(systemName: rule == .dango ? "moon.zzz.fill" : (rule == .mother ? "heart.fill" : "checkmark.circle.fill"))
                if rule == .dango { Image(systemName: "lock.fill") }
            }
            .scaledFont(12, weight: .bold)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(0.85)))
            .offset(y: -catSize * 0.2)
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
        }
    }
}

/// こたつの掛け布団（赤地に格子）。
struct CatSortKotatsuQuilt: View {
    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let quilt = Path(roundedRect: rect, cornerRadius: size.height * 0.25)
            context.fill(quilt, with: .color(Color(hex: 0xD9533F)))
            context.drawLayer { layer in
                layer.clip(to: quilt)
                let line = Color(hex: 0xF6C343).opacity(0.8)
                for x in stride(from: size.width * 0.2, to: size.width, by: size.width * 0.2) {
                    layer.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) },
                                 with: .color(line), lineWidth: 1.5)
                }
                layer.stroke(Path { $0.move(to: CGPoint(x: 0, y: size.height / 2)); $0.addLine(to: CGPoint(x: size.width, y: size.height / 2)) },
                             with: .color(line), lineWidth: 1.5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 行列の先頭の餌皿。ごはん中は山盛り。
struct CatSortDish: View {
    let isFeeding: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            if isFeeding {
                // 山盛りのカリカリ。
                Ellipse().fill(Color(hex: 0xB8743A))
                    .frame(maxWidth: .infinity).frame(height: 18)
                    .padding(.horizontal, 6)
                    .offset(y: -12)
                    .transition(.scale.combined(with: .opacity))
            }
            UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 14, bottomTrailingRadius: 14, topTrailingRadius: 4)
                .fill(Color(hex: 0x3F8FD6))
                .frame(height: 20)
                .overlay(alignment: .center) {
                    Image(systemName: "fish.fill")
                        .scaledFont(10, weight: .bold)
                        .foregroundStyle(.white)
                }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 6)
        .accessibilityHidden(true)
    }
}

/// 列がそろったときに出てくる、ごはんをあげるおじさん。
struct CatSortOjisanFeeds: View {
    var body: some View {
        HStack(spacing: 6) {
            Text(tr("ごはんだよ〜"))
                .scaledFont(13, weight: .heavy, design: .rounded)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(Color.white))
            OjisanPixel.faceImage(.smile)
                .frame(width: 36, height: 34)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 盤の背景。こたつは冬らしく（雪の降る青い窓の外）、ほかは部屋の色。
struct CatSortBackdrop: View {
    let rule: CatSortRule

    var body: some View {
        switch rule {
        case .liquid:
            LinearGradient(colors: [Color(hex: 0xFFF6E6), Color(hex: 0xF5E2C4)], startPoint: .top, endPoint: .bottom)
        case .queue:
            LinearGradient(colors: [Color(hex: 0xFBEFD9), Color(hex: 0xE9D2AE)], startPoint: .top, endPoint: .bottom)
        case .mother:
            LinearGradient(colors: [Color(hex: 0xFFF0F2), Color(hex: 0xF6DDE3)], startPoint: .top, endPoint: .bottom)
        case .dango:
            ZStack {
                LinearGradient(colors: [Color(hex: 0xCFE4F7), Color(hex: 0xEEF5FB)], startPoint: .top, endPoint: .bottom)
                GeometryReader { geo in
                    ForEach(0..<14, id: \.self) { index in
                        // 決まった位置に雪の結晶を散らす（乱数は使わない）。
                        let x = CGFloat((index * 37) % 100) / 100
                        let y = CGFloat((index * 61 + 13) % 100) / 100
                        Image(systemName: "snowflake")
                            .scaledFont(CGFloat(10 + (index % 3) * 4), weight: .bold)
                            .foregroundStyle(Color.white.opacity(0.85))
                            .position(x: geo.size.width * x, y: geo.size.height * y)
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }
}
