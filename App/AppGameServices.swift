import Foundation
import GameKit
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
import GameMahjongSolitaire
import GameMahjong
import GameSudoku
import GameGo
import GameSolitaire
import GameChess
import GameBlocks
import GameFreeCell
import GameRunner
import GameHanafuda
import GameSpider
import GameShiritori
import GameFifteen
import GameFruits
import GameColorRelay
import GameAnzan
import GameBackgammon
import GameMancala
import GameSpeed
import GameHomerun
import GameOjisanPuzzle
import GameOldMaid
import GameHearts
import GameAkariKeshi
import GameTsunagi
import GameDiceCombo
import GameHanoi
import GameYonmoku
import GameCatPuzzle
import GameCatSort
import GameCatSlide
import GameCatJam
import GameCatIce
import GameCatWalk
import GameCatSnake
import GameLudo

/// アプリ本体が組み立てる GameServices の実体。
/// MVP: 永続化 = FileSnapshotStore、広告 = NoopAdService（M5 で AdMob に差し替え）。
@MainActor
enum AppEnvironment {
    static let services: GameServices = GameServices(
        // 中断データの消去（終局・やり直し・設定の切り替え）を横で捕まえ、そのゲームの
        // お知らせを取り消す（#663）。保存形式と読み書きは `FileSnapshotStore` のまま。
        snapshots: ClearObservingSnapshotStore(base: FileSnapshotStore()) { gameID in
            // 消去は UI 起点の主スレッドで起きる。そうでない呼び出しだけ主スレッドへ回す。
            if Thread.isMainThread {
                MainActor.assumeIsolated { reminders.snapshotDidClear(gameID: gameID) }
            } else {
                Task { @MainActor in reminders.snapshotDidClear(gameID: gameID) }
            }
        },
        ads: isScreenshotMode ? NoopAdService() : AdMobAdService(),
        // 触覚と効果音は同じ発火点に相乗りさせ、オン / オフだけを別々に見る（#116）。
        feedback: CompositeFeedbackService([
            GatedFeedbackService(base: haptic) { settings.hapticsEnabled },
            GatedFeedbackService(base: sound) { settings.soundEnabled },
        ]),
        recommendations: recommendations,
        review: review,
        playLog: playLog,
        analytics: analytics,
        gameCenter: gameCenter,
        reminders: reminders,
        reengagement: reengagement,
        returnReminder: returnReminder,
        streakReminder: streakReminder,
        // 柵越えおじさんの場面の音（打ち出し・カキーン・歓声等）。触覚とは対応しないので `feedback` とは別の入口で、
        // 設定の「効果音」のオン / オフだけを共有する。音声セッションの扱いを 1 か所に保つため、実体は同じ `sound`。
        homerunSound: GatedHomerunSoundService(base: sound) { settings.soundEnabled },
        // 触覚だけの入口（効果音に相乗りしない）。柵越えおじさんの場面ごとの触覚（`HomerunFeedbackCue`）が使う。
        haptics: GatedFeedbackService(base: haptic) { settings.hapticsEnabled },
        isResumable: { gameID, snapshots in registry.hasResumableSnapshot(gameID: gameID, in: snapshots) },
        // ねこさがしのイベントの「ランキングを見る」（#3204）。ハブの実績・ランキングと同じダッシュボードを開く。
        // 未サインインで案内が要るときは、ハブと同じ案内をシートの上に出す。
        openGameCenter: { GameCenterEntry.openShowingGuidance() }
    )

    /// 触覚の実体（`feedback` と `haptics` で共有。ジェネレータを使い回す）。
    static let haptic = HapticFeedbackService()

    /// 効果音の実体（`feedback` の操作音と `homerunSound` の場面の音で共有）。
    static let sound = SoundFeedbackService(volume: { settings.soundVolume })

    /// 中断したゲームのお知らせ（#663）。中断データを持ってハブへ戻ったときだけ、1 日ほど後に予約する。
    /// 撮影モードと DEBUG ビルドでは予約しない（撮影・開発中の動作確認の端末に溜めない）。
    static let reminders = ResumeReminderService(
        scheduler: UserNotificationReminderScheduler(),
        isEnabled: { settings.notificationsEnabled },
        isSuppressed: isScreenshotMode || isDebugBuild,
        // 通知に出すゲーム名。中断データから局を復元しないゲーム（チャリンコおじさん）は対象外。
        // 設定で非表示にしたゲームも、ハブの他の導線（レコメンド・最近遊んだ）と同じく対象外（#810）。
        // タップ時もここで弾くので、非表示のゲームへは遷移しない。
        reminderTitle: { gameID in
            guard let module = registry.module(id: gameID), module.resumesFromSnapshot else { return nil }
            guard !settings.hiddenIDs.contains(gameID) else { return nil }
            return module.title
        },
        // 通知の本文に、ハブのタイルと同じ進み具合を添える（#3075）。予約の時点の中断データから読む。
        progress: { gameID in registry.resumeProgress(gameID: gameID, in: services.snapshots) }
    )

    /// ホーム画面アイコン長押し（#1642）。項目の組み直しは `GameCollectionApp` がバックグラウンドへ入るたびに行う。
    static let quickActions = QuickActionService()

    /// よく遊んでいたのに最近開いていないゲームへの再エンゲージメント通知（#1193）。
    /// アプリがバックグラウンドに入るたびに対象を判定し直す（`GameCollectionApp` から呼ぶ）。
    /// 撮影モードと DEBUG ビルドでは予約しない（#663 と同じ理由）。
    /// オン / オフは #663 と同じ設定トグルを共有する（#1508）。
    static let reengagement = ReengagementReminderService(
        scheduler: UserNotificationReengagementScheduler(),
        isEnabled: { settings.notificationsEnabled },
        isSuppressed: isScreenshotMode || isDebugBuild,
        // #663 と異なり「中断データから局を復元できるか」は問わない。設定で非表示にしたゲームだけ除く。
        reminderTitle: { gameID in
            guard let module = registry.module(id: gameID) else { return nil }
            guard !settings.hiddenIDs.contains(gameID) else { return nil }
            return module.title
        },
        // 戻る理由として、ハブのカードと同じ自己ベスト等の 1 行を本文に添える（#1604）。端末内で組み立てるだけ。
        recordSummary: { gameID in playLog.summaryLine(gameID: gameID) }
    )

    /// 挑戦回数が戻ったら知らせる通知（#1576）。打席前（回数 0）のトグルを入れたときだけ 1 回予約する
    /// （自動では予約しない明示操作なので、#663・#1193 と違って撮影・DEBUG でも止めない）。
    /// 許可は #663・#1193 と同じ設定トグルに従う。
    static let returnReminder = ChallengeReturnReminderService(
        scheduler: UserNotificationChallengeReturnScheduler(),
        isEnabled: { settings.notificationsEnabled }
    )

    /// 連続日数が途切れそうな夕方の通知（#3417）。バックグラウンドに入るたびに組み直し、遊んだら取り消す。
    /// 自動で予約するので、撮影モードと DEBUG ビルドでは予約しない（#663・#1193 と同じ）。
    /// オン / オフは #663 と同じ設定トグルを共有する。
    static let streakReminder = StreakReminderService(
        scheduler: UserNotificationStreakScheduler(),
        isEnabled: { settings.notificationsEnabled },
        isSuppressed: isScreenshotMode || isDebugBuild
    )

    /// 再エンゲージメント通知（#1193）の対象判定に渡す、登録ゲームぶんの通算プレイ回数・最終プレイ日時。
    static func reengagementCandidateInputs() -> [ReengagementCandidateInput] {
        let plays = playLog.totalPlaysByGame
        let lastPlayedAt = playLog.lastPlayedAtByGame
        return registry.modules.map { module in
            ReengagementCandidateInput(gameID: module.id, plays: plays[module.id] ?? 0, lastPlayedAt: lastPlayedAt[module.id])
        }
    }

    /// Game Center のリーダーボード・実績（#289 段階②③）。
    /// **未サインイン**では `isAvailable` が false になり、送信そのものが起きない。
    /// サインイン済みのままオフラインになった場合は送信を試みるが、投げっぱなしなので
    /// ゲームの進行は待たされない（失敗した実績は次の決着で送り直す）。
    /// 撮影モードは広告・解析と同じ理由で止める（動作確認の記録を実データに混ぜない）。
    static let gameCenter = GameCenterReporter(
        service: isScreenshotMode ? NoopGameCenterService() : AppGameCenterService(),
        // ハブに登録済みのゲーム ID だけを対象にする（`analytics` と同じ方針）。
        // 実績「全ゲームを 1 回ずつ遊ぶ」の分母もこの件数になる。
        allowedGameIDs: Set(registry.modules.map(\.id)),
        isAvailable: { GKLocalPlayer.local.isAuthenticated }
    )

    /// 解析イベント（#158）。送るイベントの全量は `AnalyticsEvent`（`game_start` には #1195 で遊び込み具合を載せる）。
    /// 設定でオフにすると `GatedAnalyticsService` が Firebase へ渡さない。
    /// 撮影モードは広告と同じ理由で送信そのものを止める（動作確認の操作を実データに混ぜない）。
    static let analytics = GameAnalytics(
        service: GatedAnalyticsService(
            base: isScreenshotMode ? NoopAnalyticsService() : FirebaseAnalyticsService()
        ) { settings.analyticsEnabled },
        // ハブに登録済みのゲーム ID だけを送信対象にする（未知の文字列が game_id にならない）。
        allowedGameIDs: Set(registry.modules.map(\.id)),
        // `game_start` に「そのゲームの通算プレイ回数・前回からの経過日数」を載せる（#1195）。
        engagement: { gameID, now in playLog.engagement(gameID: gameID, now: now) },
        // 休憩中にアプリが終了しても、「続きから」で戻った局の `game_end` を出せるようにする（#1374）。
        restStore: .standard
    )

    /// 設定の「利用状況の送信」を **Firebase SDK 全体の収集状態**へ反映する。
    ///
    /// `GatedAnalyticsService` は `game_start` / `game_end` しか止められないため、これを呼ばないと
    /// オフにしても自動収集イベント（`session_start` 等）が送られ続け、設定画面の説明と食い違う。
    /// 起動直後（`FirebaseApp.configure()` の後）と、トグルを切り替えたときに呼ぶ。
    /// `Info.plist` 側で収集を既定オフにしてあるため、ここは「許可された経路で ON を立てる」役割で、
    /// 呼ばれるまでの一瞬に自動収集イベントが漏れることはない（#382）。
    static func applyAnalyticsCollectionState() {
        // 撮影モードに加え、開発ビルド（シミュレータ・Xcode 実行）も送信そのものを止める（#347）。
        // 8月の計測初データが内部トラフィックで埋まり実ユーザー指標として読めなくなったため、
        // debug は送らない・TestFlight は build_channel で分別・App Store 版は現状どおり、と分ける。
        let isAllowedChannel = BuildChannel.current != .debug
        FirebaseAnalyticsService.setCollectionEnabled(
            !isScreenshotMode && isAllowedChannel && settings.analyticsEnabled
        )
        // 配布経路をユーザープロパティで付与し、GA4 側で実ユーザー（appstore）だけを
        // 抽出できるようにする（#347 案A相当。収集オフのビルドでは SDK が送らないだけなので常に設定する）。
        FirebaseAnalyticsService.setBuildChannel(BuildChannel.current.rawValue)
    }

    /// プレイ履歴（回数カウンタ・遊んだゲームの ID・ゲーム別の記録。盤面や棋譜は持たない）。
    static let playLog = PlayLog()

    /// ゲーム間レコメンド。候補はハブに並んでいるゲーム（非表示を除く）に限る。
    static let recommendations = RecommendationService(
        log: playLog,
        availableModules: { settings.visibleModules(from: registry) }
    )

    /// 評価リクエスト。勝ちの中でも見せ場の直後にだけ、間隔を空けて聞く（条件は `ReviewRequestPolicy`）。
    /// バージョンごとに1回までのため、`CFBundleShortVersionString` を判定に使う。
    static let review = ReviewRequestService(log: playLog, appVersion: shortVersion, analytics: analytics)

    /// App Store の商品ページ。設定の「アプリをシェア」と、リザルトの記録の共有（#1043）が添える URL。
    /// キャンペーンのパラメータは付けない（付けるには ASC の Campaign Link の設定が要る・#1043）。
    static let appStoreURL = URL(string: "https://apps.apple.com/jp/app/id6781719499")!

    /// App Store のレビュー記入画面を直接開く URL（#1471）。設定の「アプリを評価する」用。
    /// `requestReview` は OS の上限（365 日で 3 回）に達すると何も出ないので、自分から開いた人には使わない。
    static let writeReviewURL = ReviewRequestService.writeReviewURL

    /// 表示用のバージョン番号（例 "1.1.1"）。取れなければ判定を止めないよう "0" を使う。
    static var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    /// App Store 用スクリーンショットの撮影モード（**DEBUG ビルドのみ有効**）。
    /// `-screenshotMode` 付きで起動すると広告を出さず ATT も聞かない。
    /// シミュレータは AdMob 側で自動的にテストデバイス扱いになり、Release ビルドでも
    /// バナーに `Test mode` の帯が写り込むため、撮影時は広告そのものを無効化する。
    /// 表示言語の起動時の読み込み（#2109）。保存した選択があればそれ、無ければ端末の言語。
    /// 動作確認・英語のスクリーンショット撮影用に、起動引数 `-appLanguage en`（または `ja`）で
    /// その回だけ上書きできる（保存はしない。設定画面で選び直すと、その選択が保存される）。
    static func bootstrapLanguage() {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-appLanguage"), i + 1 < args.count,
           let forced = AppLanguage(rawValue: args[i + 1]) {
            AppLanguageStore.shared.apply(forced)
        } else {
            AppLanguageStore.shared.bootstrap()
        }
    }

    static var isScreenshotMode: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-screenshotMode")
        #else
        return false
        #endif
    }

    /// DEBUG ビルドか。
    static var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// ハブに並べるゲーム群。新ゲームはここに 1 行追加するだけ。
    /// 並び順 = 新規インストール時の既定表示順。もとは 2026-09-23〜09-25 の GA4 実績から出したスコア順
    /// （プレイ時間 50%・プレイ回数 25%・プレイ人数 25%）を基本に手動配置を加えたものだったが（#1014・#2460）、
    /// 2026-10-26 の会長決裁（GA4 の 10/22〜26 のプレイ人数・1 人あたりの回数を踏まえた見直し）で
    /// いろリレー・サイコロ役づくりを上位へ、チャリンコおじさんと腰痛おじさんパズルを入れ替えるなど
    /// 大きく組み直した。以下の登録順が現在の決裁（各ゲームの手動配置の理由は個別コメントを参照）。
    /// ナンプレを上位に置く方針（国内の検索需要が最大級・#355 会長決裁 2026-08-31）はこの並びでも満たしている。
    /// 既にアプリを使っている人の並びには影響しない（`GameSettings` はユーザーの並び替えを
    /// 優先し、ここは「まだ並び替えたことがない人」の初期値だけを決める）。
    static let registry = GameRegistry([
        // おじさんちのねこさがし（#2250）。企画倉庫から v1.1.14 でハブに公開（会長決裁 2026-10-22）。
        // 会長決裁（2026-11-05・#3339）で常にハブの先頭に固定していたが、#3358 でピックアップの区画（`NewGames.pickupIDs`）に置き換えた。
        // 並び替えをしていない・新規の端末もこの順になるよう、登録順の先頭に置く。
        // 倉庫へ戻す判断が出たら、この 1 行をコメントアウトし、`web/app/lib/games.ts` からも外す。
        CatPuzzleModule(),
        // 柵越えおじさん（#1348）。v1.1.9 でハブに公開。3D の打席・回数回復（広告）・
        // 解析・Game Center への送信まで入っている。
        // #2566 で先頭の特別枠から通常のタイルになったので、以前と同じく通常の並びの先頭（新着の固定の直後）に
        // 来るよう登録順の先頭に置く（#2572・会長指示 2026-10-20）。保存済みの並びを持つ端末は
        // `GameSettings` が一度だけ先頭へ移す。
        HomerunModule(),
        // いろリレー（#1320）。企画倉庫から v1.1.13 でハブに公開（#2384）。会長決裁（2026-10-26・GA4 の
        // 10/22〜26 のプレイ人数・1 人あたりの回数で見直し）で上位へ移動。倉庫へ戻す判断が出たら、
        // この 1 行をコメントアウトし、`web/app/lib/games.ts` とレコメンドの候補表
        // （`RecommendationPolicy.candidateTable` の `colorrelay` の行と、他のゲームの候補に入れた分）も戻すこと。
        ColorRelayModule(),
        SolitaireModule(),
        PokerModule(),
        // サイコロ役づくり（#1752）。企画倉庫から v1.1.13 でハブに公開（#2384）。会長決裁（2026-10-26・GA4 の
        // 10/22〜26 のプレイ人数・1 人あたりの回数で見直し）で上位へ移動。倉庫へ戻す判断が出たら、
        // この 1 行をコメントアウトし、`web/app/lib/games.ts` とレコメンドの候補表
        // （`RecommendationPolicy.candidateTable` の `dicecombo` の行と、他のゲームの候補に入れた分）も戻すこと。
        DiceComboModule(),
        MahjongModule(),
        OthelloModule(),
        SudokuModule(),
        GomokuModule(),
        // おじさんの荷物運びパズル（#1016）。v1.1.11 でハブに公開（#1904）。倉庫へ戻す判断が出たら、
        // 上の倉庫ゲームと同じくこの 1 行をコメントアウトし、`web/app/lib/games.ts` からも外す。
        // レコメンドの候補表（`RecommendationPolicy.candidateTable`）の `ojisanpuzzle` の行と、柵越えおじさんの
        // 第3候補（#1904 で 2048 から差し替え）も戻すこと（`RecommendationTests` が登録の無い ID を検出する）。
        // 五目並べの直後に手動配置（会長決裁 2026-10-26・GA4 の 10/22〜26 のプレイ人数・1 人あたりの回数で
        // 見直し。以前の #2460「ブラックジャックの直後」から、チャリンコおじさんと入れ替える形で移動）。
        OjisanPuzzleModule(),
        // おじさんの盆栽（#1319。もとは くっつきフルーツ）。企画倉庫から v1.1.13 でハブに公開（#2384）。
        // 会長決裁（2026-10-26・GA4 の 10/22〜26 のプレイ人数・1 人あたりの回数で見直し）で上位へ移動。
        // 倉庫へ戻す判断が出たら、この 1 行をコメントアウトし、`web/app/lib/games.ts` とレコメンドの候補表
        // （`RecommendationPolicy.candidateTable` の `fruits` の行と、他のゲームの候補に入れた分）も戻すこと。
        FruitsModule(),
        Game2048Module(),
        ShogiModule(),
        ShiritoriModule(),
        DaifugoModule(),
        MinesweeperModule(),
        SpiderModule(),
        BlackjackModule(),
        // チャリンコおじさん。腰痛おじさんパズルがいた「ブラックジャックの直後」の位置と入れ替え
        // （会長決裁 2026-10-26・GA4 の 10/22〜26 のプレイ人数・1 人あたりの回数で見直し）。
        RunnerModule(),
        // ぱっと暗算（#1321・企画倉庫から v1.1.11 でハブに公開 #1825）。倉庫へ戻す判断が出たら、
        // この 1 行をコメントアウトし、`web/app/lib/games.ts` とレコメンドの候補表
        // （`RecommendationPolicy.candidateTable` の `anzan` の行と、他のゲームの候補に入れた分）も戻すこと。
        // チャリンコおじさんの直後に手動配置（会長決裁 2026-10-26・GA4 の 10/22〜26 のプレイ人数・
        // 1 人あたりの回数で見直し。以前は荷物運びパズルと同じ理由で #2460 の手動配置だった）。
        AnzanModule(),
        MahjongSolitaireModule(),
        HanafudaModule(),
        GoModule(),
        BlocksModule(),
        ConcentrationModule(),
        ChessModule(),
        FreeCellModule(),
        FifteenModule(),
        // バックギャモン（企画倉庫・#1322）。出荷する版が決まるまでハブには並べない
        // （`docs/ai-devops.md`「新ゲームの企画〜倉庫〜リリースの流れ」。`#if DEBUG` では分岐しない）。
        // 出荷を決める Issue でこの行のコメントアウトを外し、`web/app/lib/games.ts` にも同じ順で足す。
        // カテゴリー（`"backgammon": .board`）は #2385 で先に入れてある。
        // BackgammonModule(),
        // マンカラ（企画倉庫・#1626）。上の倉庫ゲームと同じ扱いで、出荷する版が決まるまでハブには並べない。
        // 出荷を決める Issue でこの行のコメントアウトを外し、`web/app/lib/games.ts` にも同じ順で足す。
        // カテゴリー（`"mancala": .board`）は #2385 で先に入れてある。
        // MancalaModule(),
        // 明かり消しパズル（企画倉庫・#1883）。上の倉庫ゲームと同じ扱いで、出荷する版が決まるまでハブには並べない。
        // 出荷を決める Issue でこの行のコメントアウトを外し、`web/app/lib/games.ts` にも同じ順で足す。
        // カテゴリー（`"akarikeshi": .puzzleOther`）は #2385 で先に入れてある。
        // AkariKeshiModule(),
        // 線つなぎ（企画倉庫・#2235）。上の倉庫ゲームと同じ扱いで、出荷する版が決まるまでハブには並べない。
        // 出荷を決める Issue でこの行のコメントアウトを外し、`web/app/lib/games.ts` にも同じ順で足す。
        // カテゴリー（`"tsunagi": .puzzleOther`）は #2385 で先に入れてある。
        // TsunagiModule(),
        // ハノイの塔（企画倉庫・#2003）。上の倉庫ゲームと同じ扱いで、出荷する版が決まるまでハブには並べない。
        // 出荷を決める Issue でこの行のコメントアウトを外し、`web/app/lib/games.ts` にも同じ順で足す。
        // カテゴリーのチップ（`"hanoi": .puzzleOther`）は #2385 で先に入れてある。
        // HanoiModule(),
        // 四目並べ（企画倉庫・#1738）。倉庫の他のゲームと同じ扱いで、出荷する版が決まるまでハブには並べない。
        // 出荷を決める Issue でこの行のコメントアウトを外し、`web/app/lib/games.ts` にも同じ順で足す。
        // カテゴリーのチップ（`"yonmoku": .board`）は #2385 で先に入れてある。
        // YonmokuModule(),
        // ねこの仕分けパズルのモック（企画倉庫・#3569）。4 案から「ねこは液体」だけ残した（会長 2026-12-01）。
        CatSortLiquidModule(),
        // ねこ第二弾のデモ 4 本（企画倉庫）。会長の猫（ハチワレ）が主役で、定番パズルのルールを猫に置き換えたもの。
        // QA で遊び比べて採用が決まるまでハブには並べない。採用したらコメントアウトを外し、`web/app/lib/games.ts` にも足す。
        CatSlideModule(),
        CatIceModule(),
        CatWalkModule(),
        CatSnakeModule(),
        // ねこのおでかけ（企画倉庫）。ねこの通り道の色つき版（毛色ちがいの猫を同じ毛色の猫ドアから出す）。
        CatJamModule(),
        // スピード（#1323）・ババ抜き（#1577）・ハーツ（#1884）。企画倉庫から v1.1.14 でハブに公開（会長決裁 2026-10-22）。
        // 新着の間は `NewGames.currentVersionIDs` で表示の先頭に固定される。新着の中の並びは登録順なので、
        // ねこさがしは先頭へ移したので、ここは「スピード → ババ抜き → ハーツ」の順。
        // 倉庫へ戻す判断が出たら、その 1 行をコメントアウトし、`web/app/lib/games.ts` とレコメンドの候補表
        // （`RecommendationPolicy.candidateTable` のその行と、他のゲームの候補に入れた分）も戻すこと。
        SpeedModule(),
        OldMaidModule(),
        HeartsModule(),
        // ルドー（#3376）。企画倉庫から v1.1.18 でハブに公開。
        // 新着の間は `NewGames.currentVersionIDs` で表示の先頭に固定されるので、登録順は上の公開済みの後ろのまま。
        // 倉庫へ戻す判断が出たら、この 1 行をコメントアウトし、`web/app/lib/games.ts` とレコメンドの候補表
        // （`RecommendationPolicy.candidateTable` の `ludo` の行と、サイコロ役づくりの第3候補）も戻すこと。
        LudoModule(),
    ], categories: [
        // ハブのカテゴリーのチップ（#1831）。新ゲームを足したらここにも 1 行。載せ忘れは「パズル・その他」に入る。
        // 企画倉庫のゲーム（上の登録がコメントアウト中のものも含む）も、出荷前からここに行を用意しておく
        // （#2385。倉庫から出す版でこの表を直し忘れて「パズル・その他」に落ちた反省）。
        // `HubCategoryTests` が、ここに載っている ID とゲームモジュール全部（登録・倉庫問わず）の対応を確かめる。
        "homerun": .ojisan, "ojisanpuzzle": .ojisan, "runner": .ojisan, "fruits": .ojisan, "catpuzzle": .ojisan,
        "shogi": .board, "chess": .board, "othello": .board, "gomoku": .board, "go": .board,
        "yonmoku": .board, "backgammon": .board, "mancala": .board, "ludo": .board,
        "poker": .cards, "solitaire": .cards, "daifugo": .cards, "spider": .cards,
        "blackjack": .cards, "concentration": .cards, "freecell": .cards,
        "speed": .cards, "oldmaid": .cards, "hearts": .cards, "colorrelay": .cards,
        "mahjong4": .mahjongHanafuda, "mahjong": .mahjongHanafuda, "hanafuda": .mahjongHanafuda,
        "sudoku": .puzzleOther, "2048": .puzzleOther, "shiritori": .puzzleOther, "minesweeper": .puzzleOther,
        "blocks": .puzzleOther, "fifteen": .puzzleOther, "anzan": .puzzleOther,
        "akarikeshi": .puzzleOther, "tsunagi": .puzzleOther, "hanoi": .puzzleOther, "dicecombo": .puzzleOther,
        "catsortliquid": .puzzleOther,
        "catslide": .puzzleOther, "catice": .puzzleOther, "catwalk": .puzzleOther, "catsnake": .puzzleOther,
        "catjam": .puzzleOther,
    ])

    static let settings = GameSettings(registeredIDs: registry.modules.map(\.id))

    /// お気に入りのゲーム（#3478）。ハブの☆とゲーム画面のヘッダーの☆が共有する。
    static let favorites = FavoritesStore(registeredIDs: registry.modules.map(\.id))
}
