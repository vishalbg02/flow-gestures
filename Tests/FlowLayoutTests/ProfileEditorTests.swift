import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class ProfileEditorTests: XCTestCase {
    @MainActor private func render(_ tab: Int, dark: Bool, center: Bool = false) throws {
        _ = NSApplication.shared
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let workspace = Workspace(file:file,appearance:dark)
        let original = workspace.config
        let preset = ProfilePreset.study
        var draft = preset.draft(in:original)
        let shortcut = try XCTUnwrap(Tool.shortcut("Start study timer"))
        let index = try XCTUnwrap(draft.profiles.firstIndex { $0.id == preset.template.id })
        draft.profiles[index].tools.append(shortcut)
        draft.update(.left,app:"*",action:.off)
        if center {
            draft = original
            draft.update(.bottom,app:"*",tuning:.bottomCenter(from:original.tuning(for:.bottom,app:"*")))
        }
        XCTAssertNil(draft.error)
        workspace.draft = draft
        let host = NSHostingView(rootView:Editor(value:draft,selected:center ? "*" : preset.template.id,tab:tab)
            .environmentObject(workspace).environment(\.colorScheme,dark ? .dark : .light))
        let frame = CGRect(x:0,y:0,width:630,height:545)
        let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = host
        defer { window.contentView = nil }
        window.appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
        host.frame = frame
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(host.bounds.size,frame.size)
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
        host.cacheDisplay(in:host.bounds,to:bitmap)
        XCTAssertGreaterThanOrEqual(bitmap.pixelsWide,630)
        if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let output = URL(fileURLWithPath:directory).appendingPathComponent(center ? "ActivationScope\(dark ? "Dark" : "Light").png" : "Editor\(tab).png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
        }
        XCTAssertEqual(workspace.config,original)
        XCTAssertEqual(workspace.draft,draft)
        XCTAssertFalse(workspace.live)
        XCTAssertFalse(workspace.runtime.running)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    func testPresetIconsResolve() async {
        await MainActor.run {
            for preset in ProfilePreset.allCases {
                XCTAssertNotNil(NSImage(systemSymbolName:preset.symbol,accessibilityDescription:preset.rawValue))
            }
        }
    }
    func testCenterTurnScopeReviewStaysUncommitted() async throws {
        for dark in [false,true] { try await render(3,dark:dark,center:true) }
    }
    func testEditorTabsLeaveDraftUncommitted() async throws {
        for tab in 0...3 {
            try await render(tab,dark:tab % 2 == 1)
        }
    }
}
