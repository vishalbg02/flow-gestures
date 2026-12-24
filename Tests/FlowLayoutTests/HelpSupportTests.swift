import SwiftUI
import XCTest
@testable import Flow

@MainActor final class HelpSupportTests: XCTestCase {
    func testHelpCanOpenWhileLiveButNotDuringPracticeOrEdits() async {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = Workspace(file:file)
        XCTAssertTrue(model.canOpenSupport)
        model.live = true
        XCTAssertTrue(model.canOpenSupport)
        model.draft = model.config
        XCTAssertFalse(model.canOpenSupport)
        model.draft = nil
        XCTAssertTrue(model.live)
        model.live = false
        for phase in [LessonFeedback.Phase.connecting,.ready,.moving,.retry] {
            model.lesson = LessonFeedback(phase:phase)
            XCTAssertFalse(model.canOpenSupport)
        }
        model.lesson = LessonFeedback(phase:.success)
        XCTAssertTrue(model.canOpenSupport)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    func testOfflineHelpAtCompactAndDefaultSizes() async throws {
        _ = NSApplication.shared
        for topic in HelpSupportView.Topic.allCases {
            XCTAssertFalse(topic.answer.isEmpty)
        }
        XCTAssertTrue(HelpSupportView.Topic.background.answer.contains("⌘W"))
        XCTAssertTrue(HelpSupportView.Topic.background.answer.contains("⌘Q"))
        for dark in [false,true] {
            for size in [CGSize(width:460,height:400),CGSize(width:560,height:672)] {
                let root = HelpSupportView()
                    .environment(\.colorScheme,dark ? .dark : .light)
                    .frame(width:size.width,height:size.height)
                let view = NSHostingView(rootView:root)
                let frame = CGRect(origin:.zero,size:size)
                let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
                window.contentView = view
                defer { window.contentView = nil }
                view.frame = frame
                view.layoutSubtreeIfNeeded()
                XCTAssertEqual(view.fittingSize,size)
                let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
                view.cacheDisplay(in:view.bounds,to:bitmap)
                if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                    let name = "Support" + (dark ? "Dark" : "Light") + String(Int(size.width)) + ".png"
                    let url = URL(fileURLWithPath:dir).appendingPathComponent(name)
                    try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:url)
                }
            }
        }
    }
}
