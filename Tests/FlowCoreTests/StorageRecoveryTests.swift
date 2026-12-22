import XCTest
@testable import FlowCore

final class StorageRecoveryTests: XCTestCase {
    private let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var store:Storage { Storage(root.appendingPathComponent("settings.json")) }
    override func tearDown() { try? FileManager.default.removeItem(at:root) }

    func testPrimaryWriteFailureReturnsExactOriginalBackup() throws {
        var active = Config()
        active.reverse = true
        try store.save(active,previous:Config())
        let current = try Data(contentsOf:store.file)
        let undo = try Data(contentsOf:store.backup)
        var changed = active
        changed.flip = true
        var attempted = false
        XCTAssertThrowsError(try store.save(changed,previous:active) { _ in
            attempted = true
            XCTAssertEqual(try Storage.load(self.store.backup),active)
            throw CocoaError(.fileWriteOutOfSpace)
        })
        XCTAssertTrue(attempted)
        XCTAssertEqual(try Data(contentsOf:store.file),current)
        XCTAssertEqual(try Data(contentsOf:store.backup),undo)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:root.path).count,2)
        try store.save(changed,previous:active)
        XCTAssertEqual(try Storage.load(store.file),changed)
        XCTAssertEqual(try Storage.load(store.backup),active)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:root.path).count,2)
    }

    func testFailedFirstSaveLeavesNoSpuriousBackup() throws {
        XCTAssertThrowsError(try store.save(Config(),previous:Config()) { _ in throw CocoaError(.fileWriteNoPermission) })
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath:root.path).isEmpty)
    }

    func testRejectOversizeAndNonregularFilesBeforeChangingAnything() throws {
        let manager = FileManager.default
        try store.save(Config(),previous:Config())
        let current = try Data(contentsOf:store.file)
        let bad = root.appendingPathComponent("huge")
        try Data(repeating:32,count:1_000_001).write(to:bad)
        XCTAssertThrowsError(try Storage.load(bad)) { XCTAssertEqual(($0 as? CocoaError)?.code,.fileReadTooLarge) }
        XCTAssertThrowsError(try Storage.load(root))
        try manager.removeItem(at:store.backup)
        try manager.createSymbolicLink(at:store.backup,withDestinationURL:store.file)
        XCTAssertThrowsError(try Storage.load(store.backup))
        XCTAssertThrowsError(try store.save(Config(),previous:Config()))
        XCTAssertEqual(try Data(contentsOf:store.file),current)
        XCTAssertEqual(try manager.destinationOfSymbolicLink(atPath:store.backup.path),store.file.path)
    }
}
