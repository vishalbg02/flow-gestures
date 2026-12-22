import XCTest
@testable import FlowCore

final class ProfileRepairTests: XCTestCase {
    private let missing = Tool("Old editor","org.example.Old")
    private let replacement = Tool("Local editor","org.example.Local")

    private func incoming() -> Config {
        var draft = Config()
        draft.profiles.append(Profile(missing.target,missing.title,
                                      [missing,Tool("Files","org.example.Files")],
                                      [.right:.tools,.bottom:.off]))
        draft.update(.right,app:missing.target,tuning:Tuning(key:nil,fresh:false,gain:1.5,inward:true))
        return draft
    }

    func testImportedAppMovesWithoutChangingRulesOrRewritingItsOwnTools() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let file = folder.appendingPathComponent("setup.json")
        var source = incoming()
        source.shortcut = true
        source.profiles[5].tools.append(try XCTUnwrap(Tool.shortcut("Launch project")))
        let local = Config()
        try Storage(file).save(source,previous:local)
        let before = try Data(contentsOf:file)
        let draft = try Storage.reviewImport(file)
        let repair = ProfileRepair.app(draft.profiles[5])
        let after = try repair.replacing(with:replacement,in:draft,local:local,installed:{ $0 == self.replacement.target }).get()
        var expected = draft
        expected.profiles[5].id = replacement.target
        expected.profiles[5].name = replacement.title
        XCTAssertEqual(after,expected)
        XCTAssertFalse(after.shortcut)
        XCTAssertEqual(after.resolve(.right,app:replacement.target).action,.tools)
        XCTAssertEqual(after.resolve(.bottom,app:replacement.target).action,.off)
        XCTAssertEqual(after.resolve(.right,app:missing.target).action,.volume)
        XCTAssertEqual(after.profiles[5].tools.first,missing)
        XCTAssertEqual(after.addedShortcuts(comparedTo:local),["Local editor  ·  Launch project"])
        XCTAssertEqual(try Data(contentsOf:file),before)
    }

    func testRefusesLocalAndExcludedDestinationsEvenWhenOmittedByImport() throws {
        let draft = incoming()
        let repair = ProfileRepair.app(draft.profiles[5])
        var local = Config()
        local.profiles.append(Profile(replacement.target.uppercased(),"Game",local.profiles[0].tools))
        local.profiles[5].excluded = true
        XCTAssertEqual(repair.replacing(with:replacement,in:draft,local:local,installed:{ $0 == self.replacement.target }),.failure(.conflict))
        XCTAssertEqual(repair.replacing(with:Tool("Safari","com.apple.SAFARI"),in:draft,local:Config(),installed:{ $0 != self.missing.target }),.failure(.conflict))
        XCTAssertFalse(ProfileRepair.app(draft.profiles[0]).canReplace(in:local))
        XCTAssertFalse(ProfileRepair.app(draft.profiles[1]).canReplace(in:local))
        XCTAssertFalse(repair.canReplace(in:draft))

        var excluded = draft
        excluded.profiles[5].excluded = true
        let after = try ProfileRepair.app(excluded.profiles[5]).replacing(with:replacement,in:excluded,local:Config(),installed:{ $0 == self.replacement.target }).get()
        XCTAssertEqual(after.resolve(.right,app:replacement.target,pinned:"*").action,.off)
    }

    func testReplaceOneAppAtCapacityOnlyChangesItsOwnSlot() throws {
        var draft = incoming()
        let shortcut = try XCTUnwrap(Tool.shortcut("Launch project"))
        let link = Tool("Docs","https://example.org")
        draft.profiles[0].tools.append(missing)
        draft.profiles[5].tools += [shortcut,link,Tool("Browser","org.example.Browser")]
        let p = draft.profiles[5]
        let repair = ProfileRepair.tool(p,missing)
        var expected = draft
        expected.profiles[5].tools[0] = replacement
        XCTAssertEqual(try repair.replacing(with:replacement,in:draft,local:draft,installed:{ $0 == self.replacement.target }).get(),expected)
        XCTAssertFalse(ProfileRepair.tool(p,shortcut).canReplace(in:draft))
        XCTAssertFalse(ProfileRepair.tool(p,link).canReplace(in:draft))
        XCTAssertEqual(repair.replacing(with:Tool("Browser","ORG.EXAMPLE.BROWSER"),in:draft,local:draft,installed:{ $0 != self.missing.target }),.failure(.duplicate))
        XCTAssertEqual(repair.replacing(with:replacement,in:expected,local:draft,installed:{ _ in true }),.failure(.stale))
    }

    func testUnavailableInvalidReappearedAndNonAppChoicesAreRejected() throws {
        let draft = incoming()
        let p = draft.profiles[5]
        for repair in [ProfileRepair.app(p),ProfileRepair.tool(p,missing)] {
            for invalid in [Tool("Link","https://example.org"),Tool("Bad","no-id"),try XCTUnwrap(Tool.shortcut("Build"))] {
                XCTAssertEqual(repair.replacing(with:invalid,in:draft,local:Config(),installed:{ $0 == invalid.target }),.failure(.invalid))
            }
            XCTAssertEqual(repair.replacing(with:replacement,in:draft,local:Config(),installed:{ _ in false }),.failure(.invalid))
            XCTAssertEqual(repair.replacing(with:replacement,in:draft,local:Config(),installed:{ _ in true }),.failure(.stale))
        }
    }
}
