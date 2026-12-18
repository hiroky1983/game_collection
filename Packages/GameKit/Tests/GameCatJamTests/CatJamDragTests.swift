import CoreGraphics
import Testing
@testable import GameCatJam

@Suite("ねこのおでかけのドラッグ（指につく・離して収まる・弾いて滑る）")
struct CatJamDragTests {
    /// 右へ 2 マス・左へ 1 マス動ける猫（右の壁に合うのれん）。
    private let open = CatJamDrag.Room(reachLow: 1, reachHigh: 2, exitLow: false, exitHigh: true)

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
        #expect(!CatJamDrag.shouldSwitchAxis(along: 0.8, across: 0.9))
        #expect(!CatJamDrag.shouldSwitchAxis(along: 0.1, across: 0.2))
    }

    @Test("つかんだまま角を曲がる: マスに収まった所で直角へ動かすと、そこまで進めて曲がる")
    func turnsAtCells() {
        // 下へ 2 マス進めた所で横へ動かす → 2 マス進めて曲がる。
        #expect(CatJamDrag.turn(along: 2.1, across: 0.5, room: open) == 2)
        // 左へ 1 マス（動ける端）で曲がる。
        #expect(CatJamDrag.turn(along: -0.9, across: -0.6, room: open) == -1)
        // マスの途中では曲がらない。
        #expect(CatJamDrag.turn(along: 1.5, across: 0.9, room: open) == nil)
        // 直角の動きが小さいうちは曲がらない。
        #expect(CatJamDrag.turn(along: 1.0, across: 0.2, room: open) == nil)
        // 動ける幅を越えた先のマスでは曲がらない（ぶつかった所まで）。
        #expect(CatJamDrag.turn(along: 3.0, across: 0.8, room: open) == nil)
        // 眠っている猫はその場で軸だけ選び直す。
        #expect(CatJamDrag.turn(along: 0.1, across: 0.6, room: CatJamDrag.Room(isAwake: false)) == 0)
    }
}
