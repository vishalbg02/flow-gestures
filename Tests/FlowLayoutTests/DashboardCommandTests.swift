import XCTest
import FlowCore
@testable import Flow

final class DashboardCommandTests: XCTestCase {
    @MainActor func testLocalNavigationIsReadOnlyAndAddIsScopedToRules() async {
        let file = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file)
        for page in Page.allCases {
            m.page = page
            XCTAssertEqual(DashboardAction.addProfile.allowed(in:m),page == .gestures || page == .profiles)
        }
        var searches = 0
        DashboardAction.find.perform(in:m) { searches += 1 }
        DashboardAction.settings.perform(in:m) { searches += 1 }
        XCTAssertEqual(searches,1)
        XCTAssertEqual(m.page,.settings)
        XCTAssertFalse(DashboardAction.reviewBackup.allowed(in:m))
        XCTAssertFalse(m.live || m.runtime.running || m.sound.enabled || m.stabilize)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    @MainActor func testShortcutRechecksAvailabilityAfterOpeningMenu() async {
        let m = Workspace(file:URL.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        m.page = .profiles
        m.canUndo = true
        let available = DashboardAction.allCases.filter { $0.allowed(in:m) }
        XCTAssertEqual(available.count,4)
        for index in 0..<6 {
            switch index {
            case 0: m.draft = m.config
            case 1: m.draft = nil; m.menuPresented = true
            case 2: m.menuPresented = false; m.runtime.running = true
            case 3: m.runtime.running = false; m.issue = "Pending"
            case 4: m.issue = nil; m.showingEveryday = true
            default: m.showingEveryday = false; m.picker = m.config.resolve(.shortcut,app:"*")
            }
            for action in available {
                XCTAssertFalse(action.allowed(in:m))
                if action != .addProfile { action.perform(in:m) { XCTFail("Unexpected search") } }
            }
            XCTAssertEqual(m.page,.profiles)
        }
        m.picker = nil
        m.togglePause()
        XCTAssertTrue(DashboardAction.settings.allowed(in:m))
        XCTAssertTrue(DashboardAction.find.allowed(in:m))
        XCTAssertFalse(DashboardAction.addProfile.allowed(in:m))
        XCTAssertFalse(DashboardAction.reviewBackup.allowed(in:m))
    }
}
