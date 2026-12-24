import XCTest
@testable import Flow
@testable import FlowCore

@MainActor private final class TestQuickToolsShortcut: QuickToolsShortcut {
    var voiceOverEnabled = false
    var available = true
    var reservations = 0
    var pressed: (@MainActor () -> Void)?
    private var changed: (@MainActor () -> Void)?

    func observeVoiceOver(_ changed: @escaping @MainActor () -> Void) { self.changed = changed }
    func setVoiceOver(_ enabled: Bool) {
        voiceOverEnabled = enabled
        changed?()
    }
    func reserve(_ chord:QuickToolsChord, pressed: @escaping @MainActor () -> Void) -> Bool {
        XCTAssertNil(self.pressed)
        XCTAssertFalse(voiceOverEnabled)
        reservations += 1
        guard available else { return false }
        self.pressed = pressed
        return true
    }
    func release() { pressed = nil }
}

final class QuickToolsShortcutTests: XCTestCase {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var file: URL { folder.appendingPathComponent("settings.json") }
    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath:folder.path) { try FileManager.default.removeItem(at:folder) }
    }

    @MainActor func testVoiceOverAtLaunchPreservesChoiceAndReleasesOnEveryTransition() async throws {
        let key = TestQuickToolsShortcut()
        var config = Config()
        config.shortcut = true
        try Storage(file).save(config,previous:Config())
        let before = try Data(contentsOf:file)
        key.voiceOverEnabled = true
        let model = Workspace(file:file,quickToolsKey:key)
        model.startShortcutMonitoring()
        XCTAssertTrue(model.voiceOverEnabled)
        XCTAssertEqual(model.shortcutStatus,"Reserved for VoiceOver")
        XCTAssertTrue(model.canUseTools)
        XCTAssertEqual(key.reservations,0)
        key.setVoiceOver(false)
        XCTAssertNotNil(key.pressed)
        XCTAssertEqual(model.shortcutStatus,"Registered")
        key.setVoiceOver(true)
        XCTAssertNil(key.pressed)
        model.registerKey() // Revalidation on app switch must not reclaim the key.
        XCTAssertEqual(key.reservations,1)
        XCTAssertTrue(model.config.shortcut)
        XCTAssertEqual(try Data(contentsOf:file),before)
        XCTAssertEqual(try Storage.load(model.store.backup),Config())
    }

    @MainActor func testSetupCannotArmShortcutDuringVoiceOverAndOptOutSurvivesRestart() async throws {
        let key = TestQuickToolsShortcut()
        let model = Workspace(file:file,quickToolsKey:key)
        model.page = .setup
        model.startShortcutMonitoring()
        key.setVoiceOver(true)
        XCTAssertFalse(model.enableSetupShortcut())
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
        XCTAssertEqual(key.reservations,0)
        key.setVoiceOver(false)
        XCTAssertTrue(model.enableSetupShortcut())
        XCTAssertTrue(try Storage.load(file).shortcut)
        key.setVoiceOver(true)
        var disabled = model.config
        disabled.shortcut = false
        model.commit(disabled)
        key.setVoiceOver(false)
        XCTAssertEqual(model.shortcutStatus,"Off")
        XCTAssertNil(key.pressed)
        let restarted = Workspace(file:file,quickToolsKey:key)
        restarted.startShortcutMonitoring()
        XCTAssertFalse(restarted.config.shortcut)
        XCTAssertEqual(key.reservations,1)
    }

    @MainActor func testVoiceOverExitRespectsPauseEverydayExclusionAndNewConflicts() async {
        let key = TestQuickToolsShortcut()
        let model = Workspace(file:file,quickToolsKey:key)
        model.config.shortcut = true
        key.voiceOverEnabled = true
        model.startShortcutMonitoring()
        model.paused = true
        key.setVoiceOver(false)
        XCTAssertEqual(model.shortcutStatus,"Paused")
        key.setVoiceOver(true)
        model.paused = false
        model.showingEveryday = true
        key.setVoiceOver(false)
        XCTAssertEqual(model.shortcutStatus,"Off")
        key.setVoiceOver(true)
        model.showingEveryday = false
        model.pinned = model.config.profiles[1].id
        model.config.profiles[1].excluded = true
        key.setVoiceOver(false)
        XCTAssertEqual(model.shortcutStatus,"Off in this app")
        XCTAssertEqual(key.reservations,0)
        key.setVoiceOver(true)
        model.config.profiles[1].excluded = false
        key.available = false
        key.setVoiceOver(false)
        XCTAssertEqual(key.reservations,1)
        XCTAssertTrue(model.shortcutStatus.contains("Unavailable"))
        XCTAssertNil(key.pressed)
        XCTAssertTrue(model.config.shortcut)
        XCTAssertTrue(model.canUseTools)
    }

    @MainActor func testQueuedPressIgnoredBeforeVoiceOverObservationArrives() async throws {
        let key = TestQuickToolsShortcut()
        let model = Workspace(file:file,quickToolsKey:key)
        model.config.shortcut = true
        model.startShortcutMonitoring()
        let queued = try XCTUnwrap(key.pressed)
        // A disabled rule makes any accidental dispatch visible in notice
        // without ever opening a picker or launching a tool.
        model.config.profiles[0].bindings[.shortcut] = .off
        key.voiceOverEnabled = true
        queued()
        XCTAssertEqual(model.notice,"")
        XCTAssertNil(model.picker)
    }
}
