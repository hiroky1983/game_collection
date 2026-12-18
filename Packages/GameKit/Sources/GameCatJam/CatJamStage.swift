import SwiftUI
import Core

/// 1 面ぶんの問題。盤の文字（`CatJamBoard.parse` の形）・のれん・ぐっすり猫と、ソルバーで確かめた最短手数を持つ。
///
/// 面の表（`CatJamStages.all`）は `Scripts/catjam/` の生成器が書く。最短手数はテストが毎回ソルバーで照らし合わせる。
struct CatJamStage: Hashable, Sendable {
    /// 1 始まりの面番号。
    let number: Int
    /// ソルバーで求めた最短手数（★3 の目安）。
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
}

extension CatJamStages {
    static var count: Int { all.count }

    /// `number` の面（範囲外は端に寄せる）。
    static func stage(_ number: Int) -> CatJamStage {
        all[min(max(number, 1), all.count) - 1]
    }
}

/// クリアの★（最短手数と比べる）。最短どおりで ★3、最短 + max(2, 最短の半分) 手までで ★2、それより多いと ★1。
enum CatJamRating {
    static func stars(moves: Int, minimum: Int) -> Int {
        if moves <= minimum { return 3 }
        if moves <= minimum + max(2, minimum / 2) { return 2 }
        return 1
    }
}

/// 部屋（20 面ごとに替わる）。部屋ごとに床と壁の色・お庭の色と、その部屋から増える仕掛けが決まる。
enum CatJamRoom: Int, CaseIterable, Sendable {
    /// 1〜20 面。のれんと猫だけ。
    case livingRoom
    /// 21〜40 面。ぐっすり猫（何手か経つまで起きない）が増える。
    case engawa
    /// 41〜60 面。子ねこ（1 マス）が増える。
    case zashiki

    /// 1 部屋の面数。
    static let stagesPerRoom = 20

    init(stage: Int) {
        let index = max(0, (stage - 1) / Self.stagesPerRoom)
        self = Self(rawValue: min(index, Self.allCases.count - 1)) ?? .livingRoom
    }

    /// 部屋の最初の面（仕掛けの紹介を出す面）。
    var firstStage: Int { rawValue * Self.stagesPerRoom + 1 }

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
            (tr("のれんの色と幅に合わせよう"), tr("ねこを同じ毛色ののれんへ滑らせよう。体の幅とのれんの幅がぴったりなら、お庭へおでかけ"))
        case .engawa:
            (tr("新しい仕掛け: ぐっすり猫"), tr("札の数だけ手が進むまで起きない。先にほかのねこを動かそう"))
        case .zashiki:
            (tr("新しい仕掛け: 子ねこ"), tr("子ねこは 1 マス。幅 1 ののれんなら、どの向きからでも出られる"))
        }
    }

    /// 床（上・下）と、板の目の線の色。
    var floor: (top: Color, bottom: Color, line: Color) {
        switch self {
        case .livingRoom: (Color(hex: 0xF3DDB8), Color(hex: 0xE6C796), Color(hex: 0xC9A26A))
        case .engawa: (Color(hex: 0xE9CFA2), Color(hex: 0xD8B47C), Color(hex: 0xB48A50))
        case .zashiki: (Color(hex: 0xDCE3B4), Color(hex: 0xC8D29A), Color(hex: 0xA2AE6E))
        }
    }

    /// 壁（上・下）の色。
    var wall: (top: Color, bottom: Color) {
        switch self {
        case .livingRoom: (Color(hex: 0xC79A6B), Color(hex: 0xA97A4E))
        case .engawa: (Color(hex: 0xB78A5C), Color(hex: 0x946A40))
        case .zashiki: (Color(hex: 0xA88C6A), Color(hex: 0x86694A))
        }
    }

    /// お庭（盤のまわり・猫が歩いて去る所）の色。
    var garden: (top: Color, bottom: Color, accent: Color) {
        switch self {
        case .livingRoom: (Color(hex: 0xE8F5D8), Color(hex: 0xCFE8B4), Color(hex: 0x8FC46A))
        case .engawa: (Color(hex: 0xF2EFD0), Color(hex: 0xD9E6AE), Color(hex: 0xA8C46A))
        case .zashiki: (Color(hex: 0xE4F0E8), Color(hex: 0xC6E0CF), Color(hex: 0x7DB892))
        }
    }
}
