import XCTest
@testable import FlowCore

final class WorkflowTests: XCTestCase {
    private let steps = [
        WorkflowStep(app:"com.apple.Safari",trigger:.right),
        WorkflowStep(app:"com.apple.finder",trigger:.right,delay:3),
        WorkflowStep(app:"com.apple.Music",trigger:.media,delay:1)
    ]

    func testTimelineAndWinnerFollowReordering() {
        let config = Config()
        let first = Workflow(steps:steps,config:config,capabilities:.init())
        XCTAssertEqual(first.duration,4)
        XCTAssertEqual(first.results.map(\.time),[0,3,4])
        XCTAssertEqual(first.results.map(\.match.action),[.tools,.volume,.play])
        XCTAssertEqual(first.results[0].skipped,"Overrides Default · Volume")
        XCTAssertEqual(first.results[1].skipped,"Finder has no override for this trigger.")
        let reversed = Workflow(steps:steps.reversed(),config:config,capabilities:.init())
        XCTAssertEqual(reversed.results.map(\.time),[1,4,4])
        XCTAssertEqual(reversed.results.map(\.id),Array(steps.reversed().map(\.id)))
        for result in reversed.results {
            XCTAssertEqual(result.match,config.resolve(result.step.trigger,app:result.step.app))
        }
    }

    func testPinnedOverrideStillHonorsExcludedFrontAppAndPause() {
        var config = Config()
        config.profiles[1].excluded = true
        let pin = "com.apple.dt.Xcode"
        let report = Workflow(steps:steps,config:config,capabilities:.init(),pinned:pin)
        XCTAssertEqual(report.results[0].match.action,.off)
        XCTAssertTrue(report.results[0].match.tools.isEmpty)
        XCTAssertNil(report.results[0].instruction)
        XCTAssertEqual(report.results[1].match.action,.tools)
        XCTAssertEqual(report.results[1].match.tools,config.profiles[2].tools)
        let paused = Workflow(steps:steps,config:config,capabilities:.init(),paused:true,pinned:pin)
        XCTAssertTrue(paused.results.allSatisfy { $0.match.action == .off && $0.instruction == nil && $0.match.tools.isEmpty })
    }

    func testLocalCapabilityChangesNeverAlterMatchOrSettings() {
        let config = Config()
        var state = WorkflowCapabilities()
        state.missingApps = ["com.apple.Safari","com.apple.Notes"]
        let blocked = Workflow(steps:steps,config:config,capabilities:state)
        XCTAssertTrue(blocked.results[0].warnings.contains { $0.contains("app is missing") })
        XCTAssertTrue(blocked.results[0].warnings.contains { $0.contains("Notes") })
        XCTAssertTrue(blocked.results[1].warnings.contains { $0.contains("writable") })
        XCTAssertTrue(blocked.results[2].warnings.contains { $0.contains("Media") })
        state.volume = true
        state.media = true
        state.trackpad = true
        state.missingApps = []
        let ready = Workflow(steps:steps,config:config,capabilities:state)
        XCTAssertTrue(ready.results.allSatisfy { $0.warnings.isEmpty })
        XCTAssertEqual(ready.results.map(\.match),blocked.results.map(\.match))
        XCTAssertEqual(config,Config())
    }

    func testDelayLimitsAndEmptySequence() {
        let plan = [WorkflowStep(app:"*",trigger:.top,delay:-1),WorkflowStep(app:"*",trigger:.corner,delay:Int.max)]
        let report = Workflow(steps:plan,config:Config(),capabilities:.init())
        XCTAssertEqual(report.results.map(\.time),[0,60])
        XCTAssertEqual(report.duration,60)
        XCTAssertEqual(Workflow(steps:[],config:Config(),capabilities:.init()).duration,0)
    }

    func testKeyboardFallbackAndExplicitShortcutReview() throws {
        var config = Config()
        config.shortcut = true
        config.profiles[0].tools.append(try XCTUnwrap(Tool.shortcut("Study break")))
        let step = WorkflowStep(app:"*",trigger:.shortcut)
        let result = try XCTUnwrap(Workflow(steps:[step],config:config,capabilities:.init()).results.first)
        XCTAssertEqual(result.instruction,"Menu bar")
        XCTAssertTrue(result.warnings.contains { $0.contains("keyboard") })
        XCTAssertTrue(result.warnings.contains { $0.contains("confirmation") })
        XCTAssertFalse(result.warnings.contains { $0.contains("trackpad") })
    }

    func testRecipeIsReadableAndRoundTripsEveryTriggerWithoutLocalData() throws {
        let input = Trigger.allCases.enumerated().map { index,trigger in
            WorkflowStep(app:index == 0 ? "*" : "org.example.Test-1",trigger:trigger,delay:index)
        }
        let data = try WorkflowRecipe.encode(input)
        let json = try XCTUnwrap(String(data:data,encoding:.utf8))
        XCTAssertTrue(json.contains("using local FLOW profiles"))
        for item in ["target","shortcutName","credential","https://","device","command","tools","pinned",input[0].id.uuidString] {
            XCTAssertFalse(json.contains(item))
        }
        let output = try WorkflowRecipe.decode(data)
        XCTAssertEqual(output.map(\.app),input.map(\.app))
        XCTAssertEqual(output.map(\.trigger),input.map(\.trigger))
        XCTAssertEqual(output.map(\.delay),input.map(\.delay))
        XCTAssertTrue(Set(output.map(\.id)).isDisjoint(with:input.map(\.id)))
        XCTAssertEqual(try WorkflowRecipe.encode(output),data)
    }

    func testRecipeRejectsForeignFieldsAndMalformedData() throws {
        let original = try WorkflowRecipe.encode([WorkflowStep(app:"org.example.Test",trigger:.left,delay:11)])
        let json = try XCTUnwrap(String(data:original,encoding:.utf8))
        for (token,invalid) in [
            ("Left edge","Run Shortcut"),("org.example.Test","file:///tmp/example"),
            ("org.example.Test","bad..name"),("org.example.Test","org.example.Test\\n"),
            ("org.example.Test","com." + String(repeating:"a",count:252)),
            ("11","61"),("11","-1"),("11","1.5"),("11","true"),("11","null"),
            ("\"version\"","\"version\" : 1, \"version\""),
            ("\"version\"","\"unexpected\" : true, \"version\""),
            ("\"version\" : 1","\"version\" : 2"),
            ("\"trigger\"","\"code\" : \"none\", \"trigger\""),
            ("\"trigger\"","\"missingTrigger\""),("Preview gestures","Foreign description")
        ] {
            let corrupted = json.replacingOccurrences(of:token,with:invalid)
            XCTAssertNotEqual(corrupted,json)
            XCTAssertThrowsError(try WorkflowRecipe.decode(Data(corrupted.utf8)),invalid)
        }
        for malformed in ["","{}","[true]","null","{not json}"] {
            XCTAssertThrowsError(try WorkflowRecipe.decode(Data(malformed.utf8)))
        }
    }

    func testRecipeSizeLimitAndMissingAppPreview() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:file) }
        let item = WorkflowStep(app:"com.example.Missing",trigger:.right,delay:60)
        let many = Array(repeating:item,count:WorkflowRecipe.maxSteps)
        let valid = try WorkflowRecipe.encode(many)
        try valid.write(to:file)
        let recipe = try WorkflowRecipe.read(file)
        XCTAssertEqual(recipe.count,WorkflowRecipe.maxSteps)
        XCTAssertEqual(Set(recipe.map(\.id)).count,recipe.count)
        var capabilities = WorkflowCapabilities()
        capabilities.missingApps.insert(item.app)
        let report = Workflow(steps:recipe,config:Config(),capabilities:capabilities)
        XCTAssertEqual(report.duration,WorkflowRecipe.maxSteps*60)
        XCTAssertTrue(report.results[0].warnings.contains { $0.contains("missing") && $0.contains(item.app) })
        XCTAssertThrowsError(try WorkflowRecipe.encode([]))
        XCTAssertThrowsError(try WorkflowRecipe.encode(many+[item]))
        XCTAssertThrowsError(try WorkflowRecipe.encode([WorkflowStep(app:"invalid",trigger:.left)]))
        XCTAssertThrowsError(try WorkflowRecipe.encode([WorkflowStep(app:"*",trigger:.left,delay:61)]))
        let huge = valid + Data(repeating:0x20,count:WorkflowRecipe.byteLimit)
        try huge.write(to:file)
        XCTAssertThrowsError(try WorkflowRecipe.read(file))
        XCTAssertThrowsError(try WorkflowRecipe.decode(huge))
    }

    func testRemovedAppAndSharedBottomActivation() {
        var config = Config()
        config.update(.bottom,app:"*",tuning:Tuning(key:.control,fresh:false,gain:1))
        let step = WorkflowStep(app:"removed",trigger:.media)
        let report = Workflow(steps:[step],config:config,capabilities:.init())
        XCTAssertTrue(report.results[0].warnings.contains { $0.contains("No local profile") })
        XCTAssertEqual(report.results[0].instruction,"Control + Tap twice")
    }
}
