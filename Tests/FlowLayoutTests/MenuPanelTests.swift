import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class MenuPanelTests:XCTestCase {
    @MainActor func testPanelBlocksBackgroundInputAndRespectsExistingLocks() async {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file)
        XCTAssertTrue(m.acceptsBackgroundGestures)
        m.menuPresented = true
        XCTAssertFalse(m.acceptsBackgroundGestures)
        m.paused = true
        m.menuPresented = false
        XCTAssertFalse(m.acceptsBackgroundGestures)
        m.paused = false
        m.draft = m.config
        m.menuPresented = true
        m.menuPresented = false
        XCTAssertFalse(m.acceptsBackgroundGestures)
        m.draft = nil
        XCTAssertTrue(m.acceptsBackgroundGestures)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    @MainActor func testMenuLayoutAndIdleSafety() async throws {
        _ = NSApplication.shared
        for name in ["Dark","Light","Paused","Pinned"] {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let m = Workspace(file:file,appearance:name != "Light")
            m.paused = name == "Paused"
            if name == "Pinned" {
                m.pinned = m.config.profiles[1].id
                m.config.profiles[1].name = "An exceptionally long name for an application profile"
                m.config.update(.bottom,app:"*",tuning:.bottomCenter(from:m.config.tuning(for:.bottom,app:"*")))
            }
            let saved = m.config
            let root = MenuContent(session:m.runtime).environmentObject(m)
                .environment(\.colorScheme,m.dark ? .dark:.light)
                .background(m.dark ? Color(rgb:0x121620):Color(rgb:0xf6f7fc))
            let view = NSHostingView(rootView:root)
            let frame = CGRect(origin:.zero,size:view.fittingSize)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            XCTAssertLessThanOrEqual(frame.width,370)
            XCTAssertLessThanOrEqual(frame.height,570)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            if let path = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let output = URL(fileURLWithPath:path).appendingPathComponent("Menu\(name).png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
            }
            XCTAssertEqual(saved,m.config)
            XCTAssertNil(m.draft)
            XCTAssertNil(m.picker)
            XCTAssertFalse(m.runtime.running || m.runtime.capturing || m.live || m.stabilize || m.sound.enabled)
            XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
        }
    }
}
