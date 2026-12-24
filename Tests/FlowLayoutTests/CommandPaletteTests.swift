import XCTest
import SwiftUI
@testable import Flow
@testable import FlowCore

final class CommandPaletteTests:XCTestCase {
    @MainActor func testFindsCommonTasksAndLearnWithoutEnablingGestures() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        let searches:[String:FlowCommand.Destination] = [
            "help":.page(.setup), "getting started":.page(.setup), "SET UP":.page(.setup),
            "start gestures":.page(.controls), "enable sound":.page(.controls),
            "app-specific":.page(.profiles), "exclude apps":.page(.profiles),
            "edit quick tools":.page(.tools), "open quick tools":.picker,
            "dark mode":.page(.settings), "menu bar":.page(.settings),
            "open at login":.page(.settings), "reduce motion":.page(.settings),
            "control option space":.settings(.tools), "pointer stabilization":.settings(.feedback),
            "live brightness":.settings(.feedback), "apply on lift":.settings(.feedback),
            "factory reset":.settings(.recovery), "accessibility":.page(.settings),
            "top-right double-tap":.gesture(.corner), "bottom doubletap":.gesture(.media),
            "swipe left":.gesture(.left), "pause":.pause
        ]
        for (text,destination) in searches {
            XCTAssertEqual(FlowCommand.results(text,in:m).first?.id,destination,text)
        }
        XCTAssertTrue(FlowCommand.results("...",in:m).isEmpty)
        let menu = FlowCommand.results("",in:m)
        XCTAssertEqual(Set(menu.map(\.id)).count,menu.count)
        for page in Page.allCases {
            XCTAssertEqual(menu.contains { $0.id == .page(page) }, Page.sidebar.contains(page) || page == .setup)
        }
        for phrase in ["homebrew","voice over check","support report","diagnostics","test gesture","compare"] {
            XCTAssertTrue(FlowCommand.results(phrase,in:m).isEmpty,phrase)
        }
        let learn = try XCTUnwrap(menu.first)
        XCTAssertEqual(learn.title,"Learn FLOW")
        learn.perform(in:m)
        XCTAssertEqual(m.page,.setup)
        m.edge = .bottom
        try XCTUnwrap(FlowCommand.results("edit right",in:m).first).perform(in:m)
        XCTAssertEqual(m.page,.gestures)
        XCTAssertEqual(m.edge,.right)
        XCTAssertFalse(m.live || m.runtime.running || m.sound.enabled || m.stabilize)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    @MainActor func testKeyboardWrapsAndDroppedResultCannotRedirectReturn() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        let menu = FlowCommand.results("",in:m)
        var selection = CommandSelection()
        XCTAssertNil(selection.index(in:[]))
        selection.move(up:false,in:[])
        XCTAssertEqual(selection.index(in:menu),0)
        selection.move(up:true,in:menu)
        XCTAssertEqual(selection.index(in:menu),menu.count-1)
        selection.move(up:false,in:menu)
        XCTAssertEqual(selection.index(in:menu),0)
        selection.move(up:false,in:menu)
        XCTAssertEqual(selection.index(in:menu),1)
        XCTAssertEqual(selection.index(in:Array(menu.dropFirst())),0)
        let changed = Array(menu.dropFirst(2))
        XCTAssertNil(selection.index(in:changed))
        selection.move(up:true,in:changed)
        XCTAssertEqual(selection.index(in:changed),changed.count-1)
        let pause = try XCTUnwrap(changed.last)
        XCTAssertEqual(pause.id,.pause)
        m.paused = true
        let paused = FlowCommand.results("",in:m)
        XCTAssertNil(selection.index(in:paused))
        pause.perform(in:m)
        XCTAssertTrue(m.paused)
        XCTAssertTrue(FlowCommand.results("learn",in:m).isEmpty)
        XCTAssertEqual(FlowCommand.results("unpause",in:m).first?.id,.pause)
    }

    @MainActor func testPracticeWarningAndCaptureGuard() async throws {
        let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),appearance:true)
        m.live = true
        let menu = FlowCommand.results("",in:m)
        for command in menu {
            switch command.id {
            case .gesture: XCTAssertFalse(command.detail.hasPrefix("Stops live gestures"))
            case .page(let page): XCTAssertEqual(command.detail.hasPrefix("Stops live gestures"),page.isPracticePage)
            default: break
            }
        }
        let learn = try XCTUnwrap(menu.first)
        m.live = false
        let initial = m.page
        learn.perform(in:m)
        XCTAssertEqual(m.page,initial)
        m.runtime.running = true
        try XCTUnwrap(FlowCommand.results("help",in:m).first).perform(in:m)
        XCTAssertEqual(m.page,initial)
        m.runtime.running = false
    }

    @MainActor func testFilterAndPracticeLeaveCaptureDisabled() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        let results = FlowCommand.results("RIGHT vol",in:m)
        let command = try XCTUnwrap(results.first)
        XCTAssertEqual(command.id,.gesture(.right))
        command.perform(in:m)
        XCTAssertEqual(m.page,.gestures)
        XCTAssertFalse(m.runtime.running)
        XCTAssertFalse(m.live)
        XCTAssertFalse(m.sound.enabled)
        XCTAssertTrue(FlowCommand.results("no such command",in:m).isEmpty)
        XCTAssertTrue(FlowCommand.results("check gestures",in:m).isEmpty)
        let taps = try XCTUnwrap(FlowCommand.results("bottom doubletap",in:m).first)
        taps.perform(in:m)
        XCTAssertEqual(m.page,.profiles)
        XCTAssertEqual(m.draft,m.config)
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
        XCTAssertTrue(FlowCommand.results("",in:m).allSatisfy { [.pause,.page(.settings)].contains($0.id) })
        cmd.perform(in:m)
        XCTAssertNil(m.pinned)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}
