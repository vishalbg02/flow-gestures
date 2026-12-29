import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class MenuSessionTests: XCTestCase {
    @MainActor private func workspace() -> Workspace {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file)
        m.page = .controls
        m.config = Config() // Legacy slide rules exercise the warning state.
        m.menuPresented = true
        m.pinned = "*"
        return m
    }

    @MainActor func testOnlyExplicitConfirmationWithOneBuiltInTrackpadCanProceed() async throws {
        let m = workspace()
        let plan = try XCTUnwrap(MenuSession.snapshot(m,playback:false))
        XCTAssertEqual(plan.routes.map(\.trigger),[.right,.left,.top,.bottom,.corner,.media])
        XCTAssertEqual(plan.routes.map { plan.issue($0) },
                       ["Sound off","No display control",nil,"Player unavailable","Sound off","Player unavailable"])
        XCTAssertFalse(plan.allowsKeyless)
        for invalid: HardwareInventory? in [nil,.missing,.failed,.found(0,0),.found(2,0),.found(2,2)] {
            XCTAssertFalse(plan.canStart(m,inventory:invalid,playback:false))
        }
        XCTAssertTrue(plan.canStart(m,inventory:.found(2,1),playback:false))
        XCTAssertFalse(m.live || m.stabilize || m.sound.enabled || m.runtime.capturing)
        XCTAssertFalse(m.acceptsBackgroundGestures)
        XCTAssertFalse(FileManager.default.fileExists(atPath:m.store.file.path))
    }

    @MainActor func testConfirmationInvalidatesAcrossMenuPracticeAndProfileChanges() async throws {
        let m = workspace()
        let plan = try XCTUnwrap(MenuSession.snapshot(m,playback:true))
        let valid = { plan.canStart(m,inventory:.found(1,1),playback:true) }
        XCTAssertTrue(valid())
        m.menuPresented = false
        XCTAssertFalse(valid())
        m.menuPresented = true
        for page in [Page.compare,.test,.audit,.setup] {
            m.page = page
            XCTAssertNil(MenuSession.snapshot(m,playback:true))
            XCTAssertFalse(valid())
        }
        m.page = .controls
        m.runtime.running = true
        XCTAssertFalse(valid())
        m.runtime.running = false
        m.paused = true
        XCTAssertFalse(valid())
        m.paused = false
        m.draft = m.config
        XCTAssertFalse(valid())
        m.draft = nil
        m.picker = m.config.resolve(.top,app:"*")
        XCTAssertFalse(valid())
        m.picker = nil
        m.light = ScreenLevel(display:7,value:0.4)
        XCTAssertFalse(valid())
        // Moving the pointer to another adjustable display changes nothing.
        let plugged = MenuSession.snapshot(m,playback:true)
        m.light = ScreenLevel(display:8,value:0.9)
        XCTAssertNotNil(plugged)
        XCTAssertEqual(MenuSession.snapshot(m,playback:true),plugged)
        m.light = nil
        XCTAssertFalse(plan.canStart(m,inventory:.found(1,1),playback:false))
        m.pinned = "missing"
        XCTAssertNil(MenuSession.snapshot(m,playback:true))
        m.pinned = m.config.profiles[1].id
        XCTAssertFalse(valid())
        m.config.profiles[1].excluded = true
        XCTAssertNil(MenuSession.snapshot(m,playback:true))
        m.pinned = "*"
        XCTAssertFalse(valid())
        XCTAssertFalse(m.live || m.stabilize || m.sound.enabled || m.runtime.capturing)
    }

    @MainActor func testNoAvailableActionOrShortcutAloneCannotStart() async throws {
        let m = workspace()
        m.config.profiles[0].bindings[.top] = .keys
        let plan = try XCTUnwrap(MenuSession.snapshot(m,playback:false))
        XCTAssertEqual(plan.issue(plan.routes[2]),"Not set up")
        XCTAssertFalse(plan.hasAction)
        XCTAssertFalse(plan.canStart(m,inventory:.found(1,1),playback:false))
        XCTAssertFalse(m.live)
    }

    @MainActor func testWarningsTrackAvailableActionsAndPinWithoutStartingLiveInput() async throws {
        let m = workspace()
        let baseline = try XCTUnwrap(MenuSession.snapshot(m,playback:true))
        let check = await SessionRehearsal.run(baseline.scope)
        XCTAssertEqual(Set(check?.flagged[baseline.effectiveProfile] ?? []),[.top,.bottom])
        let offline = try XCTUnwrap(MenuSession.snapshot(m,playback:false))
        let limited = await SessionRehearsal.run(offline.scope)
        XCTAssertEqual(limited?.flagged[offline.effectiveProfile],[.top])
        m.pinned = "com.apple.Safari"
        m.config.update(.bottom,app:"com.apple.Safari",tuning:.bottomCenter(from:m.config.tuning(for:.bottom,app:"*")))
        let safari = try XCTUnwrap(MenuSession.snapshot(m,playback:true))
        let pinned = await SessionRehearsal.run(safari.scope)
        XCTAssertEqual(Set(pinned?.flagged[safari.effectiveProfile] ?? []),[.right,.top])
        m.pinned = "*"
        let restored = try XCTUnwrap(MenuSession.snapshot(m,playback:true))
        XCTAssertNotEqual(restored.scope,baseline.scope)
        let updated = await SessionRehearsal.run(restored.scope)
        XCTAssertEqual(updated?.flagged,check?.flagged)
        XCTAssertFalse(m.live || m.runtime.running || m.runtime.capturing || m.sound.enabled || m.stabilize)
        XCTAssertFalse(FileManager.default.fileExists(atPath:m.store.file.path))
    }

    @MainActor func testSessionReviewFitsMenuAndNeverConfirmsOnRender() async throws {
        _ = NSApplication.shared
        let m = workspace()
        m.config.update(.bottom,app:"*",tuning:.bottomCenter(from:m.config.tuning(for:.bottom,app:"*")))
        let plan = try XCTUnwrap(MenuSession.snapshot(m,playback:true))
        XCTAssertTrue(plan.allowsKeyless)
        for (name,inventory) in [("Ready",HardwareInventory.found(1,1)),("Unavailable",.found(3,2)),("Stale",.missing)] {
            let root = MenuSessionReview(plan:plan,inventory:inventory,current:name != "Stale",
                                         controls:{ XCTFail("Opened controls") },confirm:{ XCTFail("Started gestures") })
                .frame(width:334).buttonStyle(.plain).padding(16)
                .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
            let view = NSHostingView(rootView:root)
            let frame = CGRect(origin:.zero,size:view.fittingSize)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            XCTAssertLessThanOrEqual(frame.width,370)
            // Reserve space for title, profile selector and bottom navigation.
            XCTAssertLessThanOrEqual(frame.height + 125,570)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            if let path = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let output = URL(fileURLWithPath:path).appendingPathComponent("Menu\(name).png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
            }
        }
        XCTAssertFalse(m.live || m.sound.enabled || m.stabilize || m.runtime.running || m.runtime.capturing)
        XCTAssertFalse(FileManager.default.fileExists(atPath:m.store.file.path))
    }
}
