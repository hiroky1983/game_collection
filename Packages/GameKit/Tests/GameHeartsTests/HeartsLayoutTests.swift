import Testing
import CoreGraphics
import Core
@testable import GameHearts
import GameKitTestSupport

/// レイアウトパターン A（全画面・#2531）の寸法。会長 QA（2026-10-23）「ハーツも全画面、卓 UI に」。
@Suite("ハーツのレイアウトパターン A")
struct HeartsLayoutTests {
    private static let seContentHeight = FullScreenGameLayoutMetrics.contentHeight(
        screenHeight: 667, safeAreaTop: 20, safeAreaBottom: 0)

    @Test("手札の札は列幅 − 4pt まで大きくなり、タップ判定は列いっぱい（SE で 44pt 以上）")
    func cardsFillTheColumn() {
        for width: CGFloat in [375, 402, 440] {
            let m = HeartsLayoutA.metrics(screenWidth: width)
            #expect(abs(m.handCard.width - (HeartsLayoutA.columnWidth(screenWidth: width) - HeartsLayoutA.handGap)) < 0.01)
        }
        #expect(HeartsHandLayout.tapWidth(screenWidth: 375) >= HeartsHandLayout.minimumTapTarget)
        #expect(HeartsLayoutA.cardScale(screenWidth: 1024, elementScale: 1.3) <= HeartsLayoutA.maxCardScale * 1.3)
    }

    @Test("初回のミニガイドが出ていても SE の高さに収まる（場は下限の大きさ）")
    func fitsOnSE() {
        #expect(HeartsLayoutA.estimatedMinimumHeight(screenWidth: 375) <= Self.seContentHeight)
    }

    @Test("場の札は手札と同じ大きさまでで、高さが足りなければ縮める（下限あり）")
    func trickCardFitsHeight() {
        let hand = HeartsLayoutA.metrics(screenWidth: 402).handCard
        #expect(HeartsLayoutA.trickCard(hand: hand, height: 1000) == hand)
        let tight = HeartsLayoutA.trickCard(hand: hand, height: 130)
        #expect(tight.height * HeartsLayoutA.trickHeightRatio <= 130.5)
        #expect(HeartsLayoutA.trickCard(hand: hand, height: 10).height >= HeartsLayoutA.minTrickCardHeight - 0.01)
    }

    @Test("中央の表示に使える空きは、左右の枠と上下の枠の内側に収まる")
    func heartsChipSpaceStaysBetweenSlots() {
        let hand = HeartsLayoutA.metrics(screenWidth: 375).handCard
        for height: CGFloat in [10, 130, 1000] {
            let card = HeartsLayoutA.trickCard(hand: hand, height: height)
            let space = HeartsLayoutA.heartsChipSpace(card: card)
            // 左右の枠の内側の端は中心から (ずらし量 − 0.5) × 札の幅、上下は (ずらし量 − 0.5) × 札の高さ。
            let sideEdge: CGFloat = card.width * (HeartsLayoutA.trickHorizontalOffset - 0.5)
            let verticalEdge: CGFloat = card.height * (HeartsLayoutA.trickVerticalOffset - 0.5)
            #expect(space.width / 2 < sideEdge)
            #expect(space.height / 2 <= verticalEdge + 0.01)
            // 下限の札でも、横 1 行の文字が入る高さがある。
            #expect(space.height >= 18)
        }
    }

    @Test("中央の表示は、SE の大きさの札では 1 行、幅 390pt 以上の iPhone の手札大の札では 2 段")
    func heartsChipStacksOnlyWhenRoomy() {
        let se = HeartsLayoutA.metrics(screenWidth: 375).handCard
        #expect(!HeartsLayoutA.canStackHeartsChip(card: se))
        #expect(!HeartsLayoutA.canStackHeartsChip(card: HeartsLayoutA.trickCard(hand: se, height: 10)))
        for width: CGFloat in [390, 393, 402, 440] {
            #expect(HeartsLayoutA.canStackHeartsChip(card: HeartsLayoutA.metrics(screenWidth: width).handCard))
        }
    }

    @Test("CPU の席は大富豪・いろリレーと同じ共通部品（OpponentSeat）。出せない札はフェルト用の沈め方")
    func seatsUseSharedParts() throws {
        let code = SourceScan.strippingComments(try SourceScan.packageSource("Sources/GameHearts/HeartsView.swift"))
        #expect(code.contains("OpponentSeat(") && code.contains("OpponentCardFan("))
        #expect(code.contains(".tableDimmed(isDimmed"))
        #expect(!code.contains(".padding(Theme.pad)"), "A の左右の余白（8pt）ではなく 16pt のまま")
    }
}
