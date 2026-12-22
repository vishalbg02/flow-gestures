import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class ProfileSelectionLayoutTests:XCTestCase {
    @MainActor func testAppSelectionRendersWithNoCommit() async throws {
        _ = NSApplication.shared
        var local = Config()
        local.profiles[1].excluded = true
        var imported = ProfilePreset.study.draft(in:Config())
        imported.profiles[1].bindings[.right] = .volume
        imported.profiles[2].bindings[.top] = .off
        let choices = ProfileSelection(draft:imported,local:local)
        XCTAssertEqual(choices.entries.count,3)
        var reviews = 0
        let sheet = ProfileSelectionView(choices:choices,pinned:local.profiles[2].id) { _,_ in reviews += 1 }
            .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
        let host = NSHostingView(rootView:sheet)
        let frame = CGRect(origin:.zero,size:host.fittingSize)
        XCTAssertLessThanOrEqual(frame.width,560)
        XCTAssertTrue((380...535).contains(frame.height))
        let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = host
        defer { window.contentView = nil }
        host.frame = frame
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
        host.cacheDisplay(in:host.bounds,to:bitmap)
        if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let output = URL(fileURLWithPath:directory).appendingPathComponent("ProfileSelection.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
        }
        XCTAssertEqual(reviews,0)
    }
}
