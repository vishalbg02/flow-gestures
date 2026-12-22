import XCTest
import SwiftUI
import FlowCore
@testable import Flow

final class ToolReviewTests: XCTestCase {
    func testNavigationWrapsAndSkipsMissingTools() {
        let mask = [false,true,false,true,false]
        XCTAssertEqual(ToolSelection.next(nil,forward:true,available:mask),1)
        XCTAssertEqual(ToolSelection.next(nil,forward:false,available:mask),3)
        XCTAssertEqual(ToolSelection.next(1,forward:true,available:mask),3)
        XCTAssertEqual(ToolSelection.next(3,forward:true,available:mask),1)
        XCTAssertEqual(ToolSelection.next(1,forward:false,available:mask),3)
        XCTAssertNil(ToolSelection.next(nil,forward:true,available:[false,false]))
        XCTAssertNil(ToolSelection.next(2,forward:false,available:[]))
    }

    private let site = Tool("Notes","https://example.org:8443/reference?q=a%20b#reference")
    private let shortcut = Tool.shortcut("Send & Review")!

    @MainActor private func model() -> Workspace {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file)
        m.config.profiles[0].tools = [site,shortcut]
        m.picker = m.config.resolve(.shortcut,app:"*")
        m.openDestination = { _ in XCTFail("Unexpected launch"); return false }
        return m
    }

    @MainActor func testDestinationReviewOpensOnlyAfterExplicitApprovalOnce() async throws {
        for item in [site,shortcut] {
            let m = model()
            var opened: [URL] = []
            m.openDestination = { opened.append($0); return true }
            m.open(item)
            let pending = try XCTUnwrap(m.toolReview)
            XCTAssertEqual(pending.detail,item.shortcutName ?? site.target)
            XCTAssertEqual(pending.isShortcut,item == shortcut)
            m.open(item == site ? shortcut : site)
            XCTAssertEqual(m.toolReview,pending)
            XCTAssertTrue(opened.isEmpty)
            m.confirmTool(pending)
            m.confirmTool(pending)
            XCTAssertEqual(opened,[pending.destination])
            XCTAssertNil(m.picker)
            XCTAssertNil(m.toolReview)
        }
    }

    @MainActor func testBackPauseFocusAndPinInvalidateReview() async throws {
        let m = model()
        m.open(site)
        let first = try XCTUnwrap(m.toolReview)
        m.toolReview = nil
        m.open(site)
        m.confirmTool(first)
        let second = try XCTUnwrap(m.toolReview)
        XCTAssertNotEqual(second.id,first.id)
        m.picker = nil
        m.confirmTool(second)
        XCTAssertNil(m.toolReview)
        m.picker = m.config.resolve(.shortcut,app:"*")
        m.open(shortcut)
        let pinned = try XCTUnwrap(m.toolReview)
        m.pinned = "com.apple.finder"
        m.confirmTool(pinned)
        XCTAssertNil(m.toolReview)
        m.picker = m.config.resolve(.shortcut,app:"*")
        m.open(shortcut)
        let paused = try XCTUnwrap(m.toolReview)
        m.togglePause()
        m.confirmTool(paused)
        XCTAssertNil(m.toolReview)
    }

    @MainActor func testWrongOriginAndEditedTargetCannotOpen() async throws {
        let m = model()
        m.open(Tool("Notes","https://example.org/other"))
        XCTAssertNil(m.toolReview)
        let changed = ToolReview(item:site,destination:try XCTUnwrap(site.url),origin:"invalid-app-for-test")
        m.toolReview = changed
        m.confirmTool(changed)
        XCTAssertNil(m.toolReview)
        m.picker = m.config.resolve(.shortcut,app:"*")
        let mismatch = ToolReview(item:site,destination:try XCTUnwrap(shortcut.shortcutURL),origin:m.front)
        m.toolReview = mismatch
        m.confirmTool(mismatch)
        XCTAssertNil(m.toolReview)
    }

    @MainActor func testEverydayGuideAndPracticeBlockAllPickerActions() async throws {
        for passive in [true,false] {
            let m = model()
            m.open(site)
            let pending = try XCTUnwrap(m.toolReview)
            if passive { m.showingEveryday = true } else { m.runtime.running = true }
            XCTAssertFalse(m.canUseTools)
            m.confirmTool(pending)
            XCTAssertNil(m.picker)
            m.openShortcutItem(site)
            m.openTools()
            m.presentTools(m.config.resolve(.shortcut,app:"*"),context:"Example")
            XCTAssertNil(m.picker)
            m.picker = m.config.resolve(.shortcut,app:"*")
            m.open(site)
            XCTAssertNil(m.picker)
            XCTAssertNil(m.toolReview)
            XCTAssertFalse(m.everyday.running)
        }
    }

    @MainActor func testChangingRulesInvalidatesPendingChoiceAndApproval() async throws {
        let m = model()
        m.config.profiles[0].tools.reverse()
        m.open(site)
        XCTAssertNil(m.picker)
        m.picker = m.config.resolve(.shortcut,app:"*")
        m.open(site)
        let pending = try XCTUnwrap(m.toolReview)
        m.config.profiles[0].bindings[.shortcut] = .off
        m.confirmTool(pending)
        XCTAssertNil(m.picker)
        XCTAssertNil(m.toolReview)
    }

    @MainActor func testPickerLayoutWithMissingAppAndReviews() async throws {
        _ = NSApplication.shared
        for state in ["Choices","Link","Shortcut"] {
            let m = model()
            m.context = "Finder"
            m.config.profiles[0].tools += [Tool("Missing","org.flow.unavailable-fixture"),
                                           Tool("Calculator","com.apple.calculator"),Tool("Music","com.apple.Music")]
            m.picker = m.config.resolve(.shortcut,app:"*")
            if state == "Link" { m.open(site) }
            if state == "Shortcut" { m.open(shortcut) }
            let host = NSHostingView(rootView:PickerPanel().environmentObject(m)
                .background(Color(nsColor:.windowBackgroundColor)))
            let size = host.fittingSize
            XCTAssertEqual(size.width,390,accuracy:1)
            XCTAssertGreaterThan(size.height,200)
            XCTAssertLessThan(size.height,600)
            let window = NSWindow(contentRect:CGRect(origin:.zero,size:size),styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = host
            host.frame = CGRect(origin:.zero,size:size)
            host.layoutSubtreeIfNeeded()
            if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
                host.cacheDisplay(in:host.bounds,to:bitmap)
                let export = URL(fileURLWithPath:directory).appendingPathComponent("QuickTools"+state+".png")
                let data = try XCTUnwrap(bitmap.representation(using:.png,properties:[:]))
                try data.write(to:export)
            }
            window.contentView = nil
        }
    }

    func testResolvedDestinationBeatsCustomTitle() {
        XCTAssertEqual(ToolSelection.destination(site,resolved:site.url),"example.org")
        let app = Tool("Music","com.apple.Notes")
        XCTAssertEqual(ToolSelection.destination(app,resolved:URL(fileURLWithPath:"/Applications/Notes.app")),"Notes.app")
        XCTAssertEqual(ToolSelection.destination(app,resolved:nil),"App unavailable")
    }
}
