import Testing
import CoreGraphics
@testable import GameFifteen

/// 低い画面（iPhone SE・中身 約 603pt）だけ段を詰める（#3630）。
@Suite("15パズルの段の詰め方")
struct FifteenLayoutMetricsTests {
    @Test("SE（603pt）は詰める")
    func compactOnSE() {
        let m = FifteenLayoutMetrics(height: 603)
        #expect(m.spacing == 8)
        #expect(m.verticalPadding == 8)
    }

    @Test("13 mini（687pt）以上は今のまま")
    func regularOnTallerScreens() {
        for height: CGFloat in [687, 715, 800] {
            let m = FifteenLayoutMetrics(height: height)
            #expect(m.spacing == 14)
            #expect(m.verticalPadding == 16)
        }
    }

    @Test("境目は SE より上・13 mini より下")
    func thresholdBetweenSEAndMini() {
        #expect(603 < FifteenLayoutMetrics.compactHeightThreshold)
        #expect(FifteenLayoutMetrics.compactHeightThreshold < 687)
    }
}
