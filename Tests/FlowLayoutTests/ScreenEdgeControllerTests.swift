import XCTest
@testable import Flow
@testable import FlowCore
import AppKit

final class ScreenEdgeControllerTests: XCTestCase {
    @MainActor func testDisplayChoiceCannotSilentlyBroadenOrReconnect() async {
        let controller = ScreenEdgeController()
        let frame = CGRect(x:0,y:0,width:1200,height:900)
        let a = ScreenEdgeController.Screen(id:7,name:"Display",display:.init(frame:frame,visible:frame,id:7))
        let b = ScreenEdgeController.Screen(id:8,name:"Display",display:.init(frame:frame,visible:frame,id:8))
        XCTAssertFalse(controller.selectionAvailable)
        controller.updateScreens([a])
        XCTAssertTrue(controller.selectionAvailable)
        controller.settings.displayID = 7
        controller.updateScreens([b],changed:true)
        XCTAssertFalse(controller.selectionAvailable)
        XCTAssertEqual(controller.settings.displayID,7)
        XCTAssertFalse(controller.notice.isEmpty)
        controller.updateScreens([a],changed:true)
        XCTAssertTrue(controller.selectionAvailable)
        XCTAssertFalse(controller.enabled)
        controller.updateScreens([])
        XCTAssertFalse(controller.selectionAvailable)
    }

    @MainActor func testAvailabilityTracksSelectedDisplayWhenSharedEdgesChange() async {
        let controller = ScreenEdgeController()
        func screen(_ id:UInt32, _ x:CGFloat) -> ScreenEdgeController.Screen {
            let frame = CGRect(x:x,y:0,width:1200,height:900)
            return .init(id:id,name:"Display",display:.init(frame:frame,visible:frame,id:id))
        }
        let left = screen(1,-1200), middle = screen(2,0), right = screen(3,1200)
        controller.settings.displayID = middle.id
        controller.updateScreens([middle,left,right])
        XCTAssertTrue(controller.selectionAvailable)
        XCTAssertTrue(controller.availableSides.isEmpty)
        controller.updateScreens([middle,left],changed:true)
        XCTAssertEqual(controller.availableSides,[.right])
        controller.settings.side = .left
        XCTAssertTrue(controller.availableSides.isEmpty)
        controller.updateScreens([middle],changed:true)
        XCTAssertEqual(controller.availableSides,[.left])
        controller.updateScreens([left],changed:true)
        XCTAssertTrue(controller.availableSides.isEmpty)
        XCTAssertEqual(controller.settings.displayID,middle.id)
        XCTAssertFalse(controller.enabled)
    }

    @MainActor func testChordOptionsAlwaysRequireExactlyTwoModifiers() async {
        let controller = ScreenEdgeController()
        XCTAssertEqual(controller.chord.flags,[.control,.option])
        for chord in ScreenEdgeController.Chord.allCases {
            XCTAssertEqual(chord.flags.rawValue.nonzeroBitCount,2)
            XCTAssertFalse(chord.flags.contains(.command))
            XCTAssertNotEqual(chord.flags,[.option,.shift]) // Reserved for precision slides.
        }
    }

    @MainActor func testPausedAndPracticePreventEnabling() async {
        let m = Workspace(file:URL.temporaryDirectory.appending(path:UUID().uuidString))
        XCTAssertFalse(m.screenEdge.enabled)
        m.paused = true
        m.screenEdge.start(m)
        XCTAssertFalse(m.screenEdge.enabled)
        m.paused = false
        m.runtime.running = true
        m.screenEdge.start(m)
        XCTAssertFalse(m.screenEdge.enabled)
    }

    @MainActor func testPauseAndSleepDisarmBeforeAnyPolling() async {
        let m = Workspace(file:URL.temporaryDirectory.appending(path:UUID().uuidString))
        let config = m.config
        m.screenEdge.start(m)
        XCTAssertTrue(m.screenEdge.enabled)
        m.endLive("Stopped for sleep")
        XCTAssertFalse(m.screenEdge.enabled)
        m.screenEdge.start(m)
        m.togglePause()
        XCTAssertFalse(m.screenEdge.enabled)
        XCTAssertNil(m.picker)
        XCTAssertEqual(m.config,config)
    }
}
