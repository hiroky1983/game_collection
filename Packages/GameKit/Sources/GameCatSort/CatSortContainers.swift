import SwiftUI
import Core

/// 縦に積む器の見た目（#3569）。ねこは液体 = 土鍋。中身（猫の列）は下に寄せて重ねる。
struct CatSortContainer<Content: View>: View {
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
                }
                .padding(.bottom, catSize * 0.18)
            }
            .overlay(alignment: .top) { badge }
        }
        .padding(.horizontal, 3)
    }

    private var vesselHeight: CGFloat {
        CGFloat(capacity) * catSize * 1.04 + catSize * 0.35
    }

    private var highlight: Color { Color(hex: 0xE0A030) }

    private var vessel: some View {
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
    }

    /// そろった器の印（丸に✓）。
    @ViewBuilder private var badge: some View {
        if isComplete {
            Image(systemName: "checkmark.circle.fill")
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

/// 盤の背景（部屋の色）。
struct CatSortBackdrop: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0xFFF6E6), Color(hex: 0xF5E2C4)], startPoint: .top, endPoint: .bottom)
    }
}
