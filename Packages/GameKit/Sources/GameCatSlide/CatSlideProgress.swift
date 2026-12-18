import Foundation

/// 面ごとのいちばん少ない手数（＝★）と、遊べる面の範囲を端末に残す。
///
/// 開ける面は「クリアした面の最大 + 1」まで（1 面目は最初から）。★は最少手数と比べてその場で出すので、手数だけを持つ。
struct CatSlideProgress {
    static let bestMovesKey = "catSlideBestMoves"
    static let currentStageKey = "catSlideStage"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 面番号 → いちばん少ない手数。
    var bestMoves: [Int: Int] {
        let raw = defaults.dictionary(forKey: Self.bestMovesKey) as? [String: Int] ?? [:]
        var out: [Int: Int] = [:]
        for (key, value) in raw {
            if let number = Int(key), (1...CatSlideStages.count).contains(number), value > 0 { out[number] = value }
        }
        return out
    }

    /// 最後に遊んでいた面（次に開いたときの面）。
    var currentStage: Int {
        get {
            let saved = defaults.integer(forKey: Self.currentStageKey)
            return min(max(saved, 1), unlockedStage)
        }
        nonmutating set { defaults.set(newValue, forKey: Self.currentStageKey) }
    }

    /// 遊べるいちばん先の面。
    var unlockedStage: Int {
        min((bestMoves.keys.max() ?? 0) + 1, CatSlideStages.count)
    }

    func stars(for number: Int) -> Int {
        guard let moves = bestMoves[number] else { return 0 }
        return CatSlideRating.stars(moves: moves, minimum: CatSlideStages.stage(number).minimumMoves)
    }

    /// ★の合計（最大 3 × 面数）。記録とクリアのカードに出す。
    var totalStars: Int {
        bestMoves.keys.reduce(0) { $0 + stars(for: $1) }
    }

    /// クリアを書く。いちばん少ない手数を更新したら true。
    @discardableResult
    func record(stage number: Int, moves: Int) -> Bool {
        var raw = defaults.dictionary(forKey: Self.bestMovesKey) as? [String: Int] ?? [:]
        let key = String(number)
        if let old = raw[key], old <= moves { return false }
        raw[key] = moves
        defaults.set(raw, forKey: Self.bestMovesKey)
        return true
    }
}
