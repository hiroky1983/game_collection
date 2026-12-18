import SwiftUI
import Core

/// ステージを選ぶシート。部屋ごとに面を並べ、クリアした面は★、まだ開いていない面は鍵。
struct CatJamStageList: View {
    let model: CatJamModel
    let onSelect: (Int) -> Void
    let onClose: () -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        summary
                        ForEach(CatJamRoom.allCases, id: \.self) { room in
                            section(room)
                        }
                    }
                    .padding()
                }
                .onAppear { proxy.scrollTo(model.stage, anchor: .center) }
            }
            .background(Theme.surface)
            .navigationTitle(tr("ステージを選ぶ"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("閉じる"), action: onClose)
                }
            }
        }
        .presentationDetents([.large])
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr("集めた★ %1$lld / %2$lld", model.totalStars, CatJamStages.count * 3))
                .scaledFont(17, weight: .heavy, design: .rounded, maxScale: 1.3)
                .foregroundStyle(Theme.ink)
            if model.hasProgressToLose {
                Text(tr("ほかの面を選ぶと、いまの面の途中は消えます"))
                    .scaledFont(13, weight: .semibold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.inkSubText)
            }
        }
    }

    private func section(_ room: CatJamRoom) -> some View {
        let numbers = CatJamStages.all.map(\.number).filter { CatJamRoom(stage: $0) == room }
        let locked = (numbers.first ?? 1) > model.unlockedStage
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(room.name)
                    .scaledFont(16, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.ink)
                Text(numbers.count == 1 ? "\(numbers.first ?? 0)" : tr("%1$lld〜%2$lld", numbers.first ?? 0, numbers.last ?? 0))
                    .scaledFont(13, weight: .bold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Theme.inkSubText)
                    .monospacedDigit()
                Spacer()
                if locked {
                    Image(systemName: "lock.fill").foregroundStyle(Theme.inkSubText)
                        .accessibilityLabel(tr("まだ開いていない部屋"))
                }
            }
            Text(room.intro.title)
                .scaledFont(12, weight: .semibold, design: .rounded, maxScale: 1.3)
                .foregroundStyle(Theme.inkSubText)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(numbers, id: \.self) { number in
                    tile(number).id(number)
                }
            }
        }
    }

    private func tile(_ number: Int) -> some View {
        let unlocked = number <= model.unlockedStage
        let stars = model.bestStars(for: number)
        let isCurrent = number == model.stage
        return Button {
            onSelect(number)
        } label: {
            VStack(spacing: 2) {
                if unlocked {
                    Text("\(number)")
                        .scaledFont(17, weight: .heavy, design: .rounded, maxScale: 1.3)
                        // 床の色は明るい木目のままなので、ダークモードでも濃い字にする。
                        .foregroundStyle(Color(hex: 0x4A3424))
                        .monospacedDigit()
                    HStack(spacing: 1) {
                        ForEach(0..<3, id: \.self) { index in
                            Image(systemName: index < stars ? "star.fill" : "star")
                                .scaledFont(8, weight: .bold, maxScale: 1.3)
                                .foregroundStyle(Color(hex: 0xE0A030).opacity(stars > 0 ? 1 : 0.4))
                        }
                    }
                } else {
                    Image(systemName: "lock.fill")
                        .scaledFont(15, weight: .bold, maxScale: 1.3)
                        .foregroundStyle(Theme.inkSubText.opacity(0.6))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .fill(unlocked ? CatJamRoom(stage: number).floor.top : Theme.fillMuted.opacity(0.25))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .strokeBorder(isCurrent ? Color(hex: 0xF0A020) : Color.clear, lineWidth: 2.5)
            )
        }
        .buttonStyle(.pop)
        .disabled(!unlocked)
        .accessibilityLabel(unlocked
            ? (stars > 0 ? tr("ステージ %1$lld、★%2$lld", number, stars) : tr("ステージ %lld、まだクリアしていない", number))
            : tr("ステージ %lld、まだ開いていない", number))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
