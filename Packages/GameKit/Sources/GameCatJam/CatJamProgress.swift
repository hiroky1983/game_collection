import Foundation

/// 面ごとのいちばん速いクリアの秒と、最後に遊んでいた面を端末に残す。
///
/// 5 面は最初から全部遊べる（会長 2026-12-19: 盤の大きさの幅を試せるように。前の面をクリアしないと開かない作りだと
/// 7×7 までしか届かなかった）。
struct CatJamProgress {
    /// 面の表を作り直して、同じ番号の面が別の盤になったら、キーの版を上げる（古い盤の記録を使わない）。
    /// v4: 2026-12-19 に手数と★をやめて、制限時間の中でのクリアの秒を残す形にした（手数の記録 v3 は使わない）。
    /// v5: 2026-12-20 に盤を 6×6〜10×10 に作り直した（v4 の秒は別の盤の記録）。
    static let bestSecondsKey = "catJamBestSeconds.v5"
    static let currentStageKey = "catJamStage.v3"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 面番号 → いちばん速いクリアの秒。
    var bestSeconds: [Int: Int] {
        let raw = defaults.dictionary(forKey: Self.bestSecondsKey) as? [String: Int] ?? [:]
        var out: [Int: Int] = [:]
        for (key, value) in raw {
            if let number = Int(key), (1...CatJamStages.count).contains(number), value >= 0 { out[number] = value }
        }
        return out
    }

    /// クリアした面の数（記録とクリアのカードに出す）。
    var clearedCount: Int { bestSeconds.count }

    /// 最後に遊んでいた面（次に開いたときの面）。
    var currentStage: Int {
        get {
            let saved = defaults.integer(forKey: Self.currentStageKey)
            return min(max(saved, 1), CatJamStages.count)
        }
        nonmutating set { defaults.set(newValue, forKey: Self.currentStageKey) }
    }

    /// 遊べるいちばん先の面（いまは全部）。
    var unlockedStage: Int { CatJamStages.count }

    /// クリアを書く。いちばん速い秒を更新したら true（初クリアも true）。
    @discardableResult
    func record(stage number: Int, seconds: Int) -> Bool {
        var raw = defaults.dictionary(forKey: Self.bestSecondsKey) as? [String: Int] ?? [:]
        let key = String(number)
        if let old = raw[key], old <= seconds { return false }
        raw[key] = max(0, seconds)
        defaults.set(raw, forKey: Self.bestSecondsKey)
        return true
    }
}
