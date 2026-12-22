import XCTest
import SwiftUI
@testable import Flow
@testable import FlowCore

final class CommandPaletteTests:XCTestCase {
    @MainActor func testFilterAndPracticeLeaveCaptureDisabled() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        let results = FlowCommand.results("RIGHT vol",in:m)
        let command = try XCTUnwrap(results.first)
        XCTAssertEqual(command.id,.practice(.right))
        command.perform(in:m)
        XCTAssertEqual(m.page,.test)
        XCTAssertFalse(m.runtime.running)
        XCTAssertFalse(m.live)
        XCTAssertFalse(m.sound.enabled)
        XCTAssertFalse(m.guided)
        XCTAssertTrue(FlowCommand.results("no such command",in:m).isEmpty)
        let key = try XCTUnwrap(FlowCommand.results("check gestures",in:m).first)
        key.perform(in:m)
        XCTAssertEqual(m.page,.audit)
        m.enableLive()
        XCTAssertFalse(m.live)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    @MainActor func testCommandsRespectNewExclusionsPauseAndDraft() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        let cmd = try XCTUnwrap(FlowCommand.results("Pin Safari",in:m).first)
        let app = m.config.profiles[1].id
        XCTAssertEqual(cmd.id,.pin(app))
        m.config.profiles[1].excluded = true
        cmd.perform(in:m)
        XCTAssertNil(m.pinned)
        m.config.profiles[1].excluded = false
        m.draft = m.config
        cmd.perform(in:m)
        XCTAssertNil(m.pinned)
        m.draft = nil
        cmd.perform(in:m)
        XCTAssertEqual(m.pinned,app)
        try XCTUnwrap(FlowCommand.results("automatic",in:m).first).perform(in:m)
        XCTAssertNil(m.pinned)
        m.paused = true
        XCTAssertTrue(FlowCommand.results("",in:m).allSatisfy { [.pause,.page(.settings),.page(.diagnostics)].contains($0.id) })
        cmd.perform(in:m)
        XCTAssertNil(m.pinned)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}
