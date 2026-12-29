import AppKit
import XCTest
import FlowCore
@testable import Flow

final class BackgroundFocusTests: XCTestCase {
    private let own = "local.flow.studio"

    @MainActor func testClosedWindowTargetsTheAppBehindFlow() throws {
        // Closing the window leaves FLOW in front with nothing on screen.
        let behind = try XCTUnwrap(LiveTarget.current(front:own,own:own,last:"example.app",dashboard:false,windowOpen:false,shown:"example.app"))
        XCTAssertEqual(behind.foreground,"example.app")
        XCTAssertEqual(behind.profileApp,"example.app")
        XCTAssertFalse(behind.inControls)
        for last in ["",own,"com.apple.loginwindow"] {
            XCTAssertEqual(LiveTarget.current(front:own,own:own,last:last,dashboard:false,windowOpen:false,shown:"")?.foreground,"com.apple.finder")
        }
    }

    @MainActor func testOpenWindowAndLockScreenKeepTheirRules() {
        XCTAssertNil(LiveTarget.current(front:own,own:own,last:"example.app",dashboard:false,windowOpen:true,shown:"example.app"))
        XCTAssertEqual(LiveTarget.current(front:own,own:own,last:"example.app",dashboard:true,windowOpen:true,shown:"example.app")?.inControls,true)
        XCTAssertEqual(LiveTarget.current(front:"other.app",own:own,last:"",dashboard:false,windowOpen:false,shown:"")?.foreground,"other.app")
        XCTAssertNil(LiveTarget.current(front:"com.apple.loginwindow",own:own,last:"example.app",dashboard:false,windowOpen:false,shown:""))
        XCTAssertNil(LiveTarget.current(front:nil,own:own,last:"example.app",dashboard:false,windowOpen:false,shown:""))
    }

    @MainActor func testOnlyRealWindowsCount() {
        _ = NSApplication.shared
        let box = NSRect(x:-4000,y:-4000,width:80,height:80)
        let window = NSWindow(contentRect:box,styleMask:[.titled,.closable],backing:.buffered,defer:false)
        let panel = NSPanel(contentRect:box,styleMask:[.titled,.nonactivatingPanel],backing:.buffered,defer:false)
        let display = NSWindow(contentRect:box,styleMask:[.borderless],backing:.buffered,defer:false)
        for item in [window,panel,display] { item.isReleasedWhenClosed = false }
        XCTAssertFalse(BackgroundFocus.hasWindow([window]))
        window.orderBack(nil); panel.orderBack(nil); display.orderBack(nil)
        XCTAssertTrue(BackgroundFocus.hasWindow([window]))
        XCTAssertFalse(BackgroundFocus.hasWindow([panel,display]))
        window.close(); panel.close(); display.close()
        XCTAssertFalse(BackgroundFocus.hasWindow([window]))
    }

    @MainActor func testPinnedPointerReturnsToWhereTheSlideBegan() {
        let pin = PointerPin()
        var now = CGPoint(x:10,y:20), placed = [CGPoint](), freed = 0
        pin.driver = .init(locate:{ now },place:{ placed.append($0); now = $0 },free:{ freed += 1 })
        pin.release()
        XCTAssertEqual(freed,0)
        pin.hold(button:false)
        now = CGPoint(x:40,y:90)
        pin.hold(button:false)
        XCTAssertEqual(placed,[CGPoint(x:10,y:20),CGPoint(x:10,y:20)])
        pin.hold(button:true)
        XCTAssertFalse(pin.holding)
        XCTAssertEqual([placed.count,freed],[2,1],"A pressed button lets go at once")
    }

    func testPermissionStepsMatchTheMacOSVersion() {
        XCTAssertEqual(AccessPane(major:15,minor:6).name,"Accessibility")
        XCTAssertEqual(AccessPane(major:26,minor:4).name,"Accessibility")
        XCTAssertEqual(AccessPane(major:27,minor:2).name,"Device Control and Data Access")
        for (major,minor) in [(27,3),(28,0)] {
            let pane = AccessPane(major:major,minor:minor)
            XCTAssertEqual(pane.name,"System & App Protection Override")
            XCTAssertTrue(pane.short.contains("Recently Requested") && pane.short.contains("Override System Protections"))
        }
    }

    func testAccessIsCheckedForEveryAppWhereMacOSCanTell() {
        let asks = (SystemAccess.options() as NSDictionary).count
        if #available(macOS 27.3,*) { XCTAssertEqual(asks,2) }
        XCTAssertEqual((SystemAccess.options(prompt:true) as NSDictionary)["AXTrustedCheckOptionPrompt"] as? Bool,true)
        XCTAssertEqual((SystemAccess.options() as NSDictionary)["AXTrustedCheckOptionPrompt"] as? Bool,false)
    }

    @MainActor func testAccessIsRequestedOnClickAndNeverByItselfInTests() async throws {
        let trusted = SystemAccess.trusted, request = SystemAccess.request, clear = SystemAccess.clearStale
        defer { SystemAccess.trusted = trusted; SystemAccess.request = request; SystemAccess.clearStale = clear }
        var asked = 0, opened = [URL](), steps = [String]()
        SystemAccess.trusted = { false }
        SystemAccess.request = { asked += 1; steps.append("ask"); return false }
        SystemAccess.clearStale = { await MainActor.run { steps.append("clear") } }
        let suite = "test.flow." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,preferences:defaults)
        m.openDestination = { opened.append($0); return true }
        m.refreshAccess()
        XCTAssertFalse(m.accessAllowed)
        // Nothing asks while every chosen gesture works without permission.
        m.config = Config.personal
        for edge in [Trigger.left,.right,.top,.bottom] { m.config.update(edge,app:"*",action:.keylight) }
        for spot in Trigger.allCases where spot.doubleTap { m.config.update(spot,app:"*",action:.off) }
        XCTAssertFalse(m.config.needsAccess || m.accessWanted)
        m.config.update(.top,app:"*",action:.zoom)
        XCTAssertTrue(m.accessWanted)
        m.skipAccess()
        XCTAssertFalse(m.accessWanted)
        XCTAssertEqual(asked,0)
        let first = m.requestAccess()
        XCTAssertNil(m.requestAccess(),"A second click waits for the first")
        await first?.value
        XCTAssertEqual(steps,["clear","ask"])
        XCTAssertFalse(m.askingAccess)
        XCTAssertEqual(opened,[SystemAccess.settings])
        SystemAccess.trusted = { true }
        m.refreshAccess()
        XCTAssertTrue(m.accessAllowed)
        // A working permission is never reset.
        XCTAssertNil(m.requestAccess())
        XCTAssertEqual(steps,["clear","ask"])
    }
}
