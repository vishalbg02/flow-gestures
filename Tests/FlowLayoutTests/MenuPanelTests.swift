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

    @MainActor func testMenuSoundRequiresExplicitAvailableSession() async {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file)
        XCTAssertFalse(m.menuCanSetSound)
        m.menuPresented = true
        XCTAssertTrue(m.menuCanSetSound)
        for page in [Page.setup,.test,.audit,.compare] {
            m.page = page
            XCTAssertFalse(m.menuCanSetSound)
            m.enableMenuSound()
            XCTAssertFalse(m.sound.enabled)
        }
        m.page = .controls
        m.live = true
        XCTAssertFalse(m.menuCanSetSound)
        m.live = false
        m.showingEveryday = true
        XCTAssertFalse(m.menuCanSetSound)
        m.showingEveryday = false
        m.paused = true
        XCTAssertFalse(m.menuCanSetSound)
        m.paused = false
        m.draft = m.config
        XCTAssertFalse(m.menuCanSetSound)
        m.draft = nil
        XCTAssertTrue(m.menuCanSetSound)
        XCTAssertFalse(m.sound.enabled || m.live || m.stabilize)
    }

    func testInstructionsAreSpecificToTheSelectedRule() {
        var c = Config()
        func hint(_ edge:Trigger) -> String {
            LiveRoute(edge,config:c,app:"*",pinned:nil).movementHint
        }
        XCTAssertTrue(hint(.corner).contains("Tap twice"))
        c.update(.bottom,app:"*",tuning:.bottomCenter(from:Tuning(key:.control,fresh:true,gain:1)))
        XCTAssertTrue(hint(.bottom).contains("bottom center"))
        XCTAssertFalse(hint(.bottom).contains("Control"))
        XCTAssertTrue(hint(.media).contains("Control"))
        for edge in [Trigger.left,.right] {
            c.update(edge,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
            XCTAssertTrue(hint(edge).contains(edge == .left ? "right" : "left"))
            XCTAssertTrue(hint(edge).contains("up or down"))
        }
    }

    @MainActor func testHapticChoicesCoverEverySavedStrength() {
        XCTAssertEqual(MenuHaptics.choices.map(\.0),["off","light","standard","strong"])
        for style in MenuHaptics.choices.dropFirst().map(\.0) {
            var config = Config.personal
            config.haptics = true; config.hapticStyle = style
            XCTAssertNil(config.error)
        }
        let forces = ["light","standard","strong"].map { TouchCue.step.pulse(style:$0).force.rawValue }
        XCTAssertEqual(forces,forces.sorted()); XCTAssertEqual(Set(forces).count,3)
    }

    @MainActor func testMenuLayoutAndIdleSafety() async throws {
        _ = NSApplication.shared
        for name in ["Dark","Light","Paused","Pinned","Corner","Bottom","Practice","Long","GesturesTab","FeelTab","HapticsTab"] {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let m = Workspace(file:file,appearance:name != "Light")
            #if DEBUG
            m.simulatedFront = "com.apple.finder"
            #endif
            m.paused = name == "Paused"
            if name == "Practice" { m.page = .test }
            if name != "Paused" { m.light = ScreenLevel(display:1,value:0.56) }
            if name == "Long" {
                m.live = true
                m.liveNote = LiveInput.connectedNote
                m.config.update(.bottom,app:"*",tuning:Tuning(key:.command,fresh:true,gain:1,inward:true))
            }
            if name == "Pinned" {
                m.pinned = m.config.profiles[1].id
                m.config.profiles[1].name = "An exceptionally long name for an application profile"
                m.config.update(.bottom,app:"*",tuning:.bottomCenter(from:m.config.tuning(for:.bottom,app:"*")))
            }
            if name == "GesturesTab" { m.config.update(.topLeft,app:"*",action:.overview); m.config.update(.bottomRight,app:"*",action:.lock) }
            let saved = m.config
            let initial: Trigger = name == "Corner" ? .corner : name == "Bottom" ? .media : name == "Long" ? .bottom : .right
            let root = MenuContent(session:m.runtime,initialEdge:initial,initialTab:name == "GesturesTab" ? .gestures:name == "FeelTab" ? .feel:name == "HapticsTab" ? .haptics:.controls).environmentObject(m)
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
            XCTAssertLessThanOrEqual(frame.height,name.hasSuffix("Tab") ? 600:570)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            if let path = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let output = URL(fileURLWithPath:path).appendingPathComponent("Menu\(name).png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
            }
            XCTAssertEqual(saved,m.config)
            XCTAssertNil(m.draft)
            XCTAssertNil(m.picker)
            XCTAssertFalse(m.runtime.running || m.runtime.capturing || m.stabilize || m.sound.enabled)
            XCTAssertEqual(m.live,name == "Long")
            XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
        }
    }
}
