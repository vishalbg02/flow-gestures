import XCTest
import SwiftUI
@testable import Flow
import FlowCore

@MainActor private final class FakeRegistration:QuickToolsShortcut {
    var voiceOverEnabled = false
    var unavailable:QuickToolsChord?
    var current:QuickToolsChord?
    var onPress:(@MainActor () -> Void)?
    var onVoiceOver:(@MainActor () -> Void)?
    func observeVoiceOver(_ changed:@escaping @MainActor () -> Void) { onVoiceOver = changed }
    func reserve(_ chord:QuickToolsChord, pressed:@escaping @MainActor () -> Void) -> Bool {
        guard !voiceOverEnabled, chord != unavailable else { return false }
        current = chord
        onPress = pressed
        return true
    }
    func release() { onPress = nil; current = nil }
}

@MainActor private final class RecordingWindow:NSWindow {
    var focused = true
    override var isKeyWindow:Bool { focused }
}

final class ShortcutRecorderTests:XCTestCase {
    private let second = QuickToolsChord.recorded(code:3,flags:[.control,.option],characters:"f")

    func testRejectsBareKeysSystemCommandsAndUnsupportedFlags() {
        for flags:NSEvent.ModifierFlags in [[],.command,.shift,[.shift,.option],[.control,.function,.option]] {
            XCTAssertNotNil(QuickToolsChord.recorded(code:3,flags:flags,characters:"f").problem)
        }
        XCTAssertNotNil(QuickToolsChord.recorded(code:1,flags:[.command,.control],characters:"s").problem)
        XCTAssertNotNil(QuickToolsChord.recorded(code:49,flags:[.command,.control],characters:" ").problem)
        XCTAssertNotNil(QuickToolsChord.recorded(code:53,flags:[.control,.option],characters:"f").problem)
        XCTAssertNotNil(QuickToolsChord.recorded(code:3,flags:[.control,.option],characters:"text").problem)
        XCTAssertEqual(QuickToolsChord.recorded(code:49,flags:[.capsLock,.control,.option],characters:" "),.standard)
        XCTAssertEqual(second.label,"⌃⌥F")
        XCTAssertEqual(second.spoken,"Control Option F")
        XCTAssertEqual(second.carbonModifiers,QuickToolsChord.standard.carbonModifiers)
        XCTAssertNil(second.problem)
    }

    func testLocalPreferenceRoundTripResetAndMalformedValue() throws {
        let suite = "test.flow." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        second.persist(defaults)
        XCTAssertEqual(QuickToolsChord.load(defaults),second)
        QuickToolsChord.standard.persist(defaults)
        XCTAssertNil(defaults.data(forKey:QuickToolsChord.storageKey))
        let invalid = QuickToolsChord(keyCode:2,legend:"D",mask:0)
        defaults.set(try JSONEncoder().encode(invalid),forKey:QuickToolsChord.storageKey)
        XCTAssertEqual(QuickToolsChord.load(defaults),.standard)
    }

    @MainActor func testChangeAndConflictKeepPreviousReservationAndIgnoreQueuedPress() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let registration = FakeRegistration()
        let m = Workspace(file:file,quickToolsKey:registration)
        defer { for url in [file,m.store.backup] { try? FileManager.default.removeItem(at:url) } }
        m.page = .settings
        m.preferencesPane = .tools
        m.pinned = "*"
        m.startShortcutMonitoring()
        XCTAssertNil(m.changeShortcut(to:.standard))
        let saved = try Data(contentsOf:file)
        let original = registration.onPress
        m.editingShortcut = true
        XCTAssertFalse(m.canUseTools || m.acceptsBackgroundGestures)
        original?()
        XCTAssertNil(m.picker)
        registration.unavailable = second
        XCTAssertNotNil(m.changeShortcut(to:second))
        XCTAssertEqual(m.shortcutState,.registered)
        XCTAssertEqual(registration.current,.standard)
        XCTAssertEqual(m.shortcutChord,.standard)
        registration.unavailable = nil
        XCTAssertNil(m.changeShortcut(to:second))
        m.editingShortcut = false
        XCTAssertEqual(registration.current,second)
        XCTAssertEqual(try Data(contentsOf:file),saved)
        original?()
        XCTAssertNil(m.picker)
        registration.voiceOverEnabled = true
        registration.onVoiceOver?()
        XCTAssertNil(registration.current)
        XCTAssertNotNil(m.changeShortcut(to:.standard))
        registration.voiceOverEnabled = false
        registration.onVoiceOver?()
        XCTAssertEqual(registration.current,second)
        XCTAssertNil(m.changeShortcut(to:nil,reset:true))
        XCTAssertNil(registration.current)
        XCTAssertFalse(m.config.shortcut)
        XCTAssertEqual(m.shortcutChord,.standard)
        XCTAssertFalse(try Storage.load(file).shortcut)
    }

    @MainActor func testInvalidContextRegistrationConflictAndFailedWriteStayOff() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to:file)
        defer { try? FileManager.default.removeItem(at:file) }
        let driver = FakeRegistration()
        let m = Workspace(file:file.appendingPathComponent("settings.json"),quickToolsKey:driver)
        m.page = .controls
        XCTAssertNotNil(m.changeShortcut(to:second))
        m.page = .settings
        m.preferencesPane = .tools
        m.paused = true
        XCTAssertNotNil(m.changeShortcut(to:second))
        m.paused = false
        driver.unavailable = second
        XCTAssertNotNil(m.changeShortcut(to:second))
        driver.unavailable = nil
        XCTAssertNotNil(m.changeShortcut(to:second))
        XCTAssertNotNil(m.issue)
        XCTAssertNil(driver.current)
        XCTAssertFalse(m.config.shortcut)
        XCTAssertEqual(m.shortcutChord,.standard)
    }

    @MainActor func testFocusedFieldConsumesOnePressAndEscapeCancels() async throws {
        _ = NSApplication.shared
        let w = RecordingWindow(contentRect:NSRect(x:0,y:0,width:260,height:65),
                                styleMask:.borderless,backing:.buffered,defer:false)
        let field = ChordCapture.Field()
        w.contentView = field
        defer { w.contentView = nil }
        var events:[QuickToolsChord?] = []
        field.receive = { events.append($0) }
        XCTAssertTrue(w.makeFirstResponder(field))
        func key(_ code:UInt16,repeating:Bool = false) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[.option,.control],
                timestamp:0,windowNumber:w.windowNumber,context:nil,characters:"f",
                charactersIgnoringModifiers:"f",isARepeat:repeating,keyCode:code))
        }
        w.focused = false
        XCTAssertFalse(field.performKeyEquivalent(with:try key(3)))
        w.focused = true
        XCTAssertTrue(field.performKeyEquivalent(with:try key(3,repeating:true)))
        XCTAssertTrue(events.isEmpty)
        XCTAssertTrue(field.performKeyEquivalent(with:try key(3)))
        XCTAssertEqual(events,[second])
        XCTAssertFalse(field.performKeyEquivalent(with:try key(3)))
        let next = ChordCapture.Field()
        w.contentView = next
        next.receive = { events.append($0) }
        XCTAssertTrue(w.makeFirstResponder(next))
        next.keyDown(with:try key(53))
        XCTAssertEqual(events,[second,nil])
    }

    @MainActor func testShortcutSheetInBothAppearancesWithoutRegistration() async throws {
        _ = NSApplication.shared
        for dark in [true,false] {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let driver = FakeRegistration()
            let m = Workspace(file:file,appearance:dark,quickToolsKey:driver)
            m.page = .settings
            m.preferencesPane = .tools
            let view = NSHostingView(rootView:ShortcutRecorder(initial:dark ? .standard:second)
                .environmentObject(m).environment(\.colorScheme,dark ? .dark:.light)
                .background(Color(nsColor:.windowBackgroundColor)))
            let frame = CGRect(origin:.zero,size:view.fittingSize)
            XCTAssertLessThanOrEqual(frame.width,490)
            XCTAssertLessThanOrEqual(frame.height,480)
            let window = NSWindow(contentRect:frame,styleMask:.borderless,backing:.buffered,defer:false)
            window.contentView = view
            window.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let path = URL(fileURLWithPath:dir).appendingPathComponent(dark ? "ShortcutDark.png":"ShortcutLight.png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:path)
            }
            XCTAssertNil(driver.current)
            XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
        }
    }
}
