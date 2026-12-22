import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class ProfileRepairLayoutTests: XCTestCase {
    @MainActor func testRepairReviewFitsTheEditorAndLeavesSettingsUntouched() async throws {
        _ = NSApplication.shared
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = Workspace(file:file)
        let baseline = model.config
        var draft = baseline
        let app = Profile("org.example.notinstalled.Reference","Reference",
                          [Tool("Missing reader","org.example.notinstalled.Reader"),
                           Tool("Reference site","https://example.org")],[.right:.tools])
        draft.profiles.append(app)
        for dark in [false,true] {
            let width:CGFloat = dark ? 502 : 574
            let root = ProfileReviewView(value:.constant(draft),selected:.constant(app.id),tab:.constant(3))
                .environmentObject(model).environment(\.colorScheme,dark ? .dark : .light)
                .fixedSize(horizontal:false,vertical:true)
                .frame(width:width,height:826,alignment:.topLeading).clipped().padding(12)
                .background(Color(rgb:dark ? 0x121620:0xf8faff))
            let view = NSHostingView(rootView:root)
            let size = CGSize(width:width + 24,height:850)
            let frame = CGRect(origin:.zero,size:size)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(view.fittingSize,size)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:frame))
            view.cacheDisplay(in:frame,to:bitmap)
            if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let out = URL(fileURLWithPath:dir).appendingPathComponent(dark ? "ProfileRepair.png":"ProfileRepairLight.png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:out)
            }
        }
        XCTAssertEqual(model.config,baseline)
        XCTAssertFalse(model.live || model.runtime.running)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}
