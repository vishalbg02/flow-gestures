import XCTest
@testable import Flow
@testable import FlowCore
import AppKit
import SwiftUI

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

    @MainActor func testEditorAndRecoveryNeverArmDwell() async {
        let m = Workspace(file:URL.temporaryDirectory.appending(path:UUID().uuidString))
        m.editingShortcut = true
        m.screenEdge.start(m)
        XCTAssertFalse(m.screenEdge.enabled)
        m.editingShortcut = false
        m.draft = m.config
        m.screenEdge.start(m)
        XCTAssertFalse(m.screenEdge.enabled)
        XCTAssertNil(m.picker)
    }

    @MainActor func testMeasurementEntryRequiresValidIncrementAndRange() async {
        let accepted = ScreenEdgeMeasurement.accepted
        for text in ["","abc","1350.0","149","151","-450","10000",String(Int.max) + "0"] {
            XCTAssertNil(accepted(text,150...1500,50))
        }
        XCTAssertNil(accepted("20",10...90,0))
        XCTAssertEqual(accepted("0",0...3000,50),0)
        XCTAssertEqual(accepted("1500",150...1500,50),1500)
        XCTAssertEqual(accepted("299",250...450,1),299)
    }

    @MainActor func testCustomDiagramFitsWithoutActivationOrPersistence() async throws {
        _ = NSApplication.shared
        let file = URL.temporaryDirectory.appending(path:UUID().uuidString)
        let m = Workspace(file:file)
        let controller = m.screenEdge
        let initial = m.config
        let first = CGRect(x:0,y:0,width:1200,height:900)
        let second = CGRect(x:1200,y:-380,width:900,height:740)
        controller.updateScreens([
            .init(id:1,name:"Built-in display",display:.init(frame:first,visible:first,id:1)),
            .init(id:2,name:"Studio",display:.init(frame:second,visible:second,id:2))
        ])
        controller.settings.displayID = 1
        controller.settings.custom = try XCTUnwrap(ScreenEdgeDwell.Zone(start:17,end:82))
        controller.settings.delay = .quick
        controller.settings.cooldownMS = 1000
        controller.chord = .controlShift
        for dark in [true,false] {
            let root = Card { ScreenEdgeRow(controller:controller,refreshOnAppear:false) }
                .environmentObject(m).frame(width:dark ? 710 : 510).padding(16)
                .background(Color(rgb:dark ? 0x0e141e:0xf3f6fb))
                .environment(\.colorScheme,dark ? .dark:.light)
            let view = NSHostingView(rootView:root)
            let frame = CGRect(origin:.zero,size:view.fittingSize)
            XCTAssertLessThanOrEqual(frame.width,dark ? 742:542)
            XCTAssertLessThan(frame.height,690)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:image)
            if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let target = URL(fileURLWithPath:dir).appendingPathComponent(dark ? "ScreenEdgeDark.png":"ScreenEdgeLight.png")
                try XCTUnwrap(image.representation(using:.png,properties:[:])).write(to:target)
            }
            XCTAssertFalse(controller.enabled)
            XCTAssertEqual(controller.settings.custom?.start,17)
            XCTAssertEqual(controller.settings.custom?.end,82)
        }
        controller.restoreDefaults()
        XCTAssertEqual(controller.chord,.controlOption)
        XCTAssertEqual(controller.settings,ScreenEdgeDwell.Settings())
        XCTAssertEqual(controller.screens.count,2)
        XCTAssertEqual(m.config,initial)
        XCTAssertFalse(controller.enabled || m.live || m.sound.enabled)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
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
