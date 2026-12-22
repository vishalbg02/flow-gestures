import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class SupportPreviewTests:XCTestCase {
    @MainActor func testOnlyReviewedFieldsAreEncodedAndCountsAreOptIn() async throws {
        _ = NSApplication.shared
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        m.config.profiles[0].name = "PRIVATE-TEST-NAME"
        m.context = "PRIVATE-TEST-CONTEXT"
        m.lastAction = "https://example.org/private"
        m.runtime.status = "PRIVATE ERROR " + file.path
        let snapshot = SupportSnapshot(m)
        let report = DraftReport.saved(.init(version:"0.5.1",completed:Date(),rows:[
            .init(edge:.bottom,direction:"Right",attempts:2,reasons:["key":1],activation:.keyTurn)
        ]))
        let before = try snapshot.preview()
        let plain = try XCTUnwrap(JSONSerialization.jsonObject(with:before) as? [String:Any])
        XCTAssertEqual(Set(plain.keys),["version","macOS","profileCount","paused","liveGestures",
            "soundEnabled","pointerRequested","brightnessAvailable","accessibilityGranted"])
        let detailed = try snapshot.preview(including:report)
        let optIn = try XCTUnwrap(JSONSerialization.jsonObject(with:detailed) as? [String:Any])
        XCTAssertEqual(optIn["practice"] as? [String:Int],["directions":1,"firstTries":0,"attempts":2])
        XCTAssertEqual(try snapshot.preview(including:.unreadable),before)
        XCTAssertEqual(try snapshot.preview(),before)
        for value in ["PRIVATE","https://",file.path,"Right","Bottom","keyTurn","com.apple.","0.5.1"] {
            XCTAssertFalse(String(decoding:detailed,as:UTF8.self).contains(value))
        }
        let root = SupportPreview(snapshot:snapshot,practice:report)
            .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
        let view = NSHostingView(rootView:root)
        let frame = CGRect(origin:.zero,size:view.fittingSize)
        let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = view
        defer { window.contentView = nil }
        view.frame = frame
        view.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(frame.width,535)
        XCTAssertLessThanOrEqual(frame.height,525)
        if let path = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            let output = URL(fileURLWithPath:path).appendingPathComponent("SupportPreview.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}
