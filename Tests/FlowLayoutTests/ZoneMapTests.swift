import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class ZoneMapTests: XCTestCase {
    func testCenterTurnShortBandAndReservedCornerFitEditor() async throws {
        try await MainActor.run {
            _ = NSApplication.shared
            for high in [false,true] {
                var config = Config()
                config.start = high ? 0.85 : 0
                config.end = high ? 1 : 0.15
                config.width = high ? 0.2 : 0.12
                config.update(.bottom,app:"*",tuning:.bottomCenter(from:config.tuning(for:.bottom,app:"*")))
                let view = ZoneMap(config:config,app:"*").frame(width:560,alignment:.leading)
                    .padding(8).background(Color(rgb:high ? 0x121620 : 0xf8faff))
                    .environment(\.colorScheme,high ? .dark : .light)
                let host = NSHostingView(rootView:view)
                let frame = CGRect(origin:.zero,size:host.fittingSize)
                XCTAssertEqual(frame.width,576,accuracy:1)
                XCTAssertLessThan(frame.height,260)
                let window = NSWindow(contentRect:frame,styleMask:.borderless,backing:.buffered,defer:false)
                window.contentView = host
                defer { window.contentView = nil }
                host.frame = frame
                host.layoutSubtreeIfNeeded()
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
                host.cacheDisplay(in:host.bounds,to:rep)
                if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                    let output = URL(fileURLWithPath:directory).appendingPathComponent(high ? "Reserved.png" : "Short.png")
                    try XCTUnwrap(rep.representation(using:.png,properties:[:])).write(to:output)
                }
            }
        }
    }
}
