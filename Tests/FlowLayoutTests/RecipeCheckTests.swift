import XCTest
import FlowCore
@testable import Flow

final class RecipeCheckTests: XCTestCase {
    private let sample = [WorkflowStep(app:"com.apple.Safari",trigger:.right),
                          WorkflowStep(app:"*",trigger:.media,delay:5)]
    private func preview(_ steps:[WorkflowStep], _ config:Config = Config(), pin:String? = nil) -> Workflow {
        Workflow(steps:steps,config:config,capabilities:WorkflowCapabilities(),pinned:pin)
    }

    func testBothFormatsStayPreviewOnlyEvenAfterEditing() throws {
        for data in [try WorkflowRecipe.encode(sample),try WorkflowRecipe.encodeChecks(preview(sample))] {
            var imported = try WorkflowRecipe.decode(data)
            XCTAssertTrue(imported.allSatisfy(\.imported))
            imported[0].app = "*"
            imported[0].trigger = .shortcut
            XCTAssertNil(imported[0].expectedAction)
            XCTAssertNil(WorkflowRun(steps:imported,config:Config(),pinned:nil,imported:false,ignoringPin:false))
        }
    }

    func testComparesLocalRulesAndPinWithoutSharingToolDestinations() throws {
        var source = Config()
        source.profiles[1].tools = [Tool("Private","https://example.org/secret"),try XCTUnwrap(Tool.shortcut("Local"))]
        let data = try WorkflowRecipe.encodeChecks(preview(sample,source))
        let json = String(decoding:data,as:UTF8.self)
        for value in ["Private","secret","Local","https://","flow-shortcut:"] { XCTAssertFalse(json.contains(value)) }
        var imported = try WorkflowRecipe.decode(data)
        XCTAssertEqual(preview(imported).comparison,"2 of 2 expected actions match this preview")
        let pinned = preview(imported,pin:"*")
        XCTAssertEqual(pinned.comparison,"1 of 2 expected actions match this preview")
        XCTAssertTrue(pinned.results[0].warnings.contains { $0.contains("Recipe expects") })
        imported[0].delay = 15
        XCTAssertEqual(imported[0].expectedAction,.tools)
        imported[0].trigger = .bottom
        XCTAssertNil(imported[0].expectedAction)
        XCTAssertEqual(preview(imported).comparison,"The expected action matches this preview")
        let stripped = try WorkflowRecipe.decode(WorkflowRecipe.encode(imported))
        XCTAssertNil(preview(stripped).comparison)
    }

    func testChecksRejectWrongTriggerActionDuplicateAndNull() throws {
        let bytes = try WorkflowRecipe.encodeChecks(preview(sample))
        let json = String(decoding:bytes,as:UTF8.self)
        for (token,replacement) in [("\"Quick Tools\"","null"),("\"Quick Tools\"","\"Mute\""),
                                   ("\"expectedAction\"","\"expectedAction\" : \"Disabled\", \"expectedAction\""),
                                   ("\"version\" : 2","\"version\" : 1")] {
            let altered = json.replacingOccurrences(of:token,with:replacement)
            XCTAssertNotEqual(json,altered)
            XCTAssertThrowsError(try WorkflowRecipe.decode(Data(altered.utf8)))
        }
    }

    func testEveryTriggerRetainsResolvedActionIncludingExclusions() throws {
        let all = Trigger.allCases.map { WorkflowStep(app:"com.apple.Safari",trigger:$0) }
        for excluded in [false,true] {
            var config = Config()
            config.profiles[1].excluded = excluded
            let report = preview(all,config)
            let incoming = try WorkflowRecipe.decode(WorkflowRecipe.encodeChecks(report))
            XCTAssertEqual(incoming.compactMap(\.expectedAction),report.results.map(\.match.action))
            XCTAssertTrue(incoming.allSatisfy(\.imported))
        }
    }
}
