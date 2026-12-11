import Foundation
import SwiftUI
import Testing
import GameKitTestSupport
@testable import Core

/// 開始前の設定シートが Core の共通枠（`GameSetupSheet`）から組まれていること（#527）。
///
/// タイル・節・シートの高さを各ゲームが持ち直すと、#220（濃い面の文字色）や
/// #189（文字を拡大したときのシートの高さ）のような**全ゲームに効く直しが片方だけに当たる**。
/// 実際そうなっていたため、この Suite は「戻っていないこと」をソースの形で固定する。
@Suite("設定シートの共通枠（#527）")
struct GameSetupSheetSourceTests {

    /// 共通枠に載せ替えたゲーム。ここから外すときは、なぜ共通枠に載らないのかを
    /// そのゲームのシートにコメントで書くこと（花札・ソリティアが `Form` で別仕立てなのが実例）。
    private static let migrated = [
        "GameChess/ChessView.swift",
        "GameConcentration/ConcentrationView.swift",
        "GameGo/GoView.swift",
        "GameGomoku/GomokuView.swift",
        "GameMinesweeper/MinesweeperView.swift",
        "GameOthello/OthelloView.swift",
        "GameShogi/ShogiView.swift",
        "GameSudoku/SudokuView.swift",
    ]

    @Test("設定シートを出すゲームは共通枠から組んでいる")
    func migratedGamesUseSharedFrame() throws {
        for path in Self.migrated {
            let source = try Self.read(path)
            #expect(source.contains("GameSetupSheet("), "\(path) が共通枠を使っていない")
            #expect(source.contains("GameSetupChooser(") || source.contains("SetupStepSelector(")
                    || source.contains("CPUStrengthPicker("), "\(path) が共通の選択部品を使っていない")
        }
    }

    /// 開始シートを出す全 21 本（#1415。麻雀ソリティアは 2026-09-28、おじさんの荷物運びパズルは #1920、明かり消しパズルは #1883 で追加）。種別は対戦か一人用かで、題名と開始文言はここから決まる。
    private static let allSheets: [(path: String, kind: String)] = [
        ("GameChess/ChessView.swift", ".versus"),
        ("GameShogi/ShogiView.swift", ".versus"),
        ("GameGo/GoView.swift", ".versus"),
        ("GameOthello/OthelloView.swift", ".versus"),
        ("GameGomoku/GomokuView.swift", ".versus"),
        ("GameBackgammon/BackgammonView.swift", ".versus"),
        ("GameMancala/MancalaView.swift", ".versus"),
        ("GameYonmoku/YonmokuView.swift", ".versus"),
        ("GameLudo/LudoView.swift", ".versus"),
        ("GameConcentration/ConcentrationView.swift", ".versus"),
        ("GameSpeed/SpeedView.swift", ".versus"),
        ("GameOldMaid/OldMaidView.swift", ".versus"),
        ("GameHanafuda/HanafudaSheets.swift", ".versus"),
        ("GameShiritori/ShiritoriView.swift", ".versus"),
        ("GameMinesweeper/MinesweeperView.swift", ".solo"),
        ("GameSudoku/SudokuView.swift", ".solo"),
        ("GameAnzan/AnzanView.swift", ".solo"),
        ("GameAkariKeshi/AkariKeshiView.swift", ".solo"),
        ("GameCatPuzzle/CatPuzzleNewGameSheet.swift", ".solo"),
        ("GameSpider/SpiderView.swift", ".solo"),
        ("GameRunner/RunnerStartSheet.swift", ".solo"),
        ("GameMahjong/MahjongStartSheet.swift", ".versus"),
        ("GamePoker/PokerSheets.swift", ".versus"),
        ("GameSolitaire/SolitaireSetupSheet.swift", ".solo"),
        ("GameMahjongSolitaire/MahjongSolitaireSetupSheet.swift", ".solo"),
        ("GameOjisanPuzzle/OjisanPuzzleSetupSheet.swift", ".solo"),
        ("GameHearts/HeartsView.swift", ".versus"),
        ("GameDaifugo/DaifugoView.swift", ".versus"),
        ("GameColorRelay/ColorRelayView.swift", ".versus"),
    ]

    /// 題名・開始文言・並べ方を各ゲームが引数で持ち直さないこと（#1415）。
    /// 引数に戻すと、また「新規対局」「はじめる」「配る」がゲームごとにばらばらになる。
    @Test("全ゲームの開始シートが種別だけで題名・開始文言・並べ方を決めている")
    func everySheetDecidesFrameByKind() throws {
        for (path, kind) in Self.allSheets {
            let source = try Self.read(path)
            let range = try #require(source.range(of: "GameSetupSheet("), "\(path) に GameSetupSheet( が無い")
            let call = String(source[range.upperBound...].prefix(240))
            #expect(call.contains("kind: \(kind)"), "\(path) の種別が \(kind) でない")
            for banned in ["title:", "startTitle:", "layout:"] {
                let head = call.prefix { $0 != "{" }
                #expect(!head.contains(banned), "\(path) が \(banned) を引数で渡している")
            }
        }
    }

    /// 走査が今ある開始シートの一部を取りこぼしていないこと（新しいゲームの追加で黙って対象外にならない）。
    @Test("GameSetupSheet を使うファイルは全て allSheets に載っている")
    func allSheetsIsExhaustive() throws {
        let sources = Self.sourcesDirectory
        let users = try FileManager.default.subpathsOfDirectory(atPath: sources.path)
            .filter { $0.hasSuffix(".swift") && !$0.hasPrefix("Core/") }
            .filter {
                try String(contentsOf: sources.appendingPathComponent($0), encoding: .utf8)
                    .contains("GameSetupSheet(")
            }
        #expect(Set(users) == Set(Self.allSheets.map(\.path)), "開始シートを持つゲームの一覧がずれている: \(users.sorted())")
    }

    /// 共通枠の形そのもの（large 固定・開始ボタンをスクロールの外の下端に固定）が崩れていないこと。
    /// 各ゲームの呼び出しを見る走査では、枠の中身を変えても気づけない。
    @Test("共通枠は large 固定で、開始ボタンを下端に固定している")
    func frameIsLargeWithPinnedStart() throws {
        let source = try Self.read("Core/GameSetupSheet.swift")
        #expect(source.contains(".presentationDetents([.large])"), "シートが large 固定でない")
        #expect(!source.contains("presentationDetents([.medium"), "medium から開く並べ方が戻っている")
        #expect(source.contains(".safeAreaInset(edge: .bottom)"), "開始ボタンが下端に固定されていない")
        #expect(source.contains("tr(\"終了して%@\", kind.startTitle)"), "進行を捨てるシートの確認文言が無い")
    }

    /// 開始シートから遊び方を別画面で開く形（#2128 の「◯◯の遊び方を見る」）は会長指示 2026-10-12 で廃止。
    /// 遊び方は開始シートの中に直接並べる（おじさんの荷物運びパズル）。共通枠に遷移の口を戻さない。
    @Test("共通枠は開始シートから遊び方を別画面で開かない")
    func noHowToPlayTransitionFromSetup() throws {
        let source = try Self.read("Core/GameSetupSheet.swift")
        #expect(!source.contains("HowToPlaySheet("), "開始シートから遊び方シートへ遷移する形が戻っている")
        #expect(!source.contains(".sheet("), "開始シートの上に別のシートを重ねている")
    }

    @Test("種別ごとの題名と開始文言（#1011 決裁）")
    func kindWording() {
        #expect(GameSetupKind.versus.title == "新規対局")
        #expect(GameSetupKind.versus.startTitle == "対局開始")
        #expect(GameSetupKind.solo.title == "新規ゲーム")
        #expect(GameSetupKind.solo.startTitle == "スタート")
    }

    /// タイルの塗り分け（選択中だけ差し色・非選択は `Theme.surface`）が Core の外に再実装されていないこと。
    ///
    /// 走査は Sources 一式に掛ける。ファイルを分割しても対象から外れないようにするため、
    /// 特定のファイル名を読み口にしない（#527 以前の走査テストはそれで空振りしていた）。
    @Test("選択タイルをゲーム側で再実装していない")
    func noReimplementedChooserOutsideCore() throws {
        let sources = Self.sourcesDirectory
        let files = try FileManager.default
            .subpathsOfDirectory(atPath: sources.path)
            .filter { $0.hasSuffix(".swift") }
            // Core は共通のタイルそのものの実装なので対象外。
            .filter { !$0.hasPrefix("Core/") }

        #expect(files.count > 20, "走査対象が見つからない（パスの導出が壊れている可能性）")

        var offenders: [String] = []
        for file in files {
            let text = try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8)
            for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.hasPrefix("//") else { continue }
                if trimmed.contains("selected ? accent : Theme.surface") {
                    offenders.append("\(file):\(index + 1) \(trimmed)")
                }
            }
        }

        #expect(
            offenders.isEmpty,
            """
            選択タイルの塗り分けがゲーム側に再実装されています。\
            Core の GameSetupChooser を使ってください:
            \(offenders.joined(separator: "\n"))
            """
        )
    }

    /// 標準のタイル寸法。**8ゲームの見た目がこの1組の値で決まる**ので、うっかり触ると
    /// 全ゲームが一斉に変わる。値を変えるときは、変えてよいと判断した根拠を PR に書くこと。
    @Test("標準のタイル寸法は 見出し22・副題12・上下余白16・縮小なし")
    @MainActor
    func standardMetricsAreUnchanged() {
        let metrics = GameSetupChooser.Metrics.standard
        if case .title(let size) = metrics.title {
            #expect(size == 22)
        } else {
            Issue.record("標準は見出し書体（themeTitle）で組む")
        }
        #expect(metrics.subtitleSize == 12)
        #expect(metrics.verticalPadding == 16)
        #expect(metrics.titleMinimumScale == nil, "標準では題名を縮めない（折り返す）")
        #expect(metrics.subtitleMinimumScale == nil, "標準では副題を縮めない（折り返す）")
    }

    // MARK: - ヘルパー

    private static var sourcesDirectory: URL {
        SourceScan.packageRoot.appendingPathComponent("Sources")
    }

    private static func read(_ path: String) throws -> String {
        try String(contentsOf: sourcesDirectory.appendingPathComponent(path), encoding: .utf8)
    }
}

// MARK: - CPU の強さ 5 段階（#1174）

/// CPU と 1 対 1 で戦う 4 ゲームの「CPUの強さ」が、**同じ部品・同じ寸法**で組まれていること。
///
/// 同じ役割の UI は寸法だけでなく部品まで同じにする（拡大トグル #641 と同じ約束）。
/// ここを各ゲームが持ち直すと、段を足すたびに 1 本だけ古い並びが残る。
@Suite("CPUの強さの選択 UI（#1174）")
struct CPUStrengthPickerSourceTests {

    /// `CPUStrength` を使う 4 本。囲碁・神経衰弱・花札は別の段階の型（`GoLevel` など）を
    /// 持つので対象外。
    private static let games = [
        "GameChess/ChessView.swift",
        "GameGomoku/GomokuView.swift",
        "GameOthello/OthelloView.swift",
        "GameShogi/ShogiView.swift",
    ]

    @Test("4ゲームとも共通のピッカーで組んでいる")
    func everyCPUGameUsesTheSharedPicker() throws {
        for path in Self.games {
            let source = try String(
                contentsOf: SourceScan.packageRoot
                    .appendingPathComponent("Sources").appendingPathComponent(path),
                encoding: .utf8)
            // 多言語化（#2169）後は `tr(...)` で引く形。まだ変換していないゲームがあっても通るよう両方を許す。
            #expect(source.contains(#"GameSetupSection(tr("CPUの強さ"))"#)
                        || source.contains(#"GameSetupSection("CPUの強さ")"#), "\(path) に強さの節が無い")
            #expect(source.contains("CPUStrengthPicker(level: $level"),
                    "\(path) が共通のピッカーを使っていない")
            // 「ガチ」は v1.1.6 で一旦見送ったので、その説明（「とことん読む」）は書かれていない。
            #expect(!source.contains("とことん読む"), "\(path) に見送ったはずのガチの説明が残っている")
            // 段の呼び名はピッカー側（`CPUStrength.label`）が持つ。各ゲームに書き写さない。
            for label in CPUStrength.labels {
                #expect(!source.contains("title: \"\(label)\""),
                        "\(path) が段の呼び名を書き写している（\(label)）")
            }
        }
    }

    /// 段を選び直してもシートの高さが変わらないこと（説明は常に 1 行）。
    /// 伸び縮みすると、選んだ拍子に「対局開始」が動く。
    @Test("段を選び直しても高さが変わらない")
    @MainActor
    func heightIsStableAcrossSelections() {
        let details = ["1手先だけ読む", "2手先まで読む", "3手先まで読む", "定跡＋深読み"]
        var heights: [Int] = []
        for strength in CPUStrength.allCases {
            var level = strength.rawValue
            let picker = CPUStrengthPicker(
                level: Binding(get: { level }, set: { level = $0 }), details: details
            )
            let renderer = ImageRenderer(content: picker.frame(width: 343))
            renderer.scale = 1
            heights.append(renderer.cgImage?.height ?? 0)
        }
        #expect(heights.allSatisfy { $0 > 0 }, "ピッカーが描かれていない")
        #expect(Set(heights).count == 1, "段によって高さが違う: \(heights)")
    }
}
