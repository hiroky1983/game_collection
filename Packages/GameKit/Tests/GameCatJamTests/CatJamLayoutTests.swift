import SwiftUI
import Testing
import GameKitTestSupport
@testable import GameCatJam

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

    /// SE・英語で紹介文が「Undo」に重なった（#3612・#3618）。盤の下限が高いと並べきれない。
    /// 下限を文字サイズの段で切り替えると 1 段下が漏れた（#3618）ので、段によらず低い値にする。
    /// macOS のテストでは文字が拡大されないので、重ならないことはシミュレータの撮影で確かめる。
    @Test("盤の高さの下限は文字サイズによらず低くしておく（#3612・#3618）")
    func boardMinimumHeightStaysSmall() throws {
        let limit: CGFloat = 170
        #expect(CatJamBoardView.minimumHeight <= limit)
        let code = SourceScan.strippingComments(try SourceScan.packageSource("Sources/GameCatJam/CatJamBoardView.swift"))
        #expect(code.contains(".frame(minHeight: Self.minimumHeight)"))
        #expect(!code.contains("dynamicTypeSize"), "盤の下限を文字サイズの段で切り替えると段の取りこぼしが出る")
    }

    /// 特大のときは初回ヒント（紹介文と同じ内容の 1 行）を出さず、高さを紹介文に回す。
    @Test("特大の文字では初回ヒントを出さない（#3612）")
    func hintHiddenForLargeText() throws {
        let code = SourceScan.strippingComments(try SourceScan.packageSource("Sources/GameCatJam/CatJamView.swift"))
        #expect(code.contains("if dynamicTypeSize < .xxxLarge {\n                HowToPlayHint(.catJam"))
    }
}
