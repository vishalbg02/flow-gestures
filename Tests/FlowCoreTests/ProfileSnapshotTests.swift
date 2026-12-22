import XCTest
@testable import FlowCore

final class ProfileSnapshotTests:XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var store:Storage { Storage(root.appendingPathComponent("settings.json")) }
    private var history:ProfileSnapshots { .init(settings:store.file) }
    private var folder:URL { root.appendingPathComponent("Snapshots") }
    private var first:URL { folder.appendingPathComponent("profile-1.json") }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath:root.path) { try FileManager.default.removeItem(at:root) }
    }

    func testHistoryIsOptInBoundedAndIndependentOfUndo() throws {
        XCTAssertTrue(try history.list().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath:root.path))
        let c = Config()
        try store.save(c,previous:c)
        let a = try Data(contentsOf:store.file), b = try Data(contentsOf:store.backup)
        for _ in 1...5 { try history.create(c) }
        let entries = try history.list()
        XCTAssertEqual(entries.count,5)
        XCTAssertThrowsError(try history.create(c))
        XCTAssertEqual(try history.list(),entries)
        let oldest = try XCTUnwrap(entries.first { $0.id == 1 })
        try history.remove(oldest)
        XCTAssertFalse(FileManager.default.fileExists(atPath:first.path))
        var changed = c
        changed.flip.toggle()
        try history.create(changed)
        XCTAssertThrowsError(try history.remove(oldest))
        XCTAssertThrowsError(try history.review(oldest,local:c))
        XCTAssertEqual(try Storage.load(first),changed)
        XCTAssertEqual(try Data(contentsOf:store.file),a)
        XCTAssertEqual(try Data(contentsOf:store.backup),b)
    }

    func testRestoringOnlyCreatesSafeImportDraft() throws {
        var local = Config(), old = Config()
        old.shortcut = true
        old.profiles[0].tools[0] = try XCTUnwrap(Tool.shortcut("Preview local app"))
        local.profiles[1].excluded = true
        var extra = Profile("com.example.ignored","Excluded game",local.profiles[0].tools)
        extra.excluded = true
        local.profiles.append(extra)
        try history.create(old)
        let entry = try XCTUnwrap(history.list().first)
        let draft = try history.review(entry,local:local)
        XCTAssertFalse(draft.shortcut)
        XCTAssertFalse(try Storage.load(first).shortcut)
        XCTAssertTrue(draft.profiles[1].excluded)
        XCTAssertEqual(draft.profiles.last,extra)
        XCTAssertFalse(draft.addedShortcuts(comparedTo:local).isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath:store.file.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath:store.backup.path))
    }

    func testRejectsUnsafeEntriesAndAllowsRemovingCorruptRegularFile() throws {
        var config = Config()
        config.profiles[1].name = " "
        XCTAssertThrowsError(try history.create(config))
        XCTAssertTrue(try history.list().isEmpty)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        try JSONEncoder().encode(config).write(to:first)
        let bad = try XCTUnwrap(history.list().first)
        XCTAssertThrowsError(try history.review(bad,local:Config()))
        try history.remove(bad)
        try Data(repeating:0,count:1_000_001).write(to:first)
        let huge = try XCTUnwrap(history.list().first)
        XCTAssertThrowsError(try history.review(huge,local:Config()))
        try history.remove(huge)
        try store.save(Config(),previous:Config())
        try FileManager.default.createSymbolicLink(at:first,withDestinationURL:store.file)
        XCTAssertThrowsError(try history.list())
        XCTAssertThrowsError(try history.create(Config()))
        XCTAssertEqual(try Storage.load(store.file),Config())
    }

    func testFullDraftCannotDropExistingExclusion() throws {
        var old = Config(), local = Config()
        while old.profiles.count < 100 {
            old.profiles.append(Profile("app.id\(old.profiles.count)","Local",old.profiles[0].tools))
        }
        local.profiles[1].id = "com.example.excluded"
        local.profiles[1].excluded = true
        try history.create(old)
        let entry = try XCTUnwrap(history.list().first)
        XCTAssertThrowsError(try history.review(entry,local:local))
    }
}