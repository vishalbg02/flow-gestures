import AppKit
import SwiftUI
import XCTest
@testable import Flow
import FlowCore

final class ProfileSnapshotLayoutTests:XCTestCase {
    @MainActor func testExpandedHistoryStaysWithinCompactProfileWidth() async throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model = Workspace(file:root.appendingPathComponent("settings.json"),appearance:true)
        let original = model.config
        let history = ProfileSnapshots(settings:model.store.file)
        for _ in 1...ProfileSnapshots.capacity { try history.create(original) }
        let before = try history.list()
        let body = ProfileSnapshotView(review:{ _ in XCTFail("Review needs a click") },expanded:true)
            .environmentObject(model).frame(width:510)
            .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
        let view = NSHostingView(rootView:body)
        let window = NSWindow(contentRect:CGRect(origin:.zero,size:view.fittingSize),styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = view
        defer { window.contentView = nil }
        await Task.yield()
        view.layoutSubtreeIfNeeded()
        let frame = CGRect(origin:.zero,size:view.fittingSize)
        window.setContentSize(frame.size)
        view.frame = frame
        view.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(frame.width,511)
        XCTAssertLessThan(frame.height,610)
        if let path = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            let output = URL(fileURLWithPath:path).appendingPathComponent("ProfileSnapshots.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
        }
        XCTAssertEqual(model.config,original)
        XCTAssertNil(model.draft)
        XCTAssertEqual(try history.list(),before)
    }
}