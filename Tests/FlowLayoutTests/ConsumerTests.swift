import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class ConsumerTests: XCTestCase {
    @MainActor func testFreshStartAndExistingPreferencesAreSeparate() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let url = dir.appendingPathComponent("settings.json")
        let model = Workspace(file:url,appearance:false,initialConfig:.personal)
        XCTAssertEqual(model.config.profiles.map(\.id),["*"])
        XCTAssertNil(model.config.error)
        XCTAssertFalse(model.live || model.runtime.running || model.sound.enabled || model.config.shortcut)
        XCTAssertEqual(Page.sidebar,[.controls,.gestures,.profiles,.tools,.settings])
        let commands = FlowCommand.results("",in:model)
        XCTAssertFalse(commands.contains { [.page(.test),.page(.overview),.page(.compare),.page(.audit),.page(.diagnostics),.settings(.updates)].contains($0.id) })
        XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
        let prior = Config.factory
        try Storage(url).save(prior,previous:.personal)
        let existing = Workspace(file:url,appearance:false,initialConfig:.personal)
        XCTAssertEqual(existing.config,prior)
        XCTAssertEqual(existing.initialConfig,.personal)
    }

    func testOnlyCurrentAvailableControlsCanBeActivated() {
        func scope(_ config:Config) -> SessionScope {
            SessionScope(config:config,pin:nil,sound:nil,display:nil,playback:false,stabilize:false)
        }
        let plan = scope(.personal)
        XCTAssertEqual(plan.enabledActions,[.tools])
        XCTAssertFalse(plan.hasStraightSlides)
        XCTAssertTrue(plan.canActivate(current:plan,inventory:.found(1,1)))
        XCTAssertFalse(plan.canActivate(current:plan,inventory:.found(2,2)))
        XCTAssertFalse(plan.canActivate(current:scope(.factory),inventory:.found(1,1)))
        XCTAssertFalse(plan.canActivate(current:nil,inventory:.found(1,1)))
        XCTAssertTrue(scope(Config()).hasStraightSlides)
        var disabled = Config.personal
        disabled.update(.top,app:"*",action:.off)
        let empty = scope(disabled)
        XCTAssertFalse(empty.canActivate(current:empty,inventory:.found(1,1)))
    }
}
