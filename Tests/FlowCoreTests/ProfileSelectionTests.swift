import XCTest
@testable import FlowCore

final class ProfileSelectionTests: XCTestCase {
    func testSelectiveImportPreservesLocalRulesAndChecksActualFallback() throws {
        var local = Config()
        local.key = .control
        local.shortcut = true
        local.update(.left,app:"*",action:.volume)
        var incoming = Config()
        incoming.width = 0.18
        incoming.profiles[1].bindings[.right] = .brightness
        incoming.profiles[1].tools.append(try XCTUnwrap(Tool.shortcut("Read later")))
        incoming.profiles[2].tools.append(try XCTUnwrap(Tool.shortcut("Build project")))
        incoming.profiles.removeLast()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let file = folder.appendingPathComponent("shared.json")
        try Storage(file).save(incoming,previous:local)
        let bytes = try Data(contentsOf:file)
        let imported = try Storage.reviewImport(file)
        let safari = incoming.profiles[1].id
        let choices = ProfileSelection(draft:imported,local:local)
        let proposal = try XCTUnwrap(choices.proposed([safari]))
        var expected = local
        expected.profiles[1] = incoming.profiles[1]
        XCTAssertEqual(proposal,expected)
        XCTAssertEqual(proposal.impacts(comparedTo:local).filter(\.changed).map(\.id),[safari])
        XCTAssertTrue(proposal.shortcut)
        XCTAssertEqual(proposal.addedShortcuts(comparedTo:local),["Safari  ·  Read later"])
        XCTAssertEqual(proposal.resolve(.left,app:safari).action,.volume)
        XCTAssertEqual(proposal.resolve(.right,app:safari).action,.brightness)
        XCTAssertEqual(proposal.tuning(for:.left,app:safari).key,.control)
        XCTAssertEqual(try Data(contentsOf:file),bytes)
    }

    func testMultipleAppsKeepExistingExclusionsAndSkipRemovals() throws {
        var local = Config()
        local.profiles[1].excluded = true
        var incoming = ProfilePreset.study.draft(in:Config())
        incoming.profiles[1].bindings[.right] = .brightness
        incoming.profiles.removeAll { $0.id == "com.apple.finder" }
        let safari = local.profiles[1].id
        let study = ProfilePreset.study.template.id
        let choices = ProfileSelection(draft:incoming,local:local)
        XCTAssertEqual(choices.entries.map(\.id),[safari,study])
        XCTAssertTrue(try XCTUnwrap(choices.entries.first).keepsExclusion)
        let proposal = try XCTUnwrap(choices.proposed([study,safari]))
        XCTAssertEqual(proposal.profiles.map(\.id),local.profiles.map(\.id) + [study])
        XCTAssertEqual(proposal.profiles[1].bindings[.right],.brightness)
        XCTAssertEqual(proposal.resolve(.right,app:safari,pinned:study).action,.off)
        XCTAssertNil(choices.proposed([]))
        XCTAssertNil(choices.proposed([safari,"*"]))
        XCTAssertNil(choices.proposed([study,"missing"]))
        XCTAssertNil(choices.proposed(["com.apple.finder"]))
        XCTAssertNil(ProfileSelection(draft:Config(),local:local).proposed([safari]))
    }

    func testAmbiguousIDsAndCapacityFailWithoutRemovingProfiles() throws {
        var local = Config()
        var incoming = Config()
        incoming.profiles[1].id = "COM.APPLE.SAFARI"
        let conflict = ProfileSelection(draft:incoming,local:local)
        XCTAssertTrue(try XCTUnwrap(conflict.entries.first).conflictsWithLocalID)
        XCTAssertNil(conflict.proposed(["COM.APPLE.SAFARI"]))
        incoming.profiles.append(local.profiles[1])
        XCTAssertTrue(ProfileSelection(draft:incoming,local:local).entries.isEmpty)
        while local.profiles.count < 100 {
            local.profiles.append(Profile("org.test.App\(local.profiles.count)","Example",local.profiles[0].tools))
        }
        XCTAssertNil(local.error)
        incoming = ProfilePreset.study.draft(in:Config())
        incoming.profiles[1].excluded = true
        let choices = ProfileSelection(draft:incoming,local:local)
        XCTAssertNil(choices.proposed([ProfilePreset.study.template.id,local.profiles[1].id]))
        XCTAssertTrue(try XCTUnwrap(choices.proposed([local.profiles[1].id])).profiles[1].excluded)
    }
}
