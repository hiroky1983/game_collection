import Testing
import GameKitTestSupport

@Suite("ねこのおでかけの画面の組み立て")
struct CatJamLayoutTests {
    /// 英語 + 文字サイズ特大で、盤の下の部屋の紹介文が切れて操作の段に重なった（#3596）。
    /// 紹介文の行は盤より先に高さを取り、盤のほうを縮める。
    @Test("盤の下の一言は盤より先に高さを取る（#3596 の再発防止）")
    func messageLineTakesHeightBeforeBoard() throws {
        let code = SourceScan.strippingComments(try SourceScan.packageSource("Sources/GameCatJam/CatJamView.swift"))
        #expect(code.contains("messageLine\n                .layoutPriority(2)"),
                "盤の下の一言に、盤（優先度 1）より高い優先度が無い")
        #expect(code.contains(".layoutPriority(1)"), "盤が余った縦を取る優先度が無い")
        // 文字は切らずに全文を見せる（行数で絞らない）。
        #expect(code.contains(".fixedSize(horizontal: false, vertical: true)"))
        // 先に高さを取る行に伸びる部品を置くと、盤の高さを奪う。クリア後の空きは高さ固定。
        #expect(code.contains("Color.clear.frame(height: 48)"))
    }
}
