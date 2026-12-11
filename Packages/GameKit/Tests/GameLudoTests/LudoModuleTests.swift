import Testing
import SwiftUI
import Core
import CoreEngine
@testable import GameLudo
import CoreTestSupport
import GameKitTestSupport

@Suite("ルドーのモジュール")
@MainActor
struct LudoModuleTests {
    @Test("登録口の ID と Model の gameID・遊び方ガイドは同じ")
    func idsMatch() {
        #expect(LudoModule().id == "ludo")
        #expect(LudoModule().id == LudoModel.gameID)
        #expect(HowToPlayGuide.ludo.gameID == LudoModule().id)
        #expect(HowToPlayGuide.all.contains(.ludo))
        // 勝敗しか残らないので順位表は持たない（バックギャモン・マンカラと同じ）。
        #expect(GameCenterLeaderboard.score(
            gameID: LudoModule().id, outcome: .win, score: GameScore(metric: .winLoss)
        ) == nil)
    }

    @Test("表示名は一般名の「ルドー」。他社のアプリ名・商標マーク・お金の語を含めない（Issue #3376）")
    func displayName() {
        let module = LudoModule()
        #expect(module.title == "ルドー")
        #expect(GameLudo.tr("ルドー", language: .english) == "Ludo")
        #expect(!module.description.isEmpty)
        let guide = HowToPlayGuide.ludo
        let texts = [module.title, module.description, guide.title, guide.hint] + guide.lines
            + guide.items.map(\.text) + guide.notes
        for banned in ["®", "™", "公式", "ライセンス", "King", "キング", "Star", "賭け", "コイン", "チップ"] {
            #expect(texts.allSatisfy { !$0.contains(banned) }, "「\(banned)」を含む文言がある")
        }
    }

    @Test("中断データがあるあいだだけ「続きから」になる")
    func resumableSnapshot() {
        let store = MemorySnapshotStore()
        let services = GameServices(snapshots: store, ads: NoopAdService())
        let module = LudoModule()
        #expect(!module.hasResumableSnapshot(in: store))
        let model = LudoModel(services: services, cpuDelay: .zero, seed: 5)
        model.rollForTesting(6)
        #expect(!module.hasResumableSnapshot(in: store), "振っただけの局は保存しない（#240）")
        model.tap(piece: 0)
        #expect(module.hasResumableSnapshot(in: store), "駒を動かしたら保存する")
        model.resign()
        #expect(!module.hasResumableSnapshot(in: store), "決着したら消す")
    }

    @Test("遊び方は図入りで、項目ごとに図が 1 つずつある（#2044）")
    func illustratedGuide() {
        let guide = HowToPlayGuide.ludo
        #expect(!guide.items.isEmpty)
        #expect((1...3).contains(guide.lines.count))
        #expect(LudoHowToFigures.items.count == guide.items.count)
        let illustrated = guide.illustrated(LudoHowToFigures.items)
        #expect(illustrated.items.allSatisfy { $0.figure != nil })
        #expect(illustrated.items.map(\.text) == guide.items.map(\.text))
        #expect(guide.notes.contains { $0.contains("6 が 3 回続いたら") }, "決めた細則（6 の 3 連続）を遊び方に書く")
    }

    @Test("画面は共通の枠・操作エリア・図入りの「？」を使い、素のアニメーションを書いていない")
    func viewUsesSharedParts() throws {
        let source = try SourceScan.moduleSources("GameLudo")
        let code = SourceScan.strippingComments(source)
        #expect(code.components(separatedBy: ".gameChrome(title:").count - 1 == 1)
        #expect(code.contains("GameControlArea("))
        #expect(code.contains("BannerSlot("))
        #expect(code.contains("HowToPlayHint(.ludo"))
        #expect(code.contains(".howToPlay(HowToPlayGuide.ludo.illustrated(LudoHowToFigures.items)"))
        #expect(code.contains("boardResignConfirmation("), "投了は共通の確認ダイアログ")
        #expect(!code.contains("showRewardedAd("), "広告は出さない（待った・ヒントを持たない）")
        #expect(!code.contains("withAnimation("), "アニメーションは gameAnimation 経由（Reduce Motion 追従・#210）")
        #expect(!code.contains(".animation("), "アニメーションは gameAnimation 経由（Reduce Motion 追従・#210）")
        #expect(!code.contains("repeatForever"), "点滅・脈動は使わない（印は静止）")
        #expect(!code.contains("Image(\""), "盤・駒・サイコロはコードで描く。絵は共有の猫（CoreCatArt）だけ")
        #expect(code.contains("CatArt.image("), "案内役は会長の猫の既存の絵（CoreCatArt）を使い、猫をコードで描かない")
        #expect(code.contains("reduceMotion"), "転がる・進む演出は Reduce Motion で止める")
        #expect(code.contains(".task(id: PausableTurn(key: model.aiTurnKey"), "CPU は aiTurnKey で起動する（#140）")
        #expect(code.contains("gameDidStart(") && code.contains("gameDidRestart(") && code.contains("gameDidProgress(")
                && code.contains("gameDidFinish("), "解析は 1 ゲーム 1 組 + 進行の 3 点で接続する")
        #expect(code.contains("CPUStrength.analyticsLevel(forLevel:"), "選んだ強さを game_start に載せる（#500）")
        #expect(code.contains("BoardGameResultCard(") && code.contains("record: model.recordResult"), "決着のカードに記録を出す（#3059）")
    }

    @Test("撮影用の経路は Release に残っていない")
    func debugScenarioIsDebugOnly() throws {
        let source = try SourceScan.packageSource("Sources/GameLudo/LudoModel.swift")
        #expect(source.contains("func applyDebugScenario("))
        var depth = 0
        var releaseLines: [String] = []
        for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#if DEBUG") { depth += 1; continue }
            if trimmed.hasPrefix("#endif") { depth = max(0, depth - 1); continue }
            if depth == 0, !trimmed.hasPrefix("//") { releaseLines.append(String(line)) }
        }
        let release = releaseLines.joined(separator: "\n")
        #expect(!release.contains("applyDebugScenario") && !release.contains("configureForTesting")
                && !release.contains("rollForTesting"))
        #expect(release.contains("public func newGame("), "走査そのものが機能している")
    }

    @Test("開始シートの説明は CPU の段階数と同じ 4 つ")
    func strengthDetails() throws {
        let source = try SourceScan.packageSource("Sources/GameLudo/LudoView.swift")
        let start = try #require(source.range(of: "CPUStrengthPicker(level: $level, details: ["))
        let rest = source[start.upperBound...]
        let end = try #require(rest.range(of: "])"))
        let entries = rest[..<end.lowerBound].split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        #expect(entries.count == CPUStrength.allCases.count)
    }

    @Test("撮影用の局面は盤が壊れておらず、狙った手が指せる")
    func debugScenarios() {
        let model = LudoModel(services: nil, cpuDelay: .zero, seed: 1)
        model.applyDebugScenario("midgame")
        #expect(LudoRules.isConsistent(model.board))
        #expect(model.phase == .move && model.die == 4)
        #expect(model.legalMoves.contains { !$0.captures.isEmpty }, "取れる手がある")
        model.applyDebugScenario("endgame")
        #expect(LudoRules.isConsistent(model.board) && !model.gameOver)
    }
}

@Suite("ルドー: 読み上げ文")
struct LudoAccessibilityTests {
    @Test("駒の居場所と動かせるか")
    func pieceLabels() {
        #expect(LudoAccessibility.pieceLabel(piece: 0, progress: -1, isMovable: true) == "駒 1、陣地、動かせます")
        #expect(LudoAccessibility.pieceLabel(piece: 1, progress: 12, isMovable: false) == "駒 2、スタートから 12 マス")
        #expect(LudoAccessibility.pieceLabel(piece: 2, progress: 53, isMovable: false) == "駒 3、ゴール前の直線 3 マス目")
        #expect(LudoAccessibility.pieceLabel(piece: 3, progress: 56, isMovable: false) == "駒 4、ゴール")
    }

    @Test("CPU の手番の締めの読み上げ")
    func cpuAnnouncements() {
        let enter = LudoMove(seat: .green, piece: 0, from: -1, to: 0)
        #expect(LudoAccessibility.cpuAnnouncement(event: .moved(enter)) == "緑が駒を出しました")
        let capture = LudoMove(seat: .blue, piece: 0, from: 3, to: 7, captures: [LudoPieceRef(seat: .red, piece: 1)])
        #expect(LudoAccessibility.cpuAnnouncement(event: .moved(capture)) == "青が 4 マス進めました。1 個を陣地へ戻しました")
        #expect(LudoAccessibility.cpuAnnouncement(event: .noMove(seat: .yellow, die: 2)) == "黄は 2 で動かせません")
        #expect(LudoAccessibility.cpuAnnouncement(event: nil) == nil)
    }
}

/// 英語の表示（多言語 #2169）。`swift test` は日本語で動くので、英語は `language: .english` を明示して引く。
@Suite("ルドー: 英語の文言")
struct LudoLocalizationTests {
    @Test("表示名・色・状況の文に英語の訳がある")
    func englishTerms() {
        #expect(GameLudo.tr("ルドー", language: .english) == "Ludo")
        #expect(GameLudo.tr("赤", language: .english) == "Red")
        #expect(GameLudo.tr("振る", language: .english) == "Roll")
        #expect(GameLudo.tr("%@（CPU）の番", "Green", language: .english) == "Green (CPU)'s turn")
        #expect(GameLudo.tr("光っている駒をタップして %lld マス進めよう", 4, language: .english) == "Tap a glowing piece to move it 4")
        #expect(HowToPlayGuide.ludo.title == "ルドーの遊び方")
    }
}
