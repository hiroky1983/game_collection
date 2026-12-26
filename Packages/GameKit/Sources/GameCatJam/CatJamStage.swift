import SwiftUI
import Core

/// 1 面ぶんの問題。盤の文字（`CatJamBoard.parse` の形）・のれん・ぐっすり猫と、ソルバーで確かめた最短手数を持つ。
///
/// 面の表（`CatJamStages.all`）は `Scripts/catjam/` の生成器が書く。最短手数はテストが毎回ソルバーで照らし合わせる。
struct CatJamStage: Hashable, Sendable {
    /// 1 始まりの面番号。
    let number: Int
    /// ソルバーで求めた最短手数。
    let minimumMoves: Int
    /// ひと休みの面（直前より易しく、続けて解くと気持ちよく進める面）。
    let isRest: Bool
    let rows: [String]
    let doors: [CatJamDoor]
    /// 猫のマスのどれか → 起きる手数（盤全体の手数）。
    let sleepers: [CatJamCell: Int]

    init(number: Int, minimumMoves: Int, isRest: Bool, rows: [String], doors: [CatJamDoor],
         sleepers: [CatJamCell: Int] = [:]) {
        self.number = number
        self.minimumMoves = minimumMoves
        self.isRest = isRest
        self.rows = rows
        self.doors = doors
        self.sleepers = sleepers
    }

    var room: CatJamRoom { CatJamRoom(stage: number) }

    /// 盤。表はテストで全部読めることを確かめているので、読めなければ壊れた表（空の盤は返さず落とす）。
    var board: CatJamBoard {
        guard let board = CatJamBoard.parse(rows, doors: doors, sleepers: sleepers) else {
            preconditionFailure("ねこのおでかけの \(number) 面が読めない")
        }
        return board
    }

    /// 部屋の最初の面（仕掛けの紹介を出す）か。
    var opensRoom: Bool { room.firstStage == number }

    /// 盤の中身から作る目印（行・のれん・ぐっすり猫。面の番号は入れない）。中断データに残し、面の表を作り直して
    /// 同じ番号の盤が替わったときは、古い続きを別の盤に当てはめない（`CatJamSnapshot.restoredBoard`）。
    /// 起動のたびに変わらないよう、Swift の `Hasher`（起動ごとに種が変わる）ではなく FNV-1a で数える。
    var fingerprint: UInt64 {
        var text = rows.joined(separator: "/")
        for door in doors {
            text += "|\(door.side)\(door.offset)w\(door.width)\(door.coat.letter)"
        }
        for (cell, wake) in sleepers.sorted(by: { ($0.key.row, $0.key.column) < ($1.key.row, $1.key.column) }) {
            text += "|z\(cell.row),\(cell.column):\(wake)"
        }
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }
        return hash
    }
}

extension CatJamStage {
    /// この面の制限時間（秒）。
    var timeLimit: Int { CatJamTimeLimit.seconds(minimumMoves: minimumMoves, side: max(rows.count, rows.first?.count ?? 0)) }

    /// 盤の大きさ（「4×4」）。面を選ぶ画面に出す。
    var sizeText: String { "\(rows.first?.count ?? 0)×\(rows.count)" }
}

extension CatJamStages {
    static var count: Int { all.count }

    /// `number` の面（範囲外は端に寄せる）。
    static func stage(_ number: Int) -> CatJamStage {
        all[min(max(number, 1), all.count) - 1]
    }
}

/// 面ごとの制限時間（会長 2026-12-19: 手数ではなく時間制限で遊ばせる）。
/// 2026-12-20 に会長が 8×8・43 手の面を 20 秒で解いた（1 手 0.5 秒ほど）。一方、10×10・35 秒には「短いかも」と言われた
/// （会長 2026-12-20）。盤が広いとマスが小さく、猫を探して引くのに時間がかかるので、1 手の秒数を盤の一辺で増やす。
/// 8×8 は 30 秒でいける（会長 2026-12-20）ので、一辺 8 までは 1 手 0.6 秒のまま。一辺が 8 を超える分は 1 増えるごとに
/// 1 手あたり 0.1 秒足し、5 秒を足して 5 秒単位に切り上げる（6×6・23 手で 20 秒、8×8・37 手で 30 秒、10×10・46 手で 45 秒）。
enum CatJamTimeLimit {
    static func seconds(minimumMoves: Int, side: Int) -> Int {
        let twentiethsPerMove = 12 + max(0, side - 8) * 2
        let raw = (minimumMoves * twentiethsPerMove + 19) / 20 + 5
        return (raw + 4) / 5 * 5
    }
}

/// 秒を「1:05」の形にする（制限時間・残り・クリアのタイム）。
enum CatJamClock {
    static func text(_ seconds: Int) -> String {
        let total = max(0, seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// 読み上げ用（「1分5秒」「45秒」）。
    static func spoken(_ seconds: Int) -> String {
        let total = max(0, seconds)
        return total >= 60 ? tr("%1$lld分%2$lld秒", total / 60, total % 60) : tr("%lld秒", total)
    }
}

/// 部屋（面の表 `CatJamStages.roomFirstStages` の区切りで替わる）。部屋ごとに床と壁の色・お庭の色と、
/// その部屋から増える仕掛けが決まる。
enum CatJamRoom: Int, CaseIterable, Sendable {
    /// のれんと猫だけ。
    case livingRoom
    /// ぐっすり猫（何手か経つまで起きない）が増える。
    case engawa
    /// 子ねこ（1 マス）が増える。
    case zashiki

    init(stage: Int) {
        let index = CatJamStages.roomFirstStages.lastIndex { $0 <= stage } ?? 0
        self = Self(rawValue: min(index, Self.allCases.count - 1)) ?? .livingRoom
    }

    /// 部屋の最初の面（仕掛けの紹介を出す面）。
    var firstStage: Int { CatJamStages.roomFirstStages[rawValue] }

    var name: String {
        switch self {
        case .livingRoom: tr("居間")
        case .engawa: tr("縁側")
        case .zashiki: tr("お座敷")
        }
    }

    /// 部屋に入ったときの仕掛けの紹介。
    var intro: (title: String, line: String) {
        switch self {
        case .livingRoom:
            (tr("洗い場の色と幅に合わせよう"), tr("ペンキまみれのねこを、同じ色の洗い場へ滑らせよう。体が洗い場の幅に収まれば、きれいになってお庭へ"))
        case .engawa:
            (tr("新しい仕掛け: ぐっすり猫"), tr("札の数だけ手が進むまで起きない。先にほかのねこを動かそう"))
        case .zashiki:
            (tr("新しい仕掛け: 子ねこ"), tr("子ねこは 1 マス。同じ色の洗い場なら、どの壁からでも出られる"))
        }
    }

    /// 床（上・下）と、板の目の線の色。猫と座布団・のれんの 6 色が浮くよう、どの部屋もほぼ白の明るい無彩色にする
    /// （会長 2026-12-20: 色合いが見にくい。前は床がベージュや畳の緑で、黄色の猫や緑の猫が床に沈んでいた）。
    var floor: (top: Color, bottom: Color, line: Color) {
        switch self {
        case .livingRoom: (Color(hex: 0xFBF8F2), Color(hex: 0xF1ECE2), Color(hex: 0xB3A994))
        case .engawa: (Color(hex: 0xFAF6EE), Color(hex: 0xEFE8DA), Color(hex: 0xB0A189))
        case .zashiki: (Color(hex: 0xF7F8F3), Color(hex: 0xECEEE5), Color(hex: 0xA6AB98))
        }
    }

    /// 壁（上・下）の色。洗い場の 6 色（明るい色・黄色も含む）がどれもはっきり浮くよう、暗めで色みの少ない色にする。
    /// 前の茶色はくすんで見えたので（会長 2026-12-26）、洗い場らしい濃いタイルの灰にした。動かない障害物も同じ色で描く。
    var wall: (top: Color, bottom: Color) {
        switch self {
        case .livingRoom: (Color(hex: 0x5E6573), Color(hex: 0x4A505D))
        case .engawa: (Color(hex: 0x5A6470), Color(hex: 0x474F5A))
        case .zashiki: (Color(hex: 0x62606F), Color(hex: 0x4D4B59))
        }
    }

    /// お庭（クリアのあとの景色）の色。
    var garden: (top: Color, bottom: Color, accent: Color) {
        switch self {
        case .livingRoom: (Color(hex: 0xE8F5D8), Color(hex: 0xCFE8B4), Color(hex: 0x8FC46A))
        case .engawa: (Color(hex: 0xF2EFD0), Color(hex: 0xD9E6AE), Color(hex: 0xA8C46A))
        case .zashiki: (Color(hex: 0xE4F0E8), Color(hex: 0xC6E0CF), Color(hex: 0x7DB892))
        }
    }
}
