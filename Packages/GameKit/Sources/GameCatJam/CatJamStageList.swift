import SwiftUI
import Core

/// ステージを選ぶシート。部屋ごとに面を並べ、盤の大きさと、クリアした面はいちばん速いタイムを出す。5 面とも最初から遊べる。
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
            Text(tr("クリアした面 %1$lld / %2$lld", model.clearedCount, CatJamStages.count))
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
        let spec = CatJamStages.stage(number)
        let best = model.bestSeconds(for: number)
        let isCurrent = number == model.stage
        // 床の色は明るい木目のままなので、ダークモードでも濃い字にする。
        let ink = Color(hex: 0x4A3424)
        return Button {
            onSelect(number)
        } label: {
            VStack(spacing: 1) {
                Text("\(number)")
                    .scaledFont(17, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(ink)
                    .monospacedDigit()
                Text(verbatim: spec.sizeText)
                    .scaledFont(10, weight: .bold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(ink.opacity(0.75))
                    .monospacedDigit()
                Text(verbatim: best.map(CatJamClock.text) ?? "—")
                    .scaledFont(10, weight: .bold, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(ink.opacity(best == nil ? 0.4 : 0.9))
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .fill(CatJamRoom(stage: number).floor.top)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .strokeBorder(isCurrent ? Color(hex: 0xF0A020) : Color.clear, lineWidth: 2.5)
            )
        }
        .buttonStyle(.pop)
        .accessibilityLabel(best.map { tr("ステージ %1$lld、%2$@、ベスト %3$@", number, spec.sizeText, CatJamClock.spoken($0)) }
            ?? tr("ステージ %1$lld、%2$@、まだクリアしていない", number, spec.sizeText))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
