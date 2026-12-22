import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class WorkflowLayoutTests: XCTestCase {
    @MainActor func testPreviewPanelShowsPausedAndCompletedRuns() async throws {
        _ = NSApplication.shared
        let config = Config()
        let steps = [WorkflowStep(app:"*",trigger:.right), WorkflowStep(app:"com.apple.Safari",trigger:.right,delay:8)]
        var clock = try XCTUnwrap(WorkflowPreviewClock(Workflow(steps:steps,config:config,capabilities:WorkflowCapabilities())))
        for stage in ["Ready","Paused","Finished"] {
            if stage != "Ready" { clock.step() }
            let frame = CGRect(x:0,y:0,width:535,height:484)
            let panel = WorkflowPreviewPanel(clock:clock,profiles:config.profiles)
                .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
            let host = NSHostingView(rootView:panel)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = host
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named:.darkAqua)
            host.frame = frame
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
            host.cacheDisplay(in:host.bounds,to:bitmap)
            XCTAssertGreaterThanOrEqual(bitmap.pixelsWide,535)
            XCTAssertNil(clock.timerID)
            if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let output = URL(fileURLWithPath:directory).appendingPathComponent("Workflow\(stage).png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
            }
        }
        XCTAssertEqual(clock.history.count,2)
        XCTAssertEqual(clock.phase,.finished)
    }

    func testCompactRehearsalLeavesWorkspaceUntouched() async throws {
        try await MainActor.run {
            _ = NSApplication.shared
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let workspace = Workspace(file:file,appearance:true)
            var config = Config()
            config.profiles[1].excluded = true
            workspace.config = config
            workspace.pinned = "com.apple.dt.Xcode"
            let steps = [WorkflowStep(app:"com.apple.Safari",trigger:.corner),
                         WorkflowStep(app:"com.apple.finder",trigger:.right,delay:5)]
            let frame = CGRect(x:0,y:0,width:490,height:670)
            let preview = WorkflowRehearsalView(steps:steps)
                .environmentObject(workspace).environment(\.colorScheme,.dark)
                .frame(width:frame.width,height:frame.height,alignment:.top)
                .background(Color(rgb:0x121620))
            let host = NSHostingView(rootView:preview)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = host
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named:.darkAqua)
            host.frame = frame
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
            host.cacheDisplay(in:host.bounds,to:bitmap)
            XCTAssertGreaterThanOrEqual(bitmap.pixelsWide,490)
            if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let output = URL(fileURLWithPath:directory).appendingPathComponent("Workflow.png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
            }
            XCTAssertEqual(workspace.config,config)
            XCTAssertEqual(workspace.pinned,"com.apple.dt.Xcode")
            XCTAssertNil(workspace.picker)
            XCTAssertNil(workspace.draft)
            XCTAssertFalse(workspace.live)
            XCTAssertFalse(workspace.runtime.running)
            XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
        }
    }
}
