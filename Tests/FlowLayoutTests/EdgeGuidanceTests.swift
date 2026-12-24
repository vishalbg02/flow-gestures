import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class EdgeGuidanceTests: XCTestCase {
    @MainActor func testControlsProbeBelongsToItsActualWindow() async {
        _ = NSApplication.shared
        let owner = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
                              initialConfig:.personal)
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:850,height:800),styleMask:[.titled,.resizable],
                              backing:.buffered,defer:false)
        let host = NSHostingView(rootView:Controls().environmentObject(owner))
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(owner.controlsWindow.window === window)
        window.contentView = nil
        XCTAssertNil(owner.controlsWindow.window)
    }

    func testHintsFollowTheSelectedProfileAndKey() throws {
        let config = Config.personal
        func hint(_ frame:Frame, key:Press = .clear, sound:Bool = true, click:Bool = false) -> String? {
            let guide = EdgeGuidance(frame,config:config,app:"*",pin:nil,sound:sound)
            var router = LiveRouter()
            router.sample(.clear,at:0,button:false)
            _ = router.receive(frame,config:config,app:"*",current:key,button:click,soundEnabled:sound)
            return guide?.hint(router:router,down:true,matched:false)
        }
        XCTAssertNil(hint(Frame(1,0.5,0.5)))
        XCTAssertTrue(try XCTUnwrap(hint(Frame(1,0.96,0.5),sound:false)).contains("Sound"))
        XCTAssertTrue(try XCTUnwrap(hint(Frame(1,0.96,0.5),click:true)).contains("without clicking"))
        XCTAssertTrue(try XCTUnwrap(hint(Frame(1,0.04,0.5))).contains("Move right"))
        for y in [0.04,0.96] {
            XCTAssertTrue(try XCTUnwrap(hint(Frame(1,0.5,y))).contains("Option"))
            XCTAssertTrue(try XCTUnwrap(hint(Frame(1,0.5,y),key:.one(.option))).contains(y < 0.5 ? "Move up" : "Move down"))
        }
    }
}
