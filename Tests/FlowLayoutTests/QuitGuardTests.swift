import AppKit
import XCTest
@testable import Flow

final class QuitGuardTests: XCTestCase {
    @MainActor func testQuittingAsksUnlessTheMacDoes() throws {
        let app = NSApplication.shared
        let suite = "test.flow." + UUID().uuidString, store = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { store.removePersistentDomain(forName:suite); QuitGuard.stayed = {} }
        let guardian = QuitGuard()
        guardian.preferences = store
        var asked = 0, stayed = 0, system = false, answer = (quit:false,silent:true)
        guardian.fromSystem = { system }
        guardian.ask = { _ in asked += 1; return answer }
        QuitGuard.stayed = { stayed += 1 }
        XCTAssertEqual(guardian.applicationShouldTerminate(app),.terminateCancel)
        XCTAssertEqual([asked,stayed],[1,1])
        // Keeping FLOW never turns the question off.
        XCTAssertNil(store.object(forKey:QuitGuard.askKey))
        system = true
        XCTAssertEqual(guardian.applicationShouldTerminate(app),.terminateNow)
        XCTAssertEqual(asked,1,"A restart is never held up")
        system = false; answer = (true,false)
        XCTAssertEqual(guardian.applicationShouldTerminate(app),.terminateNow)
        answer = (true,true)
        XCTAssertEqual(guardian.applicationShouldTerminate(app),.terminateNow)
        XCTAssertEqual(guardian.applicationShouldTerminate(app),.terminateNow)
        XCTAssertEqual(asked,3,"Don’t ask again")
    }
    @MainActor func testOnlyTheFirstStartOpensAWindow() throws {
        let suite = "test.flow." + UUID().uuidString, store = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { store.removePersistentDomain(forName:suite) }
        XCTAssertFalse(SetupCoordinator.welcomed(store))
        store.set(false,forKey:LiveResume.soundKey)
        XCTAssertTrue(SetupCoordinator.welcomed(store),"Gestures were used before")
        store.removeObject(forKey:LiveResume.soundKey)
        store.set(true,forKey:SetupCoordinator.completedKey)
        XCTAssertTrue(SetupCoordinator.welcomed(store))
    }
    @MainActor func testReturnKeepsFlowRunning() {
        _ = NSApplication.shared
        let alert = QuitGuard.alert(live:true)
        XCTAssertEqual(alert.buttons.map(\.title),["Keep Running","Quit FLOW"])
        XCTAssertEqual(alert.buttons[0].keyEquivalent,"\r")
        XCTAssertNotEqual(alert.buttons[1].keyEquivalent,"\r")
    }
}
