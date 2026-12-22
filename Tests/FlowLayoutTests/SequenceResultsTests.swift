import AppKit
import SwiftUI
import XCTest
@testable import Flow
import FlowCore

final class SequenceResultsTests:XCTestCase {
    @MainActor func testAutomaticSummaryAndClippedZoneWarningFitCompactWidth() async throws {
        _ = NSApplication.shared
        for blocked in [false,true] {
            var config = Config()
            if blocked { config.width = 0.20; config.start = 0.85 }
            var result = SequenceAudit()
            for profile in config.profiles { result.check(profile,config:config) }
            XCTAssertEqual(result.issues.isEmpty,!blocked)
            XCTAssertEqual(result.interruptions,120)
            XCTAssertEqual(result.blocked,120)
            let root = SequenceResults(result:result,expanded:true).frame(width:550)
                .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
            let view = NSHostingView(rootView:root)
            let frame = CGRect(origin:.zero,size:view.fittingSize)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(frame.width,550)
            XCTAssertGreaterThan(frame.height,120)
            if !blocked { XCTAssertLessThan(frame.height,280) }
            if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
                view.cacheDisplay(in:view.bounds,to:bitmap)
                let output = URL(fileURLWithPath:dir).appendingPathComponent(blocked ? "RepeatedWarning.png":"Repeated.png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
            }
        }
    }
}
