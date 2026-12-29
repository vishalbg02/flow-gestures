import XCTest
import ServiceManagement
@testable import Flow

@MainActor final class LoginItemTests:XCTestCase {
    private var status = SMAppService.Status.notFound
    private var registered = 0
    private var store:UserDefaults!
    private let suite = "flow.tests." + UUID().uuidString
    override func setUp() async throws { store = UserDefaults(suiteName:suite); status = .notFound; registered = 0 }
    override func tearDown() async throws { store.removePersistentDomain(forName:suite) }

    private func item(_ path:String = "/Applications/FLOW.app",build:String = "1") -> LoginItem {
        LoginItem(status:{ self.status },register:{ self.registered += 1; self.status = .enabled },
                  unregister:{ self.status = .notRegistered },bundle:URL(fileURLWithPath:path),build:build,preferences:store)
    }

    func testTurnsOnAndOff() throws {
        XCTAssertFalse(item().on)
        XCTAssertTrue(item().undecided)
        try item().set(true)
        XCTAssertFalse(item().undecided)
        XCTAssertTrue(item().on)
        try item().set(true)
        XCTAssertEqual(registered,1)
        try item().set(false)
        XCTAssertFalse(item().on || item().undecided)
        item(build:"2").repair()
        XCTAssertEqual(registered,1, "Off stays off in a new build")
    }

    func testRepairsOncePerBuildAndRespectsSystemSettings() throws {
        try item().set(true)
        status = .notFound
        item().repair()
        XCTAssertFalse(item().on, "The user removed it in System Settings")
        item(build:"2").repair()
        XCTAssertTrue(item().on)
        status = .notRegistered
        item(build:"2").repair()
        XCTAssertFalse(item().on)
    }

    func testBuildFolderNeverAddsItself() throws {
        XCTAssertFalse(item("/tmp/.build/FLOW.app").installed)
        XCTAssertTrue(item(NSHomeDirectory() + "/Applications/FLOW.app").installed)
        try item().set(true)
        status = .notFound
        item("/tmp/.build/FLOW.app",build:"2").repair()
        XCTAssertEqual(registered,1)
    }
}
