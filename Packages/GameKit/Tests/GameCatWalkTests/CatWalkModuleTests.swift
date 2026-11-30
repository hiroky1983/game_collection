import Testing
@testable import GameCatWalk

@Suite("CatWalkModule")
struct CatWalkModuleTests {
    @Test("登録口の ID")
    func moduleID() {
        #expect(!CatWalkModule().id.isEmpty)
    }
}
