import Testing
import Foundation
import Core
import Game2048
import GameShogi
import GameGomoku
import GameMinesweeper
import GameOthello
import GamePoker
import GameConcentration
import GameBlackjack
import GameDaifugo
@testable import GameMahjongSolitaire
import GameMahjong
import GameSudoku
import GameGo
import GameSolitaire
import GameFreeCell
import GameRunner
import GameHanafuda
@testable import GameShiritori
@testable import GameFifteen
import GameFruits
import GameColorRelay
import GameAnzan
import GameAkariKeshi
import GameBackgammon
import GameMancala
import GameSpeed
import GameTsunagi
import GameYonmoku
import GameLudo
import GameCatSlide
@testable import GameCatJam
import GameHomerun
import GameOjisanPuzzle
import GameSpider
import GameChess
import GameBlocks
import MahjongTiles
import CoreTestSupport
import GameKitTestSupport
import GameRunnerTestSupport

// MARK: - Mocks

/// 壊れた神経衰弱の中断データ（配列の長さが食い違う）。
///
/// 復元側の `ConcentrationSnapshot` は `private` で外から作れないため、**同じ鍵を持つ**
/// 別の構造体を保存して JSON を作る（デコードは通り、健全性チェックだけが落ちる）。
private struct BrokenConcentrationSnapshot: Codable {
    var symbols: [String] = ["a", "a", "b", "b"]
    var isFaceUp: [Bool] = [false]              // ← symbols と長さが合わない
    var isMatched: [Bool] = [false, false, false, false]
    var currentPlayer: Int = 0
    var playerScore: Int = 0
    var cpuScore: Int = 0
    var pairCount: Int = 6
    var cpuLevel: Int = 1
    var mattaUsed: Bool = false
}

/// ハブに登録済みのゲーム ID。
///
/// 本番は `AppEnvironment.registry.modules.map(\.id)` から作る。テストは App ターゲットへ
/// 依存できないため `GameRegistry` を組み直すが、**ID の文字列は書かず各 `GameModule` の
/// `id` から取る**（`ReviewRequestTests` と同じやり方）。こうしておくと、どれかのモジュールの
/// `id` が変わったときに実装と一緒にここも追従し、値がずれない。
///
/// - Note: ハブへ**新しいゲームを追加**したときは、この配列にもモジュールを1行足す必要がある
///   （PR #162 の CodeRabbit 指摘。Core は各ゲームに依存できないため、Core 側の定数にはできない）。
/// - Note: `GameModule` は `Sendable` ではないため、配列をグローバルに置かず関数の中で組む。
private func makeHubGameIDs() -> Set<String> {
    let modules: [GameModule] = [
        Game2048Module(), ShogiModule(), GomokuModule(), MinesweeperModule(), OthelloModule(),
        PokerModule(), ConcentrationModule(), BlackjackModule(), DaifugoModule(),
        MahjongSolitaireModule(), MahjongModule(), SudokuModule(), GoModule(),
        SolitaireModule(), ChessModule(), BlocksModule(), FreeCellModule(),
        RunnerModule(), HanafudaModule(), SpiderModule(), ShiritoriModule(), FifteenModule(),
        HomerunModule(), OjisanPuzzleModule(),
        FruitsModule(), ColorRelayModule(), AnzanModule(), BackgammonModule(), SpeedModule(),
        MancalaModule(),
        AkariKeshiModule(),
        TsunagiModule(),
        YonmokuModule(),
        LudoModule(),
        CatSlideModule(),
        CatJamModule(),
    ]
    return Set(GameRegistry(modules).modules.map(\.id))
}

private let hubGameIDs: Set<String> = makeHubGameIDs()

/// 進む時計。**実時間を待たない**（実時間の待ち合わせは並列実行で落ちるため）。
@MainActor
private final class TestClock {
    private var seconds: TimeInterval = 0
    var now: Date { Date(timeIntervalSince1970: 1_800_000_000 + seconds) }
    func advance(_ interval: TimeInterval) { seconds += interval }
}

@MainActor
private func makeAnalytics(
    enabled: Bool = true,
    clock: TestClock = TestClock(),
    allowedGameIDs: Set<String> = hubGameIDs
) -> (GameAnalytics, SpyAnalyticsService) {
    let spy = SpyAnalyticsService()
    let analytics = GameAnalytics(
        service: GatedAnalyticsService(base: spy) { enabled },
        allowedGameIDs: allowedGameIDs,
        now: { clock.now }
    )
    return (analytics, spy)
}

@MainActor
private func makeServices(
    enabled: Bool = true,
    clock: TestClock = TestClock(),
    snapshots: SnapshotStore = MemorySnapshotStore()
) -> (GameServices, SpyAnalyticsService) {
    let (analytics, spy) = makeAnalytics(enabled: enabled, clock: clock)
    let services = GameServices(
        snapshots: snapshots,
        ads: NoopAdService(),
        analytics: analytics
    )
    return (services, spy)
}

// MARK: - 送信するイベントの形

@Suite("送信するイベントの形")
struct AnalyticsEventShapeTests {

    @Test("reward_request は reward_ad と同じ鍵だけを持つ（#659）")
    func rewardRequestShape() {
        let request = AnalyticsEvent.rewardRequest(gameID: "solitaire", purpose: .undo)
        #expect(request.name == "reward_request")
        #expect(request.parameters == ["game_id": .string("solitaire"), "purpose": .string("undo")])
    }

    @Test("game_open は game_id / source / resume と、並びを持つ導線だけ position を持つ（#659）")
    func gameOpenShape() {
        let hub = AnalyticsEvent.gameOpen(gameID: "shogi", source: .hub, position: 11, resume: true)
        #expect(hub.name == "game_open")
        #expect(hub.parameters == [
            "game_id": .string("shogi"),
            "source": .string("hub"),
            "position": .int(11),
            "resume": .int(1),
        ])

        let recent = AnalyticsEvent.gameOpen(gameID: "shogi", source: .recent, position: 2, resume: false)
        #expect(recent.parameters["position"] == .int(2))
        #expect(recent.parameters["resume"] == .int(0), "resume は 0 / 1 の整数")

        // 1枚しか出ない導線は位置を持たない。渡されても送らない（実在しない位置を作らない）。
        for source in [GameOpenSource.recommendation, .notification, .firstPick, .quickAction,
                       .resumeReminder, .reengagement, .challengeReturn, .records, .deeplink, .pickup, .streakReminder] {
            let event = AnalyticsEvent.gameOpen(gameID: "shogi", source: source, position: 1, resume: false)
            #expect(Set(event.parameters.keys) == ["game_id", "source", "resume"], "\(source)")
        }
        // 位置が取れなかった並びも鍵ごと落とす。0 以下は 1 に丸める。
        #expect(AnalyticsEvent.gameOpen(gameID: "shogi", source: .hub, position: nil, resume: false)
            .parameters["position"] == nil)
        #expect(AnalyticsEvent.gameOpen(gameID: "shogi", source: .hub, position: 0, resume: false)
            .parameters["position"] == .int(1))
    }

    @Test("share_tap は game_id だけを持ち、スコアの生値や共有先を載せない（#1043）")
    func shareTapShape() {
        let tap = AnalyticsEvent.shareTap(gameID: "2048")
        #expect(tap.name == "share_tap")
        #expect(tap.parameters == ["game_id": .string("2048")])
    }

    @Test("notification_permission は result と trigger だけを持ち、ゲーム ID を載せない（#2008）")
    func notificationPermissionShape() {
        let event = AnalyticsEvent.notificationPermission(result: .denied, trigger: .challenge)
        #expect(event.name == "notification_permission")
        #expect(event.parameters == ["result": .string("denied"), "trigger": .string("challenge")])
        #expect(NotificationPermissionResult.granted.rawValue == "granted")
        #expect([NotificationPermissionTrigger.resume, .challenge, .reengagement].map(\.rawValue)
                == ["resume", "challenge", "reengagement"])
    }

    @Test("source は hub / recent / recommendation / notification / first_pick / quick_action / hero / resume_reminder / reengagement / challenge_return / records / deeplink / pickup / streak_reminder と麻雀ソリティアのかたち3値の16値に閉じている（#659・#721・#1950・#1974・#2141・#3358・#3534）")
    func openSourceIsClosed() {
        #expect(GameOpenSource.allCases.map(\.rawValue) == [
            "hub", "recent", "recommendation", "notification", "first_pick", "quick_action", "hero",
            "resume_reminder", "reengagement", "challenge_return", "records", "deeplink", "pickup", "streak_reminder",
        ])
        #expect(GameOpenSource.allCases.filter(\.hasPosition) == [.hub, .recent])
    }

    @Test("reward_offer は game_id / purpose / result の3鍵だけを持つ（#780）")
    func rewardOfferShape() {
        let offer = AnalyticsEvent.rewardOffer(gameID: "blackjack", purpose: .revival, result: .notReady)
        #expect(offer.name == "reward_offer")
        #expect(offer.parameters == [
            "game_id": .string("blackjack"),
            "purpose": .string("revival"),
            "result": .string("not_ready"),
        ])
    }

    @Test("reward_offer の result は accepted / declined / not_ready の3値に閉じている（#780）")
    func rewardOfferResultIsClosed() {
        #expect(RewardOfferResult.allCases.map(\.rawValue) == ["accepted", "declined", "not_ready"])
        let sent = RewardOfferResult.allCases.map { result -> String in
            guard case let .string(text)? = AnalyticsEvent
                .rewardOffer(gameID: "2048", purpose: .continue, result: result)
                .parameters["result"] else { return "" }
            return text
        }
        #expect(sent == ["accepted", "declined", "not_ready"])
    }

    @Test("イベントは game_start / game_end / reward_ad / reward_request / game_open / reward_offer / share_tap / notification_permission / review_prompt / reward_grant の10種だけで、パラメータも決まった鍵しか持たない")
    func namesAndParameters() {
        // 全量の列挙（#659 で2種・#780 で1種・#1043 で1種）。個々の鍵は下と上の各テストで固定する。
        #expect([
            AnalyticsEvent.gameStart(gameID: "2048"),
            .gameEnd(gameID: "2048", result: .win, durationSec: 0),
            .rewardAd(gameID: "2048", purpose: .undo),
            .rewardRequest(gameID: "2048", purpose: .undo),
            .gameOpen(gameID: "2048", source: .hub, position: 1, resume: false),
            .rewardOffer(gameID: "2048", purpose: .undo, result: .declined),
            .shareTap(gameID: "2048"),
            .notificationPermission(result: .granted, trigger: .resume),
            .reviewPrompt(kind: .newGameCard, step: .shown),
            .rewardGrant(gameID: "catpuzzle", rank: 2, items: .teach),
        ].map(\.name) == [
            "game_start", "game_end", "reward_ad", "reward_request", "game_open", "reward_offer", "share_tap",
            "notification_permission", "review_prompt", "reward_grant",
        ])

        // `reward_grant`（#3256）は game_id / rank / items の 3 鍵だけ。items の語彙は enum に閉じる。
        #expect(RewardGrantItems.allCases.map(\.rawValue) == ["hint", "teach", "hint_teach", "challenge"])
        // X でポストした特典（#3359）は rank の代わりに purpose = share を送る。順位の特典は purpose を載せない。
        #expect(RewardGrantPurpose.allCases.map(\.rawValue) == ["ranking", "share"])
        #expect(AnalyticsEvent.rewardGrant(gameID: "homerun", rank: 0, items: .challenge, purpose: .share).parameters == [
            "game_id": .string("homerun"), "items": .string("challenge"), "purpose": .string("share"),
        ])
        // `share_tap` の `offer`（#3359）は提案の表示・押下のときだけ。通常の共有は game_id のみ。
        #expect(ShareOfferStep.allCases.map(\.rawValue) == ["shown", "tap"])
        #expect(AnalyticsEvent.shareTap(gameID: "homerun", offer: .tap).parameters == [
            "game_id": .string("homerun"), "offer": .string("tap"),
        ])
        #expect(AnalyticsEvent.rewardGrant(gameID: "catpuzzle", rank: 1, items: .hintTeach).parameters == [
            "game_id": .string("catpuzzle"), "rank": .int(1), "items": .string("hint_teach"),
        ])

        // `review_prompt`（#3061）は kind / step の 2 鍵だけで、ゲーム ID を載せない。語彙は enum に閉じる。
        #expect(ReviewPromptKind.allCases.map(\.rawValue) == ["regular", "new_game_card"])
        #expect(ReviewPromptStep.allCases.map(\.rawValue) == ["shown", "write_review", "later", "os_requested"])
        #expect(AnalyticsEvent.reviewPrompt(kind: .newGameCard, step: .writeReview).parameters == [
            "kind": .string("new_game_card"), "step": .string("write_review"),
        ])

        #expect(AnalyticsEvent.gameStart(gameID: "2048").name == "game_start")
        #expect(AnalyticsEvent.gameStart(gameID: "2048").parameters == ["game_id": .string("2048")],
                "難易度を持たないゲームでは level の鍵ごと出ない")

        let leveled = AnalyticsEvent.gameStart(gameID: "sudoku", level: .hard)
        #expect(leveled.parameters == ["game_id": .string("sudoku"), "level": .string("hard")])

        let end = AnalyticsEvent.gameEnd(gameID: "shogi", result: .win, durationSec: 42)
        #expect(end.name == "game_end")
        #expect(end.parameters == [
            "game_id": .string("shogi"),
            "result": .string("win"),
            "duration_sec": .int(42),
        ])
        #expect(Set(end.parameters.keys) == ["game_id", "result", "duration_sec"],
                "受け入れ条件どおり3鍵のみ。スコアや端末識別子の鍵は存在しない")

        // `cause`（#796）: ミスしたプレイだけ鍵が出る。
        let caused = AnalyticsEvent.gameEnd(gameID: "runner", result: .quit, durationSec: 12, cause: .bird)
        #expect(caused.parameters["cause"] == .string("bird"))
        #expect(Set(caused.parameters.keys) == ["game_id", "result", "duration_sec", "cause"])

        // `mode`（#783）: 付けたときだけ鍵が出る。開始と終わりで同じ値
        // 回数制のゲームだけ消費枠 `credit` を送る（#1685）。載せなければ鍵ごと無い。
        for credit in AnalyticsCredit.allCases {
            #expect(AnalyticsEvent.gameStart(gameID: "homerun", credit: credit).parameters["credit"] == .string(credit.rawValue))
            #expect(AnalyticsEvent.gameEnd(gameID: "homerun", result: .loss, durationSec: 5, credit: credit)
                .parameters["credit"] == .string(credit.rawValue))
        }
        #expect(AnalyticsCredit.allCases.map(\.rawValue) == ["free", "ad", "bonus"])
        #expect(AnalyticsEvent.gameEnd(gameID: "2048", result: .win, durationSec: 1).parameters["credit"] == nil)

        let moded = AnalyticsEvent.gameStart(gameID: "mahjong4", mode: .singleHand)
        #expect(moded.parameters == ["game_id": .string("mahjong4"), "mode": .string("single_hand")])
        let modedEnd = AnalyticsEvent.gameEnd(gameID: "mahjong4", result: .loss, durationSec: 90, mode: .tonpuu)
        #expect(modedEnd.parameters["mode"] == .string("tonpuu"))
        #expect(Set(modedEnd.parameters.keys) == ["game_id", "result", "duration_sec", "mode"])

        let reward = AnalyticsEvent.rewardAd(gameID: "solitaire", purpose: .undo)
        #expect(reward.name == "reward_ad")
        #expect(reward.parameters == ["game_id": .string("solitaire"), "purpose": .string("undo")])
        #expect(Set(reward.parameters.keys) == ["game_id", "purpose"],
                "広告の単価・報酬額など収益の生値は載せない")
    }

    /// #1089（沈む床）で `sink` を 1 つだけ足した。**足す前の 4 値の並びは変えない**
    /// ——GA4 側の既存の集計は値の集合が増えても壊れないが、既存の値の綴りが変わると壊れる。
    @Test("cause は pit / rock / bird / animal / sink の7値に閉じている（#796・#1089・#3352）")
    func causeIsClosed() {
        #expect(AnalyticsEndCause.allCases.map(\.rawValue) == ["pit", "rock", "bird", "animal", "sink", "hospital", "buried"])
        let sent = AnalyticsEndCause.allCases.map { cause -> String in
            guard case let .string(text)? = AnalyticsEvent
                .gameEnd(gameID: "runner", result: .loss, durationSec: 0, cause: cause)
                .parameters["cause"] else { return "" }
            return text
        }
        #expect(sent == ["pit", "rock", "bird", "animal", "sink", "hospital", "buried"])
    }

    @Test("result は win / loss / draw / quit の4値に閉じている（#500）")
    func resultIsClosed() {
        // `AnalyticsResult` 以外の値を渡す経路が無いことを、全ケースの網羅で示す。
        #expect(AnalyticsResult.allCases.map(\.rawValue) == ["win", "loss", "draw", "quit"])
        let sent = AnalyticsResult.allCases.map { result -> String in
            guard case let .string(text)? = AnalyticsEvent
                .gameEnd(gameID: "2048", result: result, durationSec: 0)
                .parameters["result"] else { return "" }
            return text
        }
        #expect(sent == ["win", "loss", "draw", "quit"])

        // 決着の3値は `GameOutcome` からの写像だけで作られ、`quit` は決着から作れない。
        #expect([GameOutcome.win, .loss, .draw].map { AnalyticsResult($0) } == [.win, .loss, .draw])
    }

    @Test("mode は tonpuu / single_hand / hanchan / stage / endless / backpain / puzzle と将棋の手合い5値・single_round の13値に閉じ、全値がどれかのゲームの遊び方から使われている（#820）")
    func modeIsClosed() {
        #expect(AnalyticsMode.allCases.map(\.rawValue) == [
            "tonpuu", "single_hand", "hanchan", "stage", "endless", "backpain", "puzzle",
            "even", "rook_player", "rook_cpu", "bishop_player", "bishop_cpu", "single_round",
            "turtle", "pyramid", "cross",
        ])
        // 送る文字列は rawValue そのもの（開始と終わりで同じ値）。
        for mode in AnalyticsMode.allCases {
            #expect(AnalyticsEvent.gameStart(gameID: "runner", mode: mode).parameters["mode"] == .string(mode.rawValue))
            #expect(AnalyticsEvent.gameEnd(gameID: "runner", result: .win, durationSec: 0, mode: mode)
                .parameters["mode"] == .string(mode.rawValue))
        }
        // 遊び方を持つゲームの型から写した値の集合 = 全量。使われない値を定義していない。
        let used = MahjongGameLength.allCases.map(\.analyticsMode) + RunnerMode.allCases.map(\.analyticsMode)
            + OjisanPuzzleMode.allCases.map(\.analyticsMode)
            // 単発戦はポーカーとブラックジャックで同じ値を使う（ゲームは `game_id` で分かれる）ので、片方だけ数える。
            + PokerSessionFormat.allCases.compactMap(\.analyticsMode)
            // 麻雀ソリティアのかたち 3 つ（#3517）。
            + MahjongSolitaireLayout.all.map(\.analyticsMode)
            // 平手は落とす側によらず同じ値なので、重複を畳んでから突き合わせる。
            + Array(Set(ShogiHandicap.allCases.flatMap { handicap in
                ShogiHandicapDropper.allCases.map { ShogiMatchSetting(handicap: handicap, dropper: $0).analyticsMode }
            }))
        #expect(BlackjackMatchFormat.allCases.compactMap(\.analyticsMode) == PokerSessionFormat.allCases.compactMap(\.analyticsMode))
        #expect(used.count == Set(used).count, "別のゲームの遊び方が同じ値に潰れている")
        #expect(Set(used) == Set(AnalyticsMode.allCases))
    }

    @Test("purpose の全量は12種で、reward_ad 以外には載らない（#500）")
    func rewardPurposeIsClosed() {
        #expect(RewardPurpose.allCases.map(\.rawValue) == [
            "undo", "continue", "revival", "hint", "joker", "checkpoint", "shuffle", "challenge", "teach", "peek", "redraw", "reroll",
        ])
    }

    @Test("level は強さ5段階と面番号だけで、0 始まりの設定値から写す（#500・#1174）")
    func levelVocabularyIsClosed() {
        #expect(AnalyticsLevel.allStrengths.map(\.parameterValue)
                == ["novice", "beginner", "normal", "hard", "expert"])
        // 各ゲームの `aiLevel` は 0 始まり。範囲外も型の上では作れるので両端に倒す。
        #expect((0...3).map { AnalyticsLevel.aiStrength($0) }
                == [.beginner, .normal, .hard, .expert])
        #expect(AnalyticsLevel.aiStrength(-1) == .beginner)
        #expect(AnalyticsLevel.aiStrength(99) == .expert)
        // 面番号は丸めずそのまま送る（「何面で詰まるか」が難易度設計そのものなので）。
        #expect(AnalyticsLevel.stage(7).parameterValue == "stage-7")
        #expect(AnalyticsLevel.stage(0).parameterValue == "stage-1", "0 以下は 1 に丸める")
    }

    /// CPU 対戦の強さ（#1174）は 0 始まりではないので `aiStrength` ではなく
    /// `CPUStrength` が写す。**既存3段階の値を動かしていない**ことがここの要点で、
    /// 段を足したあとも GA4 に貯まっている beginner / normal / hard がそのまま続く。
    /// 「ガチ」（3・expert）は v1.1.6 で一旦見送り、知らない番号として既定に丸まる。
    @Test("CPU対戦の強さは既存3段階の値を変えずに下へ足している（#1174）")
    func cpuStrengthKeepsExistingAnalyticsValues() {
        #expect(CPUStrength.allCases.map(\.analyticsLevel.parameterValue)
                == ["novice", "beginner", "normal", "hard"])
        #expect(CPUStrength.analyticsLevel(forLevel: 0) == .beginner, "簡単は従来の「弱」と同じ値")
        #expect(CPUStrength.analyticsLevel(forLevel: 1) == .normal)
        #expect(CPUStrength.analyticsLevel(forLevel: 2) == .hard)
        #expect(CPUStrength.analyticsLevel(forLevel: -1) == .novice)
        // 見送った「ガチ」（3）を含め、知らない番号は既定（ふつう）に倒す。
        #expect(CPUStrength.analyticsLevel(forLevel: 3) == .normal)
        #expect(CPUStrength.analyticsLevel(forLevel: 99) == .normal)
    }
}

// MARK: - 発火の抑制と経過秒（GameAnalytics 単体）

@Suite("プレイの数え方")
@MainActor
struct GameAnalyticsTests {

    @Test("開始1回・終局1回で1組。経過秒は開始からの差")
    func onePairPerPlay() {
        let clock = TestClock()
        let (analytics, spy) = makeAnalytics(clock: clock)

        analytics.startPlay(gameID: "2048")
        clock.advance(75)
        analytics.finishPlay(gameID: "2048", outcome: .loss)

        #expect(spy.starts == ["2048"])
        #expect(spy.ends.count == 1)
        #expect(spy.ends.first?.result == .loss)
        #expect(spy.ends.first?.durationSec == 75)
    }

    @Test("同じゲームで startPlay を繰り返しても game_start は増えない（再描画・復帰）")
    func startPlayIsIdempotent() {
        let (analytics, spy) = makeAnalytics()
        for _ in 0..<10 { analytics.startPlay(gameID: "2048") }
        #expect(spy.starts.count == 1)
    }

    @Test("終局後の startPlay も増えない（リザルト表示中の再描画）")
    func startPlayAfterFinishIsIgnored() {
        let (analytics, spy) = makeAnalytics()
        analytics.startPlay(gameID: "2048")
        analytics.finishPlay(gameID: "2048", outcome: .loss)
        for _ in 0..<10 { analytics.startPlay(gameID: "2048") }
        #expect(spy.starts.count == 1)
        #expect(spy.ends.count == 1)
    }

    @Test("「新しいゲーム」は必ず次の1プレイとして数える")
    func restartAlwaysCounts() {
        let (analytics, spy) = makeAnalytics()
        analytics.startPlay(gameID: "2048")
        analytics.restartPlay(gameID: "2048")
        analytics.restartPlay(gameID: "2048")
        #expect(spy.starts.count == 3)
    }

    @Test("終局が二度来ても game_end は1回だけ")
    func finishIsNotSentTwice() {
        let (analytics, spy) = makeAnalytics()
        analytics.startPlay(gameID: "2048")
        analytics.finishPlay(gameID: "2048", outcome: .loss)
        analytics.finishPlay(gameID: "2048", outcome: .win)
        #expect(spy.ends.count == 1)
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("開始を数えていないプレイの終局は送らない（中断からの再開）")
    func finishWithoutStartSendsNothing() {
        let (analytics, spy) = makeAnalytics()
        analytics.finishPlay(gameID: "2048", outcome: .win)
        #expect(spy.events.isEmpty)
    }

    @Test("終局したあと画面を離れると、次に開いたときが新しい1プレイになる")
    func leavingGameAllowsNextPlay() {
        let (analytics, spy) = makeAnalytics()
        analytics.startPlay(gameID: "2048")
        analytics.finishPlay(gameID: "2048", outcome: .loss)
        analytics.leaveGame(gameID: "2048", isResumable: false)
        analytics.startPlay(gameID: "2048")
        #expect(spy.starts.count == 2)
        #expect(spy.ends.count == 1)
    }

    @Test("遊びかけで画面を離れても進行中の扱いは続き、戻って終局すれば game_end が出る")
    func leavingMidPlayKeepsItInFlight() {
        let clock = TestClock()
        let (analytics, spy) = makeAnalytics(clock: clock)
        analytics.startPlay(gameID: "2048")
        clock.advance(40)
        analytics.leaveGame(gameID: "2048", isResumable: true)   // ハブへ戻った（まだ遊びかけ）
        clock.advance(20)
        analytics.startPlay(gameID: "2048")   // 「続きから」で再開 → 数え直さない
        clock.advance(30)
        analytics.finishPlay(gameID: "2048", outcome: .loss)

        #expect(spy.starts.count == 1, "再開で game_start は増えない")
        #expect(spy.ends.count == 1, "遊び切ったので game_end は出る")
        #expect(spy.ends.first?.durationSec == 70, "経過秒は前面で遊んだ時間の通算（休憩の 20 秒は入れない・#1373）")
    }

    @Test("遊びかけで離れたあと「新しいゲーム」を選べば次の1プレイとして数える")
    func leavingMidPlayThenRestart() {
        let (analytics, spy) = makeAnalytics()
        analytics.startPlay(gameID: "2048")
        analytics.leaveGame(gameID: "2048", isResumable: true)
        analytics.restartPlay(gameID: "2048")
        analytics.finishPlay(gameID: "2048", outcome: .loss)
        #expect(spy.starts.count == 2, "遊びかけの1回 + 新しいゲームの1回")
        #expect(spy.ends.count == 1, "終局したのは後者だけ")
    }

    @Test("ゲームごとに独立して数える")
    func playsAreTrackedPerGame() {
        let (analytics, spy) = makeAnalytics()
        analytics.startPlay(gameID: "2048")
        analytics.startPlay(gameID: "shogi")
        analytics.finishPlay(gameID: "shogi", outcome: .win)
        #expect(spy.starts == ["2048", "shogi"])
        #expect(spy.ends.map(\.gameID) == ["shogi"])
    }

    @Test("送信対象の gameID はハブの登録内容と一致する")
    func allowedGameIDsMatchHub() {
        #expect(hubGameIDs.count == 36, "ハブに並ぶゲームは36本（v1.1.19 のねこの通り道 #3580・ねこのおでかけ #3569・企画倉庫のルドー #3376・四目並べ #1738・線つなぎ #2235・明かり消しパズル #1883・マンカラ #1626 を含む。v1.1.8 で並べる柵越えおじさん #1348・v1.1.11 で並べるおじさんの荷物運びパズル #1904 と、企画倉庫のくっつきフルーツ #1319・いろリレー #1320・ぱっと暗算 #1321・バックギャモン #1322・スピード #1323 を含む）")
        // 各 Model が使う gameID と、ハブのモジュールの id が食い違っていないこと。
        // 食い違うと、そのゲームのイベントだけ丸ごと捨てられて気付けない。
        let (services, spy) = makeServices()
        _ = Game2048Model(services: services)
        #expect(spy.starts == ["2048"], "Model の gameID がモジュールの id と一致している")
    }

    @Test("登録されていない gameID は送らない（任意の文字列が game_id にならない）")
    func unknownGameIDsAreDropped() {
        let (analytics, spy) = makeAnalytics(allowedGameIDs: ["2048"])
        analytics.startPlay(gameID: "../../etc/passwd")
        analytics.restartPlay(gameID: "device-1234-ABCD")
        analytics.finishPlay(gameID: "device-1234-ABCD", outcome: .win)
        #expect(spy.events.isEmpty)

        analytics.startPlay(gameID: "2048")
        #expect(spy.starts == ["2048"], "登録済みの ID は通る")
    }

    @Test("時計が巻き戻っても duration_sec は負にならない")
    func durationIsNeverNegative() {
        let clock = TestClock()
        let (analytics, spy) = makeAnalytics(clock: clock)
        analytics.startPlay(gameID: "2048")
        clock.advance(-500)
        analytics.finishPlay(gameID: "2048", outcome: .loss)
        #expect(spy.ends.first?.durationSec == 0)
    }
}

// MARK: - 設定のオン / オフ

@Suite("解析送信の設定トグル")
@MainActor
struct AnalyticsToggleTests {

    @Test("オフのあいだは1度も logEvent が呼ばれない")
    func offSendsNothing() {
        let (analytics, spy) = makeAnalytics(enabled: false)
        analytics.startPlay(gameID: "2048")
        analytics.restartPlay(gameID: "2048")
        analytics.finishPlay(gameID: "2048", outcome: .win)
        #expect(spy.events.isEmpty, "オフでは送信実装へ委譲しない")
    }

    @Test("オフのままゲームを1本遊び切っても送信は0件")
    func offDuringWholePlay() {
        let (services, spy) = makeServices(enabled: false)
        let model = Game2048Model(services: services)
        outer: for _ in 0..<3000 {
            for direction in Direction.allCases {
                model.move(direction)
                if model.gameOver { break outer }
            }
        }
        #expect(model.gameOver, "終局まで遊んでいる")
        #expect(spy.events.isEmpty)
    }

    /// 設定トグルを再現する道具。`setEnabled` は本番で `GameSettings.analyticsEnabled` の
    /// `didSet` が行うのと同じ2つ（送信可否の切り替えと `discardPlayState()`）をまとめて行う。
    @MainActor
    private final class ToggleHarness {
        /// 送信可否。`GatedAnalyticsService` に閉じ込めた判定の裏側を書き換えるための箱。
        private final class Flag { var isOn: Bool; init(_ isOn: Bool) { self.isOn = isOn } }

        let spy: SpyAnalyticsService
        let analytics: GameAnalytics
        private let flag: Flag

        init(enabled: Bool = true, clock: TestClock = TestClock()) {
            let spy = SpyAnalyticsService()
            let flag = Flag(enabled)
            self.spy = spy
            self.flag = flag
            self.analytics = GameAnalytics(
                service: GatedAnalyticsService(base: spy) { flag.isOn },
                allowedGameIDs: hubGameIDs,
                now: { clock.now }
            )
        }

        func setEnabled(_ value: Bool) {
            flag.isOn = value
            analytics.discardPlayState()
        }
    }

    @Test("オフ中に開始したプレイは、オンに戻して終局しても game_end を送らない（#212 シナリオ1）")
    func playStartedWhileOffSendsNoEnd() {
        let harness = ToggleHarness(enabled: false)
        harness.analytics.startPlay(gameID: "2048")   // オフなので game_start は送られない
        harness.setEnabled(true)                      // 設定をオンに戻す
        harness.analytics.finishPlay(gameID: "2048", outcome: .win)
        #expect(harness.spy.events.isEmpty, "対応する game_start の無い game_end を送らない")
    }

    @Test("オフ期間をまたいだプレイは終局しても game_end を送らない（duration にオフ期間が混ざらない・#212 シナリオ2）")
    func playSpanningOffPeriodSendsNoEnd() {
        let clock = TestClock()
        let harness = ToggleHarness(clock: clock)
        harness.analytics.startPlay(gameID: "2048")
        #expect(harness.spy.starts == ["2048"], "オンで始めたので game_start は出る")

        clock.advance(30)
        harness.setEnabled(false)   // 遊びかけでオフにする
        clock.advance(600)          // この時間が duration_sec に混ざってはいけない
        harness.setEnabled(true)
        harness.analytics.finishPlay(gameID: "2048", outcome: .win)

        #expect(harness.spy.ends.isEmpty, "設定をまたいだプレイの終局は送らない")
    }

    @Test("設定を切り替えたあとに始めたプレイは、通常どおり1組で送られる")
    func playStartedAfterToggleIsCountedNormally() {
        let clock = TestClock()
        let harness = ToggleHarness(enabled: false, clock: clock)
        harness.setEnabled(true)
        harness.analytics.startPlay(gameID: "2048")
        clock.advance(12)
        harness.analytics.finishPlay(gameID: "2048", outcome: .loss)
        #expect(harness.spy.starts.count == 1)
        #expect(harness.spy.ends.count == 1, "オンのあいだに始めて終わったプレイは1組そろう")
        #expect(harness.spy.ends.first?.durationSec == 12, "経過秒は切り替え後の開始からの差")
    }
}

// MARK: - 二重発火の抑制（実際の Model 経路）

@Suite("二重発火の抑制")
@MainActor
struct AnalyticsDoubleFireTests {

    @Test("画面の再描画で Model が作り直されても game_start は増えない")
    func reRenderDoesNotAddStarts() {
        // SwiftUI は親の再描画のたびに `State(initialValue: Model(services:))` を評価するため、
        // 同じ services で Model が何度も作られる。それを実際に再現する。
        let (services, spy) = makeServices()
        _ = Game2048Model(services: services)
        _ = Game2048Model(services: services)
        _ = Game2048Model(services: services)
        #expect(spy.starts(of: "2048") == 1)
    }

    @Test("「続きから」での再開では game_start を数えない")
    func resumingSavedGameDoesNotStart() {
        let snapshots = MemorySnapshotStore()
        let (first, spyFirst) = makeServices(snapshots: snapshots)
        let model = Game2048Model(services: first)
        // 初期タイルの置き場によっては左・上が空振りするので、全方向を試して必ず一手は動かす。
        for direction in Direction.allCases { model.move(direction) }
        #expect(spyFirst.starts(of: "2048") == 1, "初回の開始は1回")
        #expect(snapshots.exists(for: "2048"), "中断の保存がある")

        // 再起動相当: 同じ保存先から作り直す（送信側は新しいスパイ = 記憶を持たない）。
        let (resumed, spyResumed) = makeServices(snapshots: snapshots)
        _ = Game2048Model(services: resumed)
        _ = Game2048Model(services: resumed)
        #expect(spyResumed.events.isEmpty, "続きからは新しいプレイではないので何も送らない")
    }

    @Test("遊びかけでハブに戻り、続きから再開して終局すると game_end が出る（実際の Model 経路）")
    func leaveThenResumeThenFinishSendsEnd() {
        let snapshots = MemorySnapshotStore()
        let (services, spy) = makeServices(snapshots: snapshots)

        let first = Game2048Model(services: services)
        // 初期タイルの置き場によっては左・上が空振りするので、全方向を試して必ず一手は動かす。
        for direction in Direction.allCases { first.move(direction) }
        #expect(spy.starts(of: "2048") == 1)

        // ハブへ戻る（`HubView` が path の変化で呼ぶ経路）。
        services.gameDidLeave(gameID: "2048")

        // 「続きから」で開き直して終局まで遊ぶ。
        let resumed = Game2048Model(services: services)
        outer: for _ in 0..<3000 {
            for direction in Direction.allCases {
                resumed.move(direction)
                if resumed.gameOver { break outer }
            }
        }
        #expect(resumed.gameOver)
        #expect(spy.starts(of: "2048") == 1, "再開で game_start は増えない")
        #expect(spy.ends(of: "2048") == 1, "遊び切ったぶんが「始めたのに終わっていない」に落ちない")
    }

    @Test("神経衰弱: 壊れた中断データからのフォールバックは新しい1プレイとして数える（#212）")
    func concentrationBrokenSnapshotCountsAsFreshStart() {
        let snapshots = MemorySnapshotStore()
        // 復元側の健全性チェック（配列長が揃っていること）に引っかかる中断データを置く。
        // `ConcentrationSnapshot` は private のため、同じ鍵を持つ構造体を保存して再現する。
        try? snapshots.save(BrokenConcentrationSnapshot(), for: "concentration")

        let (services, spy) = makeServices(snapshots: snapshots)
        let model = ConcentrationModel(services: services)

        #expect(model.cards.isEmpty == false, "壊れたデータでも新しい盤で始まる")
        #expect(spy.starts(of: "concentration") == 1,
                "復元できず新しい盤で始まったので、続く終局が捨てられないよう game_start を数える")

        // 実際に遊び切ると game_end と1組になる（開始を数えていないと捨てられていた）。
        for _ in 0..<model.cards.count where !model.isGameOver {
            let unmatched = model.cards.indices.filter { !model.cards[$0].isMatched }
            guard let first = unmatched.first,
                  let second = unmatched.first(where: {
                      $0 != first && model.cards[$0].symbol == model.cards[first].symbol
                  }) else { break }
            if model.firstFlippedIndex == nil { model.tap(index: first) }
            model.tap(index: second)
        }
        #expect(model.isGameOver)
        #expect(spy.ends(of: "concentration") == 1)
    }

    @Test("神経衰弱: 正しい中断データからの復元では game_start を数えない")
    func concentrationValidSnapshotDoesNotStart() {
        let snapshots = MemorySnapshotStore()
        let (first, spyFirst) = makeServices(snapshots: snapshots)
        let model = ConcentrationModel(services: first)
        model.tap(index: 0)   // 保存が走る手を1つ指す
        #expect(spyFirst.starts(of: "concentration") == 1, "初回の開始は1回")
        #expect(snapshots.exists(for: "concentration"))

        let (resumed, spyResumed) = makeServices(snapshots: snapshots)
        _ = ConcentrationModel(services: resumed)
        #expect(spyResumed.events.isEmpty, "続きからは新しいプレイではないので何も送らない")
    }

    @Test("バックグラウンド復帰の計時再開では何も送らない")
    func resumingTimerDoesNotSend() {
        let (services, spy) = makeServices()
        let model = MinesweeperModel(services: services)
        // 初手で全安全マスが開ききって即クリアにならない大きさを選ぶ（終局を挟まずに復帰を試す）。
        model.newGame(rows: 9, cols: 9, mines: 10)
        model.tap(row: 0, col: 0)
        #expect(model.gameState == .playing, "プレイ中のまま")
        #expect(spy.starts(of: "minesweeper") == 1)

        // 復帰のたびに View から呼ばれる経路を何度も叩く。
        for _ in 0..<5 { model.resumeTimerIfNeeded() }
        #expect(spy.starts(of: "minesweeper") == 1)
        #expect(spy.ends(of: "minesweeper") == 0)

        let mahjong = MahjongSolitaireModel(services: services, seed: 909)
        #expect(spy.starts(of: "mahjong") == 1)
        for _ in 0..<5 { mahjong.resumeTimerIfNeeded() }
        #expect(spy.starts(of: "mahjong") == 1)
    }

    @Test("盤を用意しただけ（未着手）では game_start を数えない: マインスイーパー")
    func minesweeperCountsOnFirstTap() {
        let (services, spy) = makeServices()
        let model = MinesweeperModel(services: services)
        #expect(spy.events.isEmpty, "画面を開いただけでは数えない")
        model.newGame(rows: 3, cols: 3, mines: 1)
        #expect(spy.events.isEmpty, "難易度を選び直しただけでも数えない")
        model.tap(row: 0, col: 0)
        #expect(spy.starts(of: "minesweeper") == 1, "地雷が置かれて計時が始まった時点で1回")
    }

    @Test("コンティニューは続きを次の1プレイとして数え、game_end と対応が崩れない")
    func continueAfterAdKeepsPairs() {
        let (services, spy) = makeServices()
        let model = Game2048Model(services: services)
        outer: for _ in 0..<3000 {
            for direction in Direction.allCases {
                model.move(direction)
                if model.gameOver { break outer }
            }
        }
        #expect(spy.starts(of: "2048") == 1)
        #expect(spy.ends(of: "2048") == 1)

        model.continueAfterAd()
        #expect(model.gameOver == false)
        #expect(spy.starts(of: "2048") == 2, "続きは次の1プレイ")
        #expect(spy.ends(of: "2048") == 1, "game_end が1つの game_start に2回付くことはない")
    }
}

// MARK: - 全12ゲームで1プレイ1組

@Suite("全12ゲームの発火（1プレイにつき game_start 1回・終局で game_end 1回）")
@MainActor
struct AllGamesAnalyticsTests {

    /// 1プレイぶんの発火を検証する共通の確認。
    private func expectOnePair(
        _ spy: SpyAnalyticsService,
        gameID: String,
        durationSec: Int? = nil
    ) {
        #expect(spy.starts(of: gameID) == 1, "\(gameID): game_start が \(spy.starts(of: gameID)) 回")
        #expect(spy.ends(of: gameID) == 1, "\(gameID): game_end が \(spy.ends(of: gameID)) 回")
        #expect(spy.events.count == 2, "\(gameID): 送ったイベントは2件だけ")
        if let durationSec {
            #expect(spy.ends.first?.durationSec == durationSec)
        }
    }

    @Test("2048: 開いた時点で開始・ゲームオーバーで終局（loss）")
    func game2048() {
        let clock = TestClock()
        let (services, spy) = makeServices(clock: clock)
        let model = Game2048Model(services: services)
        clock.advance(31)
        outer: for _ in 0..<3000 {
            for direction in Direction.allCases {
                model.move(direction)
                if model.gameOver { break outer }
            }
        }
        #expect(model.gameOver)
        expectOnePair(spy, gameID: "2048", durationSec: 31)
        #expect(spy.ends.first?.result == .loss, "2048 に勝ちは無い")
    }

    @Test("将棋: 開いた時点で開始・投了で終局（loss）")
    func shogi() {
        let (services, spy) = makeServices()
        let model = ShogiGameModel(services: services)
        model.resign()
        #expect(model.gameOver)
        expectOnePair(spy, gameID: "shogi")
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("五目並べ: 開いた時点で開始・投了で終局（loss）")
    func gomoku() {
        let (services, spy) = makeServices()
        let model = GomokuModel(services: services)
        model.resign()
        expectOnePair(spy, gameID: "gomoku")
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("ソリティア: 開いた時点で開始・配り直しで終局（loss）")
    func solitaire() {
        let (services, spy) = makeServices()
        let model = SolitaireModel(services: services, seed: SolitaireDealer.verifiedSeeds[0])
        model.tapStock()
        model.newGame()
        #expect(spy.ends.map(\.gameID) == ["solitaire"])
        #expect(spy.ends.first?.result == .loss)
        // 配り直しは「次のプレイの開始」なので、開始は 2 回数える。
        #expect(spy.starts == ["solitaire", "solitaire"])
    }

    @Test("フリーセル: 開いた時点で開始・配り直しで終局（loss）")
    func freecell() {
        let (services, spy) = makeServices()
        let model = FreeCellModel(services: services, seed: FreeCellDealer.verifiedSeeds[0])
        model.tapPile(0)
        model.tapCell(0)
        model.newGame()
        #expect(spy.ends.map(\.gameID) == ["freecell"])
        #expect(spy.ends.first?.result == .loss)
        // 配り直しは「次のプレイの開始」なので、開始は 2 回数える。
        #expect(spy.starts == ["freecell", "freecell"])
    }

    @Test("チャリンコおじさん: 走り出した時点で開始・ステージクリアで終局（win）")
    func runner() {
        let (services, spy) = makeServices()
        let model = RunnerModel(services: services, startingAt: 1)
        autoPlayCurrentStage(model)
        #expect(model.phase == .cleared)
        expectOnePair(spy, gameID: "runner")
        #expect(spy.ends.first?.result == .win, "ステージクリアは勝ち")
    }

    @Test("チャリンコおじさん: ミスは決着ではない（リトライの回転で数えを増やさない）")
    func runnerRetryIsNotAPlay() {
        let (services, spy) = makeServices()
        let model = RunnerModel(services: services, startingAt: 1)
        failCurrentStage(model)
        model.retryStage()
        failCurrentStage(model)
        #expect(spy.starts == ["runner"], "開始は 1 回だけ")
        #expect(spy.ends.isEmpty, "ミスでは終局しない")
    }

    @Test("チャリンコおじさん: 次のステージは次の 1 プレイとして数え直す")
    func runnerNextStageCountsAsNewPlay() {
        let (services, spy) = makeServices()
        let model = RunnerModel(services: services, startingAt: 1)
        autoPlayCurrentStage(model)
        model.advanceToNextStage()
        #expect(spy.starts == ["runner", "runner"])
        #expect(spy.ends.count == 1, "次のステージの終局はこれから")
    }

    @Test("カードしりとり: 配られた時点で開始・決着で終局が1組")
    func shiritori() async {
        let (services, spy) = makeServices()
        let model = ShiritoriModel(services: services, cpuDelay: .zero, seed: 2026)
        #expect(spy.events.isEmpty, "画面を開いただけでは配られない")
        await playShiritori(model, quota: .hard)
        #expect(model.phase == .result)
        expectOnePair(spy, gameID: "shiritori")
    }

    @Test("花札こいこい: 試合を始めた時点で開始・全局終了で終局が1組")
    func hanafuda() {
        let (services, spy) = makeServices()
        let model = playHanafudaMatch(services)
        #expect(model.phase == .matchResult)
        expectOnePair(spy, gameID: "hanafuda")
    }

    @Test("花札こいこい: 局が終わっても終局は増えない（試合が1プレイ）")
    func hanafudaRoundIsNotAPlay() {
        let (services, spy) = makeServices()
        let model = HanafudaModel(services: services, cpuDelay: .zero, seed: 4649)
        model.startMatch(options: HanafudaOptions(rounds: 6))
        // 1 局だけ進める。
        for _ in 0..<400 where model.phase != .roundResult {
            if model.phase == .koiKoiPrompt {
                if model.canStop { model.declareStop() } else { model.declareKoiKoi() }
                continue
            }
            guard model.phase == .playing else { break }
            if let selection = model.selection {
                model.chooseFieldCard(selection.candidates[0])
            } else if model.turn == .human {
                guard let card = model.humanHand.first(where: { model.canPlay($0) }) else { break }
                model.play(card)
            } else {
                model.stepCPU()
            }
        }
        #expect(spy.starts == ["hanafuda"], "開始は 1 回だけ")
        #expect(spy.ends.isEmpty, "1 局の決着では終局しない（試合が終わるまで数えない）")
    }

    @Test("スパイダーソリティア: 開いた時点で開始（level 付き）・配り直しで終局（loss）")
    func spider() {
        let (services, spy) = makeServices()
        let model = SpiderModel(services: services, seed: SpiderDealer.verifiedSeeds(for: .two)[0],
                                rules: SpiderRuleSet(suitCount: .two))
        model.tapStock()
        model.newGame(rules: SpiderRuleSet(suitCount: .four))
        #expect(spy.ends.map(\.gameID) == ["spider"])
        #expect(spy.ends.first?.result == .loss)
        // 配り直しは「次のプレイの開始」なので、開始は 2 回数える。スート数は `level` に載る。
        #expect(spy.starts == ["spider", "spider"])
        let levels = spy.events.compactMap { event -> AnalyticsLevel? in
            if case let .gameStart(_, level, _, _, _) = event { return level } else { return nil }
        }
        #expect(levels == [.normal, .hard], "2 スート = normal・4 スート = hard")
    }

    @Test("ブロック崩し: 開いた時点で開始・残機を使い切って終局（loss）")
    func blocks() {
        let (services, spy) = makeServices()
        let model = BlocksModel(services: services, startingAt: 1, lives: 1)
        model.launch()
        model.placeBallForTesting(x: 50, y: 6, vx: 0, vy: -60)
        for _ in 0..<60 where model.phase == .playing {
            model.tick(dt: 1.0 / 60)
        }
        #expect(model.phase == .gameOver)
        expectOnePair(spy, gameID: "blocks")
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("ブロック崩し: コンティニューは次の1プレイとして数え直す（start と end の対応を崩さない）")
    func blocksContinueCountsAsNewPlay() {
        let (services, spy) = makeServices()
        let model = BlocksModel(services: services, startingAt: 1, lives: 1)
        model.launch()
        model.placeBallForTesting(x: 50, y: 6, vx: 0, vy: -60)
        for _ in 0..<60 where model.phase == .playing {
            model.tick(dt: 1.0 / 60)
        }
        model.continueAfterAd(forRun: model.fieldGeneration)
        #expect(spy.starts == ["blocks", "blocks"])
        #expect(spy.ends.map(\.gameID) == ["blocks"])
    }

    @Test("チェス: 開いた時点で開始・投了で終局（loss）")
    func chess() {
        let (services, spy) = makeServices()
        let model = ChessGameModel(services: services)
        model.resign()
        #expect(model.gameOver)
        expectOnePair(spy, gameID: "chess")
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("囲碁: 開いた時点で開始・投了で終局（loss）")
    func go() {
        let (services, spy) = makeServices()
        let model = GoModel(services: services)
        model.resign()
        expectOnePair(spy, gameID: "go")
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("マインスイーパー: 初手で開始・全マス開放で終局（win）")
    func minesweeper() {
        let (services, spy) = makeServices()
        let model = MinesweeperModel(services: services)
        model.newGame(rows: 2, cols: 2, mines: 1)
        model.tap(row: 0, col: 0)
        for r in 0..<2 {
            for c in 0..<2 where !model.cells[r][c].isMine {
                model.tap(row: r, col: c)
            }
        }
        #expect(model.gameState == .won)
        expectOnePair(spy, gameID: "minesweeper")
        #expect(spy.ends.first?.result == .win)
    }

    @Test("バックギャモン: 開いた時点で開始・投了で終局（loss）")
    func backgammon() {
        let (services, spy) = makeServices()
        let model = BackgammonModel(services: services, cpuDelay: .zero, seed: 7)
        model.resign()
        expectOnePair(spy, gameID: "backgammon")
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("ルドー: 開いた時点で開始・投了で終局（loss）")
    func ludo() {
        let (services, spy) = makeServices()
        let model = LudoModel(services: services, cpuDelay: .zero, seed: 7)
        model.resign()
        expectOnePair(spy, gameID: "ludo")
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("ねこの通り道: 開いた時点で開始・猫を窓辺へ出して終局（win）")
    func catSlide() throws {
        let (services, spy) = makeServices()
        let suite = "AnalyticsTests.catSlide.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = CatSlideModel(services: services, defaults: defaults, stage: 1)
        // 1 面は猫を右へ滑らせるだけで出られる。
        model.slide(CatSlideBoard.catIndex, by: CatSlideBoard.size)
        #expect(model.isSolved)
        expectOnePair(spy, gameID: "catslide")
    }

    @Test("ねこのおでかけ: 開いた時点で開始・全部の猫をお庭へ出して終局（win）")
    func catJam() throws {
        let (services, spy) = makeServices()
        let suite = "AnalyticsTests.catJam.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = CatJamModel(services: services, defaults: defaults, stage: 1)
        // 1 面の制限時間は 20 秒。CI が待たされて時間切れにならないよう、時計は手で進める。
        model.clockNow = ManualClock().now
        // 1 面の最短の手順どおりに滑らせると、最後の 1 匹がのれんから出てクリア。
        for move in try #require(CatJamSolver.solve(model.board)) {
            #expect(model.move(move.cat, move.direction, distance: move.distance))
        }
        #expect(model.isSolved)
        expectOnePair(spy, gameID: "catjam")
        #expect(spy.ends.first?.result == .win)
    }

    @Test("マンカラ: 開いた時点で開始・投了で終局（loss）")
    func mancala() {
        let (services, spy) = makeServices()
        let model = MancalaModel(services: services, cpuDelay: .zero, seed: 7)
        model.resign()
        expectOnePair(spy, gameID: "mancala")
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("四目並べ: シートを閉じた・最初の操作で開始、投了で終局（loss）。シートで選ぶと強さ付きで 1 組")
    func yonmoku() {
        let (services, spy) = makeServices()
        let model = YonmokuModel(services: services, cpuDelay: .zero, seed: 7)
        #expect(spy.starts(of: "yonmoku") == 0, "開始シートで選ぶまで数えない（五目並べと同じ・PR #572）")
        model.resign()
        expectOnePair(spy, gameID: "yonmoku")
        #expect(spy.ends.first?.result == .loss)

        let (services2, spy2) = makeServices()
        let chosen = YonmokuModel(services: services2, cpuDelay: .zero, seed: 7)
        chosen.newGame(humanSide: .black, aiLevel: 2)
        chosen.startPlayIfPending()   // シートが閉じた（開始で閉じても二重に数えない）
        chosen.tap(column: 3)
        chosen.resign()
        expectOnePair(spy2, gameID: "yonmoku")
        #expect(spy2.startLevels == [.hard])
    }

    @Test("線つなぎ: 開いた時点で開始・解を引き終えて終局（1 組・level は盤の大きさ）")
    func tsunagi() {
        let (services, spy) = makeServices()
        let model = TsunagiModel(services: services, size: .small, seed: 3)
        #expect(spy.startLevels == [.beginner])
        for path in model.puzzle.solution {
            model.beginStroke(at: path[0])
            for cell in path.dropFirst() { model.extendStroke(to: cell) }
            model.endStroke()
        }
        #expect(model.isSolved)
        expectOnePair(spy, gameID: "tsunagi")
    }

    @Test("スピード: 速さを選んだ時点で開始・出し切りで終局（自動対戦で 1 組）")
    func speed() {
        let clock = TestClock()
        let (services, spy) = makeServices(clock: clock)
        var current = Date(timeIntervalSince1970: 1_000_000)
        let model = SpeedModel(services: services, seed: 7, now: { current })
        #expect(spy.events.isEmpty, "画面を開いただけでは始まらない（速さのシートから入る）")
        model.start(SpeedSettings(level: .fast))
        #expect(spy.startLevels == [.hard])
        var steps = 0
        while model.phase == .playing, steps < 5000 {
            steps += 1
            if let id = model.humanPlayableIDs.min(), let card = model.humanHand.first(where: { $0.id == id }) {
                let targets = model.playableTargets(for: card)
                model.tapHandCard(card)
                if targets.count > 1 { model.tapPile(0) }
                continue
            }
            guard let wait = model.nextCPUWait() else { break }
            let (s, attos) = wait.components
            current = current.addingTimeInterval(TimeInterval(s) + TimeInterval(attos) / 1e18)
            model.performCPUAction()
        }
        #expect(model.phase == .result)
        expectOnePair(spy, gameID: "speed")
    }

    @Test("オセロ: 開いた時点で開始・投了で終局（loss）")
    func othello() {
        let (services, spy) = makeServices()
        let model = OthelloModel(services: services)
        model.resign()
        expectOnePair(spy, gameID: "othello")
        #expect(spy.ends.first?.result == .loss)
    }

    @Test("ポーカー: 10 回勝負の始めで開始・10 回目の決着で終局（#2551）")
    func poker() {
        let (services, spy) = makeServices()
        let model = PokerModel(services: services)
        #expect(spy.events.isEmpty, "画面を開いただけではラウンドが始まらない")
        model.startGame()
        // 10 回で 1 プレイ（#2551）。
        for _ in 0..<100 where !model.sessionOver {
            switch model.phase {
            case .exchange: model.confirmExchange()
            case .drawn:    model.showdown()
            case .result:   model.nextRound()
            case .idle:     break
            }
        }
        #expect(model.sessionOver)
        expectOnePair(spy, gameID: "poker")
    }

    @Test("神経衰弱: 開いた時点で開始・全ペア成立で終局")
    func concentration() {
        let (services, spy) = makeServices()
        let model = ConcentrationModel(services: services)
        for _ in 0..<model.cards.count where !model.isGameOver {
            let unmatched = model.cards.indices.filter { !model.cards[$0].isMatched }
            guard let first = unmatched.first,
                  let second = unmatched.first(where: {
                      $0 != first && model.cards[$0].symbol == model.cards[first].symbol
                  }) else { break }
            if model.firstFlippedIndex == nil { model.tap(index: first) }
            model.tap(index: second)
        }
        #expect(model.isGameOver)
        expectOnePair(spy, gameID: "concentration")
    }

    @Test("ブラックジャック: 1 回目を配った時点で開始・10 回の合計で 1 回だけ終局（#2552）")
    func blackjack() {
        let (services, spy) = makeServices()
        let model = BlackjackModel(services: services, seed: 2552)
        #expect(spy.events.isEmpty, "配る前は勝負が始まらない")
        model.deal()
        while model.phase == .playerTurn { model.stand() }
        #expect(model.phase == .result)
        #expect(spy.starts(of: "blackjack") == 1)
        #expect(spy.ends(of: "blackjack") == 0, "1 回ごとには終局しない")
        for _ in 0..<20 where !model.matchOver {
            model.nextRound()
            while model.phase == .playerTurn { model.stand() }
        }
        #expect(model.matchOver)
        expectOnePair(spy, gameID: "blackjack")
    }


    @Test("大富豪: 配られた時点で開始・決着で終局")
    func daifugo() async {
        let (services, spy) = makeServices()
        let model = DaifugoModel(services: services, cpuDelay: .zero, seed: 2026)
        #expect(spy.events.isEmpty, "画面を開いただけでは配られない")
        model.startGame()
        for _ in 0..<500 where model.phase == .playing {
            await model.runCPUTurnsIfNeeded()
            guard model.phase == .playing, model.isPlayerTurn else { continue }
            if let play = DaifugoRules.greedyPlay(
                hand: model.playerHand, field: model.field, isRevolution: model.isRevolution
            ) {
                for card in play { model.toggleSelection(card) }
                model.playSelected()
            } else {
                model.pass()
            }
        }
        #expect(model.phase == .result)
        expectOnePair(spy, gameID: "daifugo")
    }

    @Test("いろリレー: 配られた時点で開始・誰かが上がった時点で終局")
    func colorRelay() async {
        let (services, spy) = makeServices()
        let model = ColorRelayModel(services: services, cpuDelay: .zero, seed: 2026)
        #expect(spy.events.isEmpty, "画面を開いただけでは配られない")
        model.startGame()
        for _ in 0..<2_000 where model.phase == .playing {
            await model.runCPUTurnsIfNeeded()
            guard model.phase == .playing, model.isPlayerTurn else { continue }
            if model.isPlayerPenalized {
                model.takePenalty()
            } else if let id = model.playableCardIDs.first,
                      let card = model.playerHand.first(where: { $0.id == id }) {
                model.toggleSelection(card)
                model.playSelected(color: card.isWild ? .red : nil)
            } else if model.canDraw {
                model.drawCard()
            } else {
                model.endTurn()
            }
        }
        #expect(model.phase == .result)
        expectOnePair(spy, gameID: "colorrelay")
    }

    @Test("四人打ち麻雀: 東風戦 1 回が 1 プレイ（局ごとには数えない）")
    func mahjongFourPlayer() async {
        let (services, spy) = makeServices()
        let model = MahjongModel(services: services, cpuDelay: .zero, seed: 4649)
        #expect(spy.events.isEmpty, "画面を開いただけでは配られない")
        model.startGame()
        await playMahjongFourPlayer(model)
        #expect(model.phase == .gameResult)
        // 東 4 局まで進んでも、開始と終局は東風戦ごとに 1 組だけ。
        expectOnePair(spy, gameID: "mahjong4")
    }

    @Test("麻雀ソリティア: 盤が配られた時点で開始・取り切りで終局（win）")
    func mahjongSolitaire() {
        let (services, spy) = makeServices()
        let model = MahjongSolitaireModel(services: services, seed: 909)
        for pair in model.solution {
            model.tap(pair[0])
            model.tap(pair[1])
        }
        #expect(model.phase == .won)
        expectOnePair(spy, gameID: "mahjong")
        #expect(spy.ends.first?.result == .win)
    }

    @Test("麻雀ソリティア: 手詰まりで「最初から」は終局を記録せず、次の盤が新しい1プレイになる（#240）")
    func mahjongGiveUpAndRestart() {
        let (services, spy) = makeServices()
        let model = MahjongSolitaireModel(services: services, seed: 910)
        model.giveUpAndRestart()
        #expect(spy.starts(of: "mahjong") == 2, "諦めた回 + 配り直した回")
        // 捨てた盤面は「＋からの配り直し」と同じ扱いにした（#240）。取り切らずに終わった局は
        // どちらの経路でも game_end を出さない。
        #expect(spy.ends(of: "mahjong") == 0)
    }

    @Test("数独: 盤が生成された時点で開始・全マス埋めて終局（win）")
    func sudoku() async {
        let (services, spy) = makeServices()
        let model = SudokuModel(services: services, seed: 2026)
        #expect(spy.events.isEmpty, "画面を開いただけでは出題されない")
        await model.newGame(difficulty: .easy)
        for index in 0..<81 where model.board[index] == 0 {
            if model.selected != index { model.select(index: index) }
            model.enter(digit: model.solution[index])
        }
        #expect(model.state == .cleared)
        expectOnePair(spy, gameID: "sudoku")
        #expect(spy.ends.first?.result == .win)
    }

    @Test("数独: 生成中に新規ゲームを重ねても game_start は1回だけ")
    func sudokuNewGameIsNotReentrant() async {
        let (services, spy) = makeServices()
        let model = SudokuModel(services: services, seed: 4242)
        async let first: Void = model.newGame(difficulty: .hard)
        async let second: Void = model.newGame(difficulty: .easy)
        _ = await (first, second)
        #expect(model.state == .playing)
        #expect(spy.starts(of: "sudoku") == 1, "2本目の生成は弾かれる（1プレイ1組を崩さない）")
    }

    @Test("2回続けて遊ぶと2組になる（「新しいゲーム」）")
    func twoPlaysInARow() {
        let (services, spy) = makeServices()
        let model = GomokuModel(services: services)
        model.resign()
        model.newGame(humanSide: .black, aiLevel: 1)
        model.resign()
        #expect(spy.starts(of: "gomoku") == 2)
        #expect(spy.ends(of: "gomoku") == 2)
    }
}

// MARK: - 送信データの範囲

@Suite("送信データの範囲")
@MainActor
struct AnalyticsPayloadScopeTests {

    @Test("スコアを持つゲームでも、送るのは勝敗と経過秒だけ（点数の生値を送らない）")
    func scoresAreNotSent() {
        let (services, spy) = makeServices()
        let model = Game2048Model(services: services)
        outer: for _ in 0..<3000 {
            for direction in Direction.allCases {
                model.move(direction)
                if model.gameOver { break outer }
            }
        }
        #expect(model.score > 0, "点数は付いている")
        let keys = spy.events.flatMap { Array($0.parameters.keys) }
        #expect(Set(keys) == ["game_id", "result", "duration_sec"])
        // 点数がどのパラメータにも現れないことを値でも確かめる。
        let ints = spy.events.flatMap { $0.parameters.values }.compactMap { value -> Int? in
            if case let .int(number) = value { return number } else { return nil }
        }
        #expect(ints.allSatisfy { $0 != model.score }, "スコアと同じ整数を送っていない")
    }
}

/// 四人打ち麻雀: 常に自摸切り・和了できるときは必ず和了する方針で東風戦を最後まで進める。
/// CPU の間合いは 0 なので実時間は待たない。
@MainActor
private func playMahjongFourPlayer(_ model: MahjongModel, rejectOnce: Bool = false) async {
    var didReject = !rejectOnce
    var guardCount = 0
    while model.phase != .gameResult, guardCount < 800 {
        guardCount += 1
        switch model.phase {
        case .playing:
            if model.currentPlayer == MahjongModel.humanIndex, let drawn = model.drawnTile {
                if !didReject {
                    didReject = true
                    // 手牌にもツモ牌にも無い牌を指定すると拒否される（警告の発火を確かめる）。
                    let absent = MahjongTileOrder.all.first {
                        model.playerHand.count(of: $0) == 0 && $0 != drawn
                    }
                    if let absent { model.discard(absent) }
                }
                if model.canDeclareTsumo {
                    model.declareTsumo()
                } else {
                    model.discard(drawn)
                }
            } else {
                await model.runCPUTurnsIfNeeded()
            }
        case .ronOffer:
            model.declareRon()
        case .callOffer:
            // この通しテストは「常に自摸切り」の方針なので鳴かない。
            model.declineCall()
        case .handResult:
            model.advanceToNextHand()
        case .idle, .gameResult:
            return
        }
    }
}

/// 花札こいこい（#495）で 1 試合を決着まで通す。人間側は「出せる先頭の札」を出し、
/// 取れる札の先頭を取り、CPU の番は進めて、決着まで遊ぶ（カードしりとり）。
@MainActor
private func playShiritori(_ model: ShiritoriModel, quota: ShiritoriQuota = .normal) async {
    model.startGame(quota: quota)
    for _ in 0..<60 where model.phase == .playing {
        if model.isPlayerTurn {
            guard let move = ShiritoriRules.moves(slots: model.slots, after: model.requiredTail ?? "ん").first else { break }
            model.select(move.slot)
        } else {
            await model.runCPUTurnIfNeeded()
        }
    }
}

/// こいこいは聞かれたらあがる。CPU は製品コードと同じ `HanafudaAI`。
@MainActor
private func playHanafudaMatch(_ services: GameServices, seed: UInt64 = 4649, rounds: Int = 6) -> HanafudaModel {
    let model = HanafudaModel(services: services, cpuDelay: .zero, seed: seed)
    model.startMatch(options: HanafudaOptions(rounds: rounds))
    for _ in 0..<2000 {
        switch model.phase {
        case .matchResult, .idle:
            return model
        case .roundResult:
            model.advanceAfterRound()
        case .koiKoiPrompt:
            if model.canStop { model.declareStop() } else { model.declareKoiKoi() }
        case .playing:
            if let selection = model.selection {
                model.chooseFieldCard(selection.candidates[0])
            } else if model.turn == .human {
                guard let card = model.humanHand.first(where: { model.canPlay($0) }) else { return model }
                model.play(card)
            } else {
                model.stepCPU()
            }
        }
    }
    return model
}

// MARK: - 開始シートと level（#500 / PR #572 の CodeRabbit 指摘）

@Suite("開始シートを出すゲームの level")
@MainActor
struct StartSheetLevelTests {

    /// 開始シート（強さを選ぶ画面）は「中断データが無いこと」で出る。**その時点ではまだ強さが
    /// 選ばれていない**ので、`init` では数えない（#1372）。シートで開始すれば `newGame` が選んだ強さ付きで
    /// 1 回数え、シートを閉じただけなら `startPlayIfPending` が強さ無しで 1 回数える。
    /// 以前は `init` で先に数えていて、1 局が 2 回 `game_start` になっていた。
    @Test("シートが開く局は init では数えず、閉じたときに level 無しで 1 回だけ数える")
    func initialStartIsDeferredUntilSheetCloses() {
        for make in [
            { (services: GameServices) in
                let m = ShogiGameModel(services: services); return { m.startPlayIfPending() } },
            { (services: GameServices) in
                let m = ChessGameModel(services: services); return { m.startPlayIfPending() } },
            { (services: GameServices) in
                let m = GoModel(services: services); return { m.startPlayIfPending() } },
            { (services: GameServices) in
                let m = GomokuModel(services: services); return { m.startPlayIfPending() } },
        ] as [(GameServices) -> () -> Void] {
            let (services, spy) = makeServices()
            let dismissSheet = make(services)
            #expect(spy.starts.isEmpty, "開いただけでは数えない")
            dismissSheet()
            dismissSheet()
            #expect(spy.starts.count == 1, "閉じたときに 1 回だけ")
            #expect(spy.startLevels == [nil], "選ばれていない強さを送らない: \(spy.starts)")
        }
        let (services, spy) = makeServices()
        _ = OthelloModel(services: services)
        #expect(spy.starts.count == 1)
        #expect(spy.startLevels == [nil])
    }

    @Test("シートで選んだ強さは、その対局の game_start に載る")
    func chosenLevelIsSentOnNewGame() {
        let (shogiServices, shogiSpy) = makeServices()
        let shogi = ShogiGameModel(services: shogiServices)
        shogi.newGame(aiLevel: 2)
        #expect(shogiSpy.startLevels == [.hard], "0 始まりの 2 は最上位ではなく hard・1 局 1 回（#1372）")

        let (goServices, goSpy) = makeServices()
        let go = GoModel(services: goServices)
        go.newGame(level: .easy)
        #expect(goSpy.startLevels == [.beginner])

        let (othelloServices, othelloSpy) = makeServices()
        let othello = OthelloModel(services: othelloServices)
        othello.newGame(aiLevel: 0)
        #expect(othelloSpy.startLevels == [nil, .beginner])

        // #1174 で足した「入門」（-1）も、その段のまま載る（「ガチ」は v1.1.6 で一旦見送り）。
        let (noviceServices, noviceSpy) = makeServices()
        OthelloModel(services: noviceServices).newGame(aiLevel: CPUStrength.novice.rawValue)
        #expect(noviceSpy.startLevels == [nil, .novice])
    }

    /// リザルトの「階段」（#722）は花札だけ開始シートを通らず `restartMatch` で始め直す。
    /// 強さを差し替える前に `game_start` を送ると、上げる前の段で数えてしまう。
    @Test("花札の階段は勧めた強さで始め直し、その強さを game_start に載せる")
    func hanafudaLadderRestartCarriesNewLevel() {
        let (services, spy) = makeServices()
        let model = playHanafudaMatch(services)
        #expect(model.phase == .matchResult, "前提: 試合が決着している")
        #expect(model.options.difficulty == .normal)

        let sentBeforeRestart = spy.startLevels.count
        model.restartMatch(difficulty: .hard)

        // 末尾だけ見ると、変更前の強さでも送ってから変更後を送る実装を見逃す。
        #expect(Array(spy.startLevels.dropFirst(sentBeforeRestart)) == [.hard],
                "始め直しの game_start は変更後の強さで 1 回だけ")
        #expect(model.options.difficulty == .hard)
        #expect(model.options.rounds == 6, "局数は前の試合のものを引き継ぐ")
        #expect(model.phase != .matchResult)
    }
}

// MARK: - チャリンコおじさんの離脱（#500 / PR #572 の CodeRabbit 指摘）

@Suite("走行を捨てた離脱")
@MainActor
struct RunnerQuitTests {

    /// このゲームの中断データはステージ番号とベストタイムの控えで、**決着後も消さない**
    /// （消すと全ステージの記録が失われる）。走行そのものは復元せず必ずステージの頭から
    /// 始まるため、`snapshots.exists` を素直に読むと走行を捨てた離脱が永久に記録されない。
    @Test("走り出したあと画面を離れると quit が出る（中断データは在るが走行は戻らない）")
    func leavingMidRunIsQuit() {
        let store = MemorySnapshotStore()
        let (services, spy) = makeServices(snapshots: store)
        let model = RunnerModel(services: services)
        model.press()   // ready → running

        #expect(store.exists(for: RunnerModel.gameID), "前提: 中断データは保存されている")
        services.gameDidLeave(gameID: RunnerModel.gameID)

        #expect(spy.ends.map(\.result) == [.quit])
        #expect(spy.quits(of: RunnerModel.gameID) == 1)
    }

    /// #796: ミスは `game_end` を出さないが原因を覚えておき、離脱（quit）に「最後のミスの原因」として載る。
    /// 1 面の最初の障害は穴なので、跳ばずに走ればミスの原因は `pit`。
    @Test("ミスしてから画面を離れると quit に cause（最後のミスの原因）が付く")
    func leavingAfterAMissCarriesTheCause() {
        let (services, spy) = makeServices()
        let model = RunnerModel(services: services)
        failCurrentStage(model)
        #expect(model.phase == .failed)
        #expect(spy.ends.isEmpty, "ミスでは終局しない")
        services.gameDidLeave(gameID: RunnerModel.gameID)
        let end = spy.events.last
        guard case let .gameEnd(_, result, _, _, cause, _, _, _, _, _, _, _)? = end else { Issue.record("game_end が無い"); return }
        #expect(result == .quit)
        #expect(cause == .pit)
    }

    @Test("ミスせずクリアすると game_end に cause は付かない")
    func clearingWithoutAMissHasNoCause() {
        let (services, spy) = makeServices()
        let model = RunnerModel(services: services, startingAt: 1)
        autoPlayCurrentStage(model)
        guard case let .gameEnd(_, result, _, _, cause, _, _, _, _, _, _, _)? = spy.events.last else { Issue.record("game_end が無い"); return }
        #expect(result == .win)
        #expect(cause == nil)
        // 次のプレイへ持ち越さない: 2 面でミスして離れると、2 面の死因だけが載る。
        model.advanceToNextStage()
        failCurrentStage(model)
        services.gameDidLeave(gameID: RunnerModel.gameID)
        guard case let .gameEnd(_, result2, _, _, cause2, _, _, _, _, _, _, _)? = spy.events.last else { Issue.record("game_end が無い"); return }
        #expect(result2 == .quit)
        #expect(cause2 == .pit)
    }

    /// #2848: ミスの回数・最後の地点（5 刻みの進行率）が `game_end` に載り、ミス直後の離脱は `exit` で分かれる。
    @Test("ミスして走り直さず離れると quit に miss_count / miss_at / exit=after_miss が付く")
    func quitAfterMissCarriesMissSummary() {
        let (services, spy) = makeServices()
        let model = RunnerModel(services: services)
        failCurrentStage(model)
        services.gameDidLeave(gameID: RunnerModel.gameID)
        guard case let .gameEnd(_, result, _, _, _, _, _, _, misses, _, _, _)? = spy.events.last
        else { Issue.record("game_end が無い"); return }
        #expect(result == .quit)
        #expect(misses?.count == 1)
        #expect(misses?.exit == .afterMiss)
        #expect((misses?.lastAtPercent ?? -1) % 5 == 0)
        let parameters = spy.events.last?.parameters ?? [:]
        #expect(parameters["miss_count"] == .int(1))
        #expect(parameters["exit"] == .string("after_miss"))
        #expect(parameters["miss_at"] != nil)
    }

    @Test("ミスを挽回してクリアすると win に miss_count が付き、exit は付かない")
    func winAfterRetryCarriesMissCountWithoutExit() {
        let (services, spy) = makeServices()
        let model = RunnerModel(services: services)
        failCurrentStage(model)
        model.retryStage()
        failCurrentStage(model)
        model.retryStage()
        autoPlayCurrentStage(model)
        guard case let .gameEnd(_, result, _, _, _, _, _, _, misses, _, _, _)? = spy.events.last
        else { Issue.record("game_end が無い"); return }
        #expect(result == .win)
        #expect(misses?.count == 2)
        #expect(misses?.exit == nil)
        #expect(spy.events.last?.parameters["exit"] == nil)
    }

    @Test("ミスの無いプレイの game_end に miss_count / miss_at / exit は付かない")
    func noMissNoMissParameters() {
        let parameters = AnalyticsEvent.gameEnd(gameID: "runner", result: .win, durationSec: 3).parameters
        #expect(parameters["miss_count"] == nil)
        #expect(parameters["miss_at"] == nil)
        #expect(parameters["exit"] == nil)
        #expect(AnalyticsMissSummary(count: 0, lastAtPercent: 47, exit: nil).count == 1)
        #expect(AnalyticsMissSummary(count: 1, lastAtPercent: 47, exit: nil).lastAtPercent == 45)
        #expect(AnalyticsMissSummary(count: 1, lastAtPercent: 400, exit: nil).lastAtPercent == 100)
    }

    /// #2848: クリアした面の画面を、次へも「もう一度」も押さずに離れたときだけ `clear_exit`。
    @Test("クリア直後に離れると clear_exit が 1 回出る。次の面へ進めば出ない")
    func clearExitOnlyWhenLeavingAfterClear() {
        let (services, spy) = makeServices()
        let model = RunnerModel(services: services, startingAt: 1)
        autoPlayCurrentStage(model)
        model.advanceToNextStage()
        failCurrentStage(model)
        services.gameDidLeave(gameID: RunnerModel.gameID)
        #expect(!spy.events.contains { if case .clearExit = $0 { return true } else { return false } },
                "次の面へ進んだあとのミス離脱は clear_exit ではない")

        let (services2, spy2) = makeServices()
        let model2 = RunnerModel(services: services2, startingAt: 1)
        autoPlayCurrentStage(model2)
        services2.gameDidLeave(gameID: RunnerModel.gameID)
        services2.gameDidLeave(gameID: RunnerModel.gameID)
        let exits = spy2.events.compactMap { event -> [String: AnalyticsValue]? in
            if case .clearExit = event { return event.parameters } else { return nil }
        }
        #expect(exits.count == 1)
        #expect(exits.first?["game_id"] == .string(RunnerModel.gameID))
        #expect(exits.first?["level"] == .string("stage-1"))
        #expect(AnalyticsEvent.clearExit(gameID: "runner", level: .stage(1)).name == "clear_exit")
    }

    @Test("走り出す前に離れても quit は出ない")
    func leavingBeforeRunningIsNotQuit() {
        let (services, spy) = makeServices()
        _ = RunnerModel(services: services)
        services.gameDidLeave(gameID: RunnerModel.gameID)

        #expect(spy.ends.isEmpty, "1 歩も走っていない走行は捨てても離脱にならない")
        // ハブから画面を開いただけでは `game_start` も出ない（#1064）。数えるのは面を選んで
        // 始めたとき（`newGame*`）と走り出したとき（`beginRun`）で、開いて戻るだけなら 0 本 0 本。
        #expect(spy.starts.isEmpty)
    }
}

// MARK: - game_start の遊び込み具合（#1195）

@Suite("game_start の遊び込み具合（#1195）")
@MainActor
struct GameStartEngagementTests {
    private func makeLog(_ suite: String) -> PlayLog {
        let name = "asobiba.analytics.engagement.\(suite)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return PlayLog(defaults: defaults)
    }

    @Test("パラメータは engagement を渡したときだけ出て、初めてのゲームでは経過日数の鍵が出ない")
    func parameterShape() {
        #expect(AnalyticsEvent.gameStart(gameID: "2048").parameters == ["game_id": .string("2048")])

        let first = AnalyticsEvent.gameStart(
            gameID: "2048", engagement: AnalyticsEngagement(playCount: 0, daysSinceLastPlay: nil))
        #expect(first.parameters == ["game_id": .string("2048"), "play_count": .int(0)])

        let again = AnalyticsEvent.gameStart(
            gameID: "2048", level: .hard, engagement: AnalyticsEngagement(playCount: 7, daysSinceLastPlay: 3))
        #expect(again.parameters == [
            "game_id": .string("2048"), "level": .string("hard"),
            "play_count": .int(7), "days_since_last_play": .int(3),
        ])
        #expect(AnalyticsEngagement(playCount: -1, daysSinceLastPlay: -2)
            == AnalyticsEngagement(playCount: 0, daysSinceLastPlay: 0), "時計の巻き戻しで負の値を送らない")
    }

    @Test("PlayLog の通算回数と最終プレイからの経過日数が game_start に載る")
    func startCarriesPlayLogEngagement() {
        let log = makeLog("start")
        let clock = TestClock()
        let spy = SpyAnalyticsService()
        let analytics = GameAnalytics(
            service: spy, allowedGameIDs: ["2048", "sudoku"], now: { clock.now },
            engagement: { gameID, now in log.engagement(gameID: gameID, now: now) }
        )

        analytics.startPlay(gameID: "2048")
        #expect(spy.events.first == .gameStart(
            gameID: "2048", engagement: AnalyticsEngagement(playCount: 0, daysSinceLastPlay: nil)))

        // 2 回決着して 3 日 + 半日あける（区分が違っても 1 ゲームとして合算する）。
        log.recordResult(gameID: "2048", outcome: .win, score: GameScore(variant: "a"), at: clock.now)
        log.recordResult(gameID: "2048", outcome: .loss, score: GameScore(variant: "b"), at: clock.now)
        clock.advance(3.5 * 86_400)
        analytics.restartPlay(gameID: "2048")
        #expect(spy.events.last == .gameStart(
            gameID: "2048", engagement: AnalyticsEngagement(playCount: 2, daysSinceLastPlay: 3)))

        // 別のゲームの記録は混ざらない。
        analytics.startPlay(gameID: "sudoku")
        #expect(spy.events.last == .gameStart(
            gameID: "sudoku", engagement: AnalyticsEngagement(playCount: 0, daysSinceLastPlay: nil)))
    }
}

// MARK: - 手つかずの中断データを開き直した回（#2161）

@Suite("手つかずの中断データを開き直した回の game_start / game_end（#2161）")
@MainActor
struct UntouchedSnapshotReopenTests {

    /// 本番と同じく、離脱の判定にハブの「続きから」と同じ `hasResumableSnapshot` を使う（#1847）。
    private func makeHubServices(
        snapshots: SnapshotStore, modules: [GameModule]
    ) -> (GameServices, SpyAnalyticsService) {
        let (analytics, spy) = makeAnalytics(enabled: true, clock: TestClock())
        let services = GameServices(
            snapshots: snapshots, ads: NoopAdService(), analytics: analytics,
            isResumable: { id, store in
                modules.first { $0.id == id }?.hasResumableSnapshot(in: store) ?? false
            }
        )
        return (services, spy)
    }

    /// `HubView` が画面を出したあとに呼ぶ経路（`gameScreenDidAppear`）を再現する。
    private func appear(_ module: GameModule, _ services: GameServices, _ snapshots: SnapshotStore) {
        services.gameScreenDidAppear(
            gameID: module.id, hasUntouchedSnapshot: module.hasUntouchedSnapshot(in: snapshots),
            playClass: module.untouchedSnapshotPlayClass(in: snapshots)
        )
    }

    /// 最後の `game_start` の `mode`（#3225）。
    private func lastStartMode(_ spy: SpyAnalyticsService) -> AnalyticsMode? {
        spy.events.reversed().lazy.compactMap { event -> AnalyticsMode?? in
            if case let .gameStart(_, _, mode, _, _) = event { return .some(mode) } else { return nil }
        }.first ?? nil
    }

    /// 最後の `game_end` の `mode`（#3225）。
    private func lastEndMode(_ spy: SpyAnalyticsService) -> AnalyticsMode? {
        spy.events.reversed().lazy.compactMap { event -> AnalyticsMode?? in
            if case let .gameEnd(_, _, _, mode, _, _, _, _, _, _, _, _) = event { return .some(mode) } else { return nil }
        }.first ?? nil
    }

    @Test("2048: 動かさずに戻って開き直し、遊び切ると 2 回目にも game_start と game_end が 1 回ずつ付く")
    func game2048() {
        let snapshots = MemorySnapshotStore()
        let module = Game2048Module()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        _ = Game2048Model(services: services)
        appear(module, services, snapshots)
        services.gameDidLeave(gameID: "2048")
        #expect(spy.starts(of: "2048") == 1)
        #expect(module.hasUntouchedSnapshot(in: snapshots), "前提: 初期盤の保存が残っている")
        #expect(!module.hasResumableSnapshot(in: snapshots))

        let reopened = Game2048Model(services: services)
        appear(module, services, snapshots)
        appear(module, services, snapshots)
        outer: for _ in 0..<3000 {
            for direction in Direction.allCases {
                reopened.move(direction)
                if reopened.gameOver { break outer }
            }
        }
        #expect(reopened.gameOver)
        #expect(spy.starts(of: "2048") == 2, "2 回目のプレイにも game_start が付く（二重にはならない）")
        #expect(spy.ends(of: "2048") == 1, "2 回目のプレイの game_end が付く")
    }

    @Test("将棋: 1 手も指さずに戻って開き直し、そのまま遊ぶと game_start / game_end が付く")
    func shogi() {
        let snapshots = MemorySnapshotStore()
        let module = ShogiModule()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        let first = ShogiGameModel(services: services)
        first.newGame(aiLevel: 1)
        services.gameDidLeave(gameID: "shogi")
        #expect(module.hasUntouchedSnapshot(in: snapshots), "前提: 0 手の保存が残っている")
        #expect(!module.hasResumableSnapshot(in: snapshots))
        let startsBefore = spy.starts(of: "shogi")

        let reopened = ShogiGameModel(services: services)
        appear(module, services, snapshots)
        reopened.resign()
        #expect(spy.starts(of: "shogi") == startsBefore + 1)
        #expect(spy.ends(of: "shogi") == 1)
    }

    @Test("ナンプレ: 手つかずの盤を開き直した回の game_start / game_end に level が付く（#3225）")
    func sudokuKeepsLevelOnReopen() async {
        let snapshots = MemorySnapshotStore()
        let module = SudokuModule()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        let first = SudokuModel(services: services, seed: 1)
        await first.newGame(difficulty: .hard)
        let hard = spy.startLevels.last ?? nil
        #expect(hard != nil, "前提: 新規開始は level を送る")
        services.gameDidLeave(gameID: "sudoku")
        #expect(module.hasUntouchedSnapshot(in: snapshots))

        let reopened = SudokuModel(services: services, seed: 1)
        appear(module, services, snapshots)
        #expect(spy.startLevels.last == .some(hard), "開き直した回の game_start に復元した盤の level が付く")
        reopened.giveUp()
        #expect(spy.endLevels.last == .some(hard), "game_end にも同じ level が付く")
    }

    @Test("将棋: 駒落ちの手つかずの盤を開き直した回の game_start / game_end に level と mode が付く（#3225）")
    func shogiKeepsModeOnReopen() {
        let snapshots = MemorySnapshotStore()
        let module = ShogiModule()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        let first = ShogiGameModel(services: services)
        first.newGame(aiLevel: 3, handicap: .rook, dropper: .cpu)
        let level = spy.startLevels.last ?? nil
        #expect(level != nil)
        #expect(lastStartMode(spy) == .rookCPU, "前提: 新規開始は mode を送る")
        services.gameDidLeave(gameID: "shogi")
        #expect(module.hasUntouchedSnapshot(in: snapshots), "前提: CPU の初手だけの保存が残っている")

        let reopened = ShogiGameModel(services: services)
        appear(module, services, snapshots)
        #expect(spy.startLevels.last == .some(level))
        #expect(lastStartMode(spy) == .rookCPU)
        reopened.resign()
        #expect(spy.endLevels.last == .some(level))
        #expect(lastEndMode(spy) == .rookCPU)
    }

    @Test("level / mode を持たない 2048 は従来どおり何も付かない（#3225）")
    func game2048HasNoPlayClass() {
        let snapshots = MemorySnapshotStore()
        let module = Game2048Module()
        _ = Game2048Model(services: makeHubServices(snapshots: snapshots, modules: [module]).0)
        #expect(module.untouchedSnapshotPlayClass(in: snapshots) == PlayClass())
    }

    /// `hasUntouchedSnapshot` を実装する Module は、`untouchedSnapshotPlayClass` も実装する（#3225）。
    /// 区分（level / mode）を持つゲームが実装し忘れると、開き直した回の計測から区分が落ちる。
    /// **ソースを走査**して見張る。持たなくてよいのは、`level` も `mode` も送らないゲームだけ。
    @Test("hasUntouchedSnapshot を実装する Module は untouchedSnapshotPlayClass も実装している")
    func untouchedImpliesPlayClass() throws {
        let exempt: [String: String] = [
            "Game2048Module.swift": "level も mode も送らない",
            "FifteenModule.swift": "同上",
            "DiceComboModule.swift": "同上",
        ]
        let sources = SourceScan.packageRoot.appendingPathComponent("Sources")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var checked = 0
        for case let url as URL in files where url.lastPathComponent.hasSuffix("Module.swift") {
            let text = try String(contentsOf: url, encoding: .utf8)
            guard text.contains("public func hasUntouchedSnapshot(") else { continue }
            checked += 1
            let name = url.lastPathComponent
            let hasPlayClass = text.contains("public func untouchedSnapshotPlayClass(")
            if exempt[name] != nil {
                #expect(!hasPlayClass, "\(name) は免除表にあるのに実装している。表から外す")
            } else {
                #expect(hasPlayClass, "\(name) が untouchedSnapshotPlayClass を実装していない（#3225）")
            }
        }
        #expect(checked >= 15, "走査が空振りしていないこと（見つかった Module: \(checked)）")
    }

    @Test("五目並べ: 1 手も打たずに戻って開き直し、そのまま遊ぶと game_start / game_end が付く")
    func gomoku() {
        let snapshots = MemorySnapshotStore()
        let module = GomokuModule()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        let first = GomokuModel(services: services)
        first.newGame(humanSide: .black, aiLevel: 1)
        services.gameDidLeave(gameID: "gomoku")
        #expect(module.hasUntouchedSnapshot(in: snapshots), "前提: 0 手の保存が残っている")
        let startsBefore = spy.starts(of: "gomoku")

        let reopened = GomokuModel(services: services)
        appear(module, services, snapshots)
        reopened.resign()
        #expect(spy.starts(of: "gomoku") == startsBefore + 1)
        #expect(spy.ends(of: "gomoku") == 1)
    }

    @Test("ブロック崩し: 1 面の頭で動かさずに戻って開き直すと、2 回目にも game_start が付く（#2301）")
    func blocks() {
        let snapshots = MemorySnapshotStore()
        let module = BlocksModule()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        _ = BlocksModel(services: services)
        services.gameDidLeave(gameID: "blocks")
        #expect(module.hasUntouchedSnapshot(in: snapshots), "前提: 初期盤の保存が残っている")
        #expect(!module.hasResumableSnapshot(in: snapshots))
        let startsBefore = spy.starts(of: "blocks")

        _ = BlocksModel(services: services)
        appear(module, services, snapshots)
        appear(module, services, snapshots)
        #expect(spy.starts(of: "blocks") == startsBefore + 1, "二重にはならない")
    }

    @Test("神経衰弱: 一枚もめくらずに戻って開き直すと、2 回目にも game_start が付く（#2301）")
    func concentration() {
        let snapshots = MemorySnapshotStore()
        let module = ConcentrationModule()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        let first = ConcentrationModel(services: services)
        first.newGame(pairCount: .medium, cpuLevel: .normal)
        services.gameDidLeave(gameID: "concentration")
        #expect(module.hasUntouchedSnapshot(in: snapshots), "前提: 手つかずの保存が残っている")
        #expect(!module.hasResumableSnapshot(in: snapshots))
        let startsBefore = spy.starts(of: "concentration")

        _ = ConcentrationModel(services: services)
        appear(module, services, snapshots)
        appear(module, services, snapshots)
        #expect(spy.starts(of: "concentration") == startsBefore + 1, "二重にはならない")
    }

    /// 最後の `game_end` の `hints_used`（無ければ nil = 鍵ごと送らない）。
    private func lastEndHints(_ spy: SpyAnalyticsService) -> Int? {
        let ends = spy.events.filter { if case .gameEnd = $0 { return true } else { return false } }
        guard case let .int(value)? = ends.last?.parameters["hints_used"] else { return nil }
        return value
    }

    @Test("15パズル: 動かさずヒントだけ使って戻り、開き直して離れると game_end の hints_used に前の回の分が載る（#3467）")
    func fifteenHintsCarryOver() {
        let snapshots = MemorySnapshotStore()
        let module = FifteenModule()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        let first = FifteenModel(services: services, seed: 1)
        first.requestHint()
        let remainingBefore = FifteenModel(services: nil, seed: 1).hintsRemaining
        #expect(first.hintsRemaining == remainingBefore - 1, "前提: ヒントを 1 回使った")
        services.gameDidLeave(gameID: module.id)
        #expect(module.hasUntouchedSnapshot(in: snapshots), "前提: 0 手の保存が残っている")

        _ = FifteenModel(services: services, seed: 1)
        appear(module, services, snapshots)
        services.gameDidProgress(gameID: module.id)
        services.gameDidLeave(gameID: module.id)
        #expect(lastEndHints(spy) == 1)
    }

    @Test("手つかずの盤で使ったヒントは、開き直した回の game_end に持ち越す。新しい盤・使っていない回には持ち越さない（#3467）")
    func hintsCarryOverIsScopedToUntouchedReopen() {
        // 将棋・チェス・囲碁・オセロ・15パズル・五目並べ。いずれも共通部品（GameAnalytics）の同じ経路を通る。
        for id in ["shogi", "chess", "go", "othello", "fifteen", "gomoku"] {
            let (analytics, spy) = makeAnalytics()
            let services = GameServices(
                snapshots: MemorySnapshotStore(), ads: NoopAdService(), analytics: analytics,
                isResumable: { _, _ in false }
            )
            // 1 回目: 手を指さずヒントを 2 回使って離れる。
            services.gameDidStart(gameID: id)
            services.gameDidUseHint(gameID: id)
            services.gameDidUseHint(gameID: id)
            services.gameDidLeave(gameID: id)
            // 2 回目: 手つかずの保存を開き直し、ヒントをもう 1 回使って指す → 離れる。
            services.gameScreenDidAppear(gameID: id, hasUntouchedSnapshot: true)
            services.gameDidUseHint(gameID: id)
            services.gameDidProgress(gameID: id)
            services.gameDidLeave(gameID: id)
            #expect(lastEndHints(spy) == 3, "\(id): 前の回の 2 回と今回の 1 回")

            // 3 回目: 保存が無い（新しい盤）。前の回のヒントは持ち越さない。
            services.gameDidStart(gameID: id)
            services.gameScreenDidAppear(gameID: id, hasUntouchedSnapshot: false)
            services.gameDidProgress(gameID: id)
            services.gameDidLeave(gameID: id)
            #expect(lastEndHints(spy) == nil, "\(id): 新しい盤には持ち越さない")
        }
    }

    @Test("花札: 配っただけで戻って開き直し、投了すると game_start / game_end が付く（#2301）")
    func hanafuda() {
        let snapshots = MemorySnapshotStore()
        let module = HanafudaModule()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        let first = HanafudaModel(services: services, cpuDelay: .zero, seed: 1)
        first.startMatch(options: HanafudaOptions(rounds: 3))
        services.gameDidLeave(gameID: "hanafuda")
        #expect(module.hasUntouchedSnapshot(in: snapshots), "前提: 配っただけの保存が残っている")
        #expect(!module.hasResumableSnapshot(in: snapshots))
        let startsBefore = spy.starts(of: "hanafuda")

        let reopened = HanafudaModel(services: services, cpuDelay: .zero, seed: 1)
        appear(module, services, snapshots)
        reopened.resign()
        #expect(spy.starts(of: "hanafuda") == startsBefore + 1)
        #expect(spy.ends(of: "hanafuda") == 1)
    }

    @Test("ナンプレ: 1 マスも入れずに戻って開き直し、諦めると game_start / game_end が付く（#2301）")
    func sudoku() async {
        let snapshots = MemorySnapshotStore()
        let module = SudokuModule()
        let (services, spy) = makeHubServices(snapshots: snapshots, modules: [module])

        let first = SudokuModel(services: services, seed: 1)
        await first.newGame(difficulty: .easy)
        services.gameDidLeave(gameID: "sudoku")
        #expect(module.hasUntouchedSnapshot(in: snapshots), "前提: 出題直後の保存が残っている")
        #expect(!module.hasResumableSnapshot(in: snapshots))
        let startsBefore = spy.starts(of: "sudoku")

        let reopened = SudokuModel(services: services, seed: 1)
        appear(module, services, snapshots)
        reopened.giveUp()
        #expect(spy.starts(of: "sudoku") == startsBefore + 1)
        #expect(spy.ends(of: "sudoku") == 1)
    }

    /// `hasResumableSnapshot` を持つ `GameModule` は `hasUntouchedSnapshot` も持つ（#2301）。
    /// 片方だけだと、手つかずの盤を開き直した回の計測が欠ける（#2161）。**ソースを走査**して見張る。
    /// 持たなくてよいのは、中断データの形から「手つかず」が起こらないものだけ（理由は表のとおり）。
    @Test("hasResumableSnapshot を実装する Module は hasUntouchedSnapshot も実装している")
    func resumableImpliesUntouched() throws {
        let exempt: [String: String] = [
            "BlackjackModule.swift": "1 回目を配る前は保存しない（game_start は配った時点で数える・#2552）",
            "PokerModule.swift": "同上（局を持たない .idle の保存）",
            "HanoiModule.swift": "手つかずの盤はそもそも保存しない（#1847）",
            "CatPuzzleModule.swift": "同上（印の無い盤は保存しない・#2250）",
            "CatJamModule.swift": "同上（手数 0 の盤は保存しない・#3580）",
            "CatSlideModule.swift": "同上（手数 0 の盤は続きにならない・#3580）",
        ]
        let sources = SourceScan.packageRoot.appendingPathComponent("Sources")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var checked = 0
        for case let url as URL in files where url.lastPathComponent.hasSuffix("Module.swift") {
            let text = try String(contentsOf: url, encoding: .utf8)
            guard text.contains("public func hasResumableSnapshot(") else { continue }
            checked += 1
            let name = url.lastPathComponent
            let hasUntouched = text.contains("public func hasUntouchedSnapshot(")
            if exempt[name] != nil {
                #expect(!hasUntouched, "\(name) は免除表にあるのに実装している。表から外す")
            } else {
                #expect(hasUntouched, "\(name) が hasUntouchedSnapshot を実装していない（#2161・#2301）")
            }
        }
        #expect(checked >= 15, "走査が空振りしていないこと（見つかった Module: \(checked)）")
    }

    @Test("再開できる中断データから開き直しても game_start は増えない")
    func resumableSnapshotDoesNotStart() {
        let snapshots = MemorySnapshotStore()
        let (first, _) = makeHubServices(snapshots: snapshots, modules: [Game2048Module()])
        let model = Game2048Model(services: first)
        // 初期タイルの置き場によっては左・上が空振りするので、全方向を試して必ず一手は動かす。
        for direction in Direction.allCases { model.move(direction) }
        let module = Game2048Module()
        #expect(!module.hasUntouchedSnapshot(in: snapshots), "動かした盤は手つかずではない")

        let (resumed, spy) = makeServices(snapshots: snapshots)
        _ = Game2048Model(services: resumed)
        appear(module, resumed, snapshots)
        #expect(spy.events.isEmpty, "続きからは新しいプレイではないので何も送らない")
    }

    @Test("中断データが無い・手つかずを判定しないゲームでは何も増えない")
    func noSnapshotOrNotOptedIn() {
        let (services, spy) = makeServices()
        _ = Game2048Model(services: services)
        #expect(spy.starts(of: "2048") == 1)
        services.gameScreenDidAppear(gameID: "2048", hasUntouchedSnapshot: false)
        #expect(spy.starts(of: "2048") == 1)
        #expect(!ShogiModule().hasUntouchedSnapshot(in: MemorySnapshotStore()), "保存が無ければ手つかずではない")
    }
}
