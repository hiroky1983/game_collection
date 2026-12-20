import CoreGraphics
import Testing
@testable import GameCatJam

@Suite("ねこのおでかけのドラッグ（指につく・離して収まる・弾いて滑る）")
struct CatJamDragTests {
    /// 右へ 2 マス・左へ 1 マス動ける猫（右の壁に合うのれん）。
    private let open = CatJamDrag.Room(reachLow: 1, reachHigh: 2, exitLow: false, exitHigh: true)
    /// のれんの無い通り（角を曲がるテスト用。のれんの前では曲がりにくくしてある）。
    private let lane = CatJamDrag.Room(reachLow: 1, reachHigh: 2)

    @Test("動ける幅の中では、猫は指と同じだけ動く")
    func followsFingerInsideRoom() {
        for pulled in [-0.9, -0.3, 0, 0.4, 1.7, 2.5] as [CGFloat] {
            #expect(CatJamDrag.follow(pulled, room: open) == pulled)
        }
    }

    @Test("ぶつかる所を越えて引くと、少しだけ伸びて止まる（どれだけ引いても伸びは決まった量まで）")
    func stretchesAtWalls() {
        let left = CatJamDrag.follow(-5, room: open)
        #expect(left < -1 && left > -1 - CatJamDrag.stretch)
        // 右はのれんへ頭を入れる深さまで指につき、その先で伸びる。
        let right = CatJamDrag.follow(10, room: open)
        #expect(right > 2 + CatJamDrag.doorDepth && right < 2 + CatJamDrag.doorDepth + CatJamDrag.stretch)
        #expect(CatJamDrag.follow(-1.2, room: open) > CatJamDrag.follow(-1.5, room: open))
    }

    @Test("ゆっくり離したら、一番近いマスに収まる（動ける幅で止まる）")
    func snapsToNearestCell() {
        #expect(CatJamDrag.resolve(pulled: 1.4, velocity: 0, room: open) == .slide(positive: true, distance: 1))
        #expect(CatJamDrag.resolve(pulled: 1.6, velocity: 0, room: open) == .slide(positive: true, distance: 2))
        #expect(CatJamDrag.resolve(pulled: -0.7, velocity: 0, room: open) == .slide(positive: false, distance: 1))
        #expect(CatJamDrag.resolve(pulled: -3, velocity: 0, room: open) == .slide(positive: false, distance: 1))
        #expect(CatJamDrag.resolve(pulled: 0.3, velocity: 0, room: open) == .stay)
    }

    @Test("のれんへ頭を入れて離したら外へ出る")
    func exitsThroughDoor() {
        #expect(CatJamDrag.resolve(pulled: 2.4, velocity: 0, room: open) == .slide(positive: true, distance: 3))
        #expect(CatJamDrag.resolve(pulled: 2.2, velocity: 0, room: open) == .slide(positive: true, distance: 2))
    }

    @Test("速く弾いたら、少ししか動かしていなくても勢いのまま端まで（のれんがあれば外まで）滑る")
    func flickSlidesToTheEnd() {
        #expect(CatJamDrag.resolve(pulled: 0.2, velocity: 12, room: open) == .slide(positive: true, distance: 3))
        #expect(CatJamDrag.resolve(pulled: -0.2, velocity: -12, room: open) == .slide(positive: false, distance: 1))
        let closed = CatJamDrag.Room(reachLow: 0, reachHigh: 3)
        #expect(CatJamDrag.resolve(pulled: 0.3, velocity: 9, room: closed) == .slide(positive: true, distance: 3))
        // 動けない向きへ弾いたらぶつかる。
        #expect(CatJamDrag.resolve(pulled: -0.3, velocity: -9, room: closed) == .bump)
    }

    @Test("ほんの少し触れただけの速い動きはフリックにしない")
    func tinyTouchIsNotAFlick() {
        #expect(CatJamDrag.resolve(pulled: 0.05, velocity: 20, room: open) == .stay)
    }

    @Test("ゆっくり離すときは、動かしていた向きへ少しだけ寄せる")
    func momentumNudgesSlowRelease() {
        #expect(CatJamDrag.resolve(pulled: 0.45, velocity: 2, room: open) == .slide(positive: true, distance: 1))
        #expect(CatJamDrag.resolve(pulled: 0.55, velocity: -2, room: open) == .stay)
    }

    @Test("動けない向きへ引いたらぶつかった合図、寝ている猫はほとんどついてこない")
    func bumpsWhenBlockedOrAsleep() {
        let blocked = CatJamDrag.Room(reachLow: 0, reachHigh: 0)
        #expect(CatJamDrag.resolve(pulled: 0.5, velocity: 0, room: blocked) == .bump)
        #expect(CatJamDrag.resolve(pulled: 0.1, velocity: 0, room: blocked) == .stay)
        let asleep = CatJamDrag.Room(isAwake: false)
        #expect(abs(CatJamDrag.follow(3, room: asleep)) < CatJamDrag.stretch)
        #expect(CatJamDrag.resolve(pulled: 1, velocity: 0, room: asleep) == .bump)
    }

    @Test("軸は最初に大きく動いた向き。猫がほとんど動かないうちに直角へ大きく動いたら選び直す")
    func picksAndSwitchesAxis() {
        #expect(CatJamDrag.axis(for: CGSize(width: 1, height: 1)) == nil)
        #expect(CatJamDrag.axis(for: CGSize(width: 6, height: 2)) == .horizontal)
        #expect(CatJamDrag.axis(for: CGSize(width: 2, height: -6)) == .vertical)
        #expect(CatJamDrag.shouldSwitchAxis(along: 0.1, across: 0.6))
        #expect(CatJamDrag.shouldSwitchAxis(along: 0.8, across: 0.6))  // 動けない猫は、引きすぎていても選び直せる
        #expect(!CatJamDrag.shouldSwitchAxis(along: 0.1, across: 0.2))
    }

    @Test("つかんだまま角を曲がる: 直角へはっきり動かすと、一番近いマスまで進めて曲がる（マスの途中でも）")
    func turnsAtCells() {
        // 下へ 2 マス進めた所で横へ動かす → 2 マス進めて曲がる。
        #expect(CatJamDrag.turn(along: 2.1, across: 0.5, room: lane) == 2)
        // 左へ 1 マス（動ける端）で曲がる。
        #expect(CatJamDrag.turn(along: -0.9, across: -0.6, room: lane) == -1)
        // マスの途中でも、直角の動きのほうが大きければ近いマスで曲がる（横→縦で引っかからない）。
        #expect(CatJamDrag.turn(along: 1.4, across: 0.5, room: lane) == 1)
        #expect(CatJamDrag.turn(along: 1.5, across: 0.9, room: lane) == 2)
        // 直角の動きが小さいうちは曲がらない（横に引いている途中の、指のぶれでは曲がらない）。
        #expect(CatJamDrag.turn(along: 1.0, across: 0.2, room: lane) == nil)
        #expect(CatJamDrag.turn(along: 1.45, across: 0.3, room: lane) == nil)
        // 端まで引いて指が行き過ぎていても、その端で曲がる（横→縦で引っかからない）。
        #expect(CatJamDrag.turn(along: 3.0, across: 0.4, room: lane) == 2)
        #expect(CatJamDrag.turn(along: -2.5, across: 0.4, room: lane) == -1)
        #expect(CatJamDrag.turn(along: 3.0, across: 0.2, room: lane) == nil)
        // 眠っている猫はその場で軸だけ選び直す。
        #expect(CatJamDrag.turn(along: 0.1, across: 0.6, room: CatJamDrag.Room(isAwake: false)) == 0)
    }

    @Test("のれんへ向かって引いているときは、指が少しぶれても曲がらず外へ出せる（会長 2026-12-20）")
    func exitWinsOverTurns() {
        // 右へ 2 マスでのれんの前、もう 1 歩で外。
        let door = CatJamDrag.Room(reachLow: 1, reachHigh: 2, exitHigh: true)
        // のれんへ頭を入れている（壁を越えている）間は、直角に大きく動いても曲がらない。
        #expect(CatJamDrag.turn(along: 2.3, across: 0.4, room: door) == nil)
        #expect(CatJamDrag.turn(along: 2.6, across: 0.8, room: door) == nil)
        // のれんの前の壁ぎわでは、指のぶれ（0.5 マスまで）では曲がらない。はっきり直角へ動かせば曲がれる。
        #expect(CatJamDrag.turn(along: 2.0, across: 0.4, room: door) == nil)
        #expect(CatJamDrag.turn(along: 2.05, across: 0.7, room: door) == 2)
        // のれんの無い向き・のれんの手前のマスでは、これまでどおり曲がる。
        #expect(CatJamDrag.turn(along: -1.0, across: 0.3, room: door) == -1)
        #expect(CatJamDrag.turn(along: 1.0, across: 0.3, room: door) == 1)
        // 左ののれんでも同じ。
        let left = CatJamDrag.Room(reachLow: 2, reachHigh: 1, exitLow: true)
        #expect(CatJamDrag.turn(along: -2.4, across: -0.6, room: left) == nil)
        #expect(CatJamDrag.turn(along: -2.0, across: -0.4, room: left) == nil)
        // 出口の前からつかんだ（along == 0 が壁ぎわ）ときも同じ。
        let atWall = CatJamDrag.Room(reachLow: 2, reachHigh: 0, exitHigh: true)
        #expect(CatJamDrag.turn(along: 0, across: 0.4, room: atWall) == nil)
        #expect(CatJamDrag.turn(along: 0, across: 0.6, room: atWall) == 0)
        let atWallLow = CatJamDrag.Room(reachLow: 0, reachHigh: 2, exitLow: true)
        #expect(CatJamDrag.turn(along: 0, across: 0.4, room: atWallLow) == nil)
        #expect(CatJamDrag.turn(along: 0, across: 0.6, room: atWallLow) == 0)
        // 頭を入れて離せば外へ出る。
        #expect(CatJamDrag.resolve(pulled: 2.5, velocity: 0, room: door) == .slide(positive: true, distance: 3))
    }

    @Test("曲がった先が壁・家具・猫でふさがっていれば曲がらず、いまの軸のまま指についていく")
    func doesNotTurnIntoWalls() {
        // 2 マス目からは下へ動けない。
        let blocked: (Int, Bool) -> Bool = { steps, isPositive in !(steps == 2 && isPositive) }
        #expect(CatJamDrag.turn(along: 2.0, across: 0.6, room: lane, canTurn: blocked) == nil)
        #expect(CatJamDrag.turn(along: 2.0, across: -0.6, room: lane, canTurn: blocked) == 2)
        #expect(CatJamDrag.turn(along: 1.0, across: 0.6, room: lane, canTurn: blocked) == 1)
    }

    @Test("道のり: 同じ軸が続いたら 1 つにまとめ、行って戻っただけなら消す（手数を増やさない）")
    func pathMergesLegs() {
        var path = CatJamDrag.Path()
        path.append(.horizontal, 2)
        path.append(.vertical, 0)
        path.append(.horizontal, 1)
        #expect(path.legs == [.init(axis: .horizontal, steps: 3)])
        path.append(.vertical, -2)
        path.append(.horizontal, -1)
        #expect(path.legs.map(\.direction) == [.right, .up, .left])
        #expect(path.columns == 2 && path.rows == -2)
        path.append(.horizontal, 1)
        path.append(.vertical, 2)
        #expect(path.legs == [.init(axis: .horizontal, steps: 3)])
        #expect(path.moves(cat: 4) == [CatJamMove(cat: 4, direction: .right, distance: 3)])
    }

    @Test("道のりは離すまで盤を動かさず、つかんだときの盤へ順に指せる")
    func pathAppliesToBoard() throws {
        // 灰の猫（横 2 マス）を右へ 2 マス、上へ 1 マス進めると、上の壁の灰ののれんの前に来る。
        let board = try #require(CatJamBoard.parse(["....", "gg..", "...."], doors: [CatJamDoor(.up, 2, width: 2, .gray)]))
        var path = CatJamDrag.Path()
        path.append(.horizontal, 2)
        path.append(.vertical, -1)
        let moved = try #require(path.applied(to: board, cat: 0))
        #expect(moved.positions[0] == CatJamCell(row: 0, column: 2))
        #expect(moved.turn == board.turn + 2)
        // 上の壁ののれんへそのまま押し込めば外へ出る（同じ軸の続きとしてまとまる）。
        path.append(.vertical, -1)
        #expect(path.legs.count == 2)
        let gone = try #require(path.applied(to: board, cat: 0))
        #expect(gone.positions[0] == nil)
        // 壁を突き抜ける道のりは指せない。
        var wrong = CatJamDrag.Path()
        wrong.append(.horizontal, 3)
        #expect(wrong.applied(to: board, cat: 0) == nil)
    }
}
