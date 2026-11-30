import Testing
@testable import GameCatSnake

@Suite("CatSnakeModule")
struct CatSnakeModuleTests {
    @Test("登録口の ID")
    func moduleID() {
        #expect(!CatSnakeModule().id.isEmpty)
    }
}
