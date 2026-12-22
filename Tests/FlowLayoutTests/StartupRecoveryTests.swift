import XCTest
import FlowCore
@testable import Flow

final class StartupRecoveryTests: XCTestCase {
    private var root: URL!
    private var journal: StartupJournal { StartupJournal(file:root.appendingPathComponent("startup")) }
    private var store: Storage { Storage(root.appendingPathComponent("settings.json")) }
    override func setUp() {
        root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }
    override func tearDown() {
        try? FileManager.default.removeItem(at:root)
    }
    @MainActor private func model() -> Workspace {
        Workspace(file:store.file,appearance:false,startup:journal)
    }

    @MainActor func testPauseSurvivesRelaunchAndResumeKeepsLiveOff() async throws {
        let first = model()
        XCTAssertFalse(first.paused)
        XCTAssertEqual(journal.read(),.starting)
        first.completeStartup()
        XCTAssertEqual(journal.read(),.ready)
        first.togglePause()
        XCTAssertEqual(journal.read(),.paused)
        let second = model()
        XCTAssertTrue(second.paused)
        XCTAssertFalse(second.needsRecovery)
        second.completeStartup()
        XCTAssertEqual(journal.read(),.paused)
        second.togglePause()
        XCTAssertFalse(second.paused)
        XCTAssertFalse(second.live)
        XCTAssertFalse(second.sound.enabled)
        XCTAssertFalse(second.stabilize)
        XCTAssertEqual(journal.read(),.ready)
    }

    @MainActor func testInterruptedStartupNeverRetriesSettingsUntilExplicitResume() async throws {
        var active = Config()
        active.flip = true
        try store.save(active,previous:Config())
        _ = model()
        let recovery = model()
        XCTAssertTrue(recovery.paused)
        XCTAssertTrue(recovery.needsRecovery)
        XCTAssertFalse(recovery.config.flip)
        recovery.completeStartup()
        XCTAssertEqual(journal.read(),.interrupted)
        let again = model()
        XCTAssertTrue(again.needsRecovery)
        again.togglePause()
        XCTAssertTrue(again.config.flip)
        XCTAssertFalse(again.paused)
        XCTAssertFalse(again.live)
        XCTAssertEqual(journal.read(),.ready)
    }

    @MainActor func testRestoreKeepsPauseAndPreservesBackup() async throws {
        var saved = Config()
        saved.reverse = true
        try store.save(Config(),previous:saved)
        let copy = try Data(contentsOf:store.backup)
        try journal.write(.starting)
        let m = model()
        XCTAssertTrue(m.canUndo)
        m.restoreWhilePaused()
        XCTAssertEqual(m.config,saved)
        XCTAssertEqual(try Data(contentsOf:store.backup),copy)
        XCTAssertEqual(try Storage.load(store.file),saved)
        XCTAssertTrue(m.paused)
        XCTAssertFalse(m.needsRecovery)
        XCTAssertEqual(journal.read(),.paused)
        XCTAssertTrue(model().paused)
    }

    @MainActor func testUnreadableProfilesRemainUntouchedUsingTemporaryDefaults() async throws {
        try store.save(Config(),previous:Config())
        let bad = Data("broken".utf8)
        try bad.write(to:store.file)
        try bad.write(to:store.backup)
        let m = model()
        XCTAssertTrue(m.needsRecovery)
        m.restoreWhilePaused()
        XCTAssertTrue(m.paused)
        m.togglePause()
        XCTAssertTrue(m.paused)
        m.resumeWithDefaults()
        XCTAssertFalse(m.paused)
        XCTAssertEqual(m.config,Config.factory)
        XCTAssertEqual(try Data(contentsOf:store.file),bad)
        XCTAssertTrue(model().needsRecovery)
    }

    @MainActor func testUnavailableStartupStorageFailsPaused() async throws {
        try Data("blocked".utf8).write(to:root)
        let m = model()
        XCTAssertTrue(m.paused)
        m.togglePause()
        XCTAssertTrue(m.paused)
        XCTAssertFalse(m.recoveryNote.isEmpty)
        XCTAssertFalse(m.live)
    }

    @MainActor func testInterruptedSessionCannotAccidentallyReplaceSavedProfiles() async throws {
        var active = Config()
        active.flip = true
        try store.save(active,previous:Config())
        try Data("unknown state".utf8).write(to:journal.file)
        let m = model()
        XCTAssertTrue(m.needsRecovery)
        m.commit(Config())
        XCTAssertNotNil(m.issue)
        XCTAssertEqual(try Storage.load(store.file),active)
        m.reviewPreviousSettings()
        XCTAssertEqual(try Storage.load(store.file),active)
        XCTAssertTrue(m.paused)
    }

    @MainActor func testPreviousSettingsReviewCannotSilentlyRemoveExclusions() async throws {
        var current = Config()
        current.profiles[1].excluded = true
        try store.save(current,previous:Config())
        let m = model()
        let original = try Data(contentsOf:store.file)
        let old = try Data(contentsOf:store.backup)
        m.reviewPreviousSettings()
        XCTAssertEqual(m.editorTab,3)
        XCTAssertEqual(m.draft,Config())
        XCTAssertEqual(m.config,current)
        XCTAssertEqual(m.draft?.removedExclusions(from:current).count,1)
        XCTAssertEqual(try Data(contentsOf:store.file),original)
        XCTAssertEqual(try Data(contentsOf:store.backup),old)
        m.draft = nil
        m.commit(current)
        XCTAssertEqual(try Data(contentsOf:store.backup),old)
        m.togglePause()
        m.reviewPreviousSettings()
        XCTAssertNil(m.draft)
        XCTAssertTrue(m.paused)
    }

    @MainActor func testFailedSaveFromReviewKeepsDraftAndNoSuccessMessage() async throws {
        var changed = Config()
        changed.reverse = true
        try store.save(Config(),previous:changed)
        let m = model()
        m.reviewPreviousSettings()
        XCTAssertEqual(m.draft,changed)
        let old = try Data(contentsOf:store.backup)
        try FileManager.default.removeItem(at:store.file)
        try FileManager.default.createDirectory(at:store.file,withIntermediateDirectories:false)
        m.commit(changed)
        XCTAssertNotNil(m.issue)
        XCTAssertEqual(m.draft,changed)
        XCTAssertEqual(m.config,Config())
        XCTAssertEqual(m.notice,"")
        XCTAssertEqual(try Data(contentsOf:store.backup),old)
    }

    @MainActor func testInvalidBackupCannotOverwriteHealthySettings() async throws {
        var value = Config()
        value.flip = true
        try store.save(value,previous:Config())
        let m = model()
        m.togglePause()
        try Data("invalid".utf8).write(to:store.backup)
        m.restoreWhilePaused()
        XCTAssertEqual(try Storage.load(store.file),value)
        XCTAssertEqual(m.config,value)
        XCTAssertTrue(m.paused)
        XCTAssertFalse(m.recoveryNote.isEmpty)
    }
}
