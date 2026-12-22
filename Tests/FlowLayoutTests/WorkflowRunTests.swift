import SwiftUI
import XCTest
import FlowCore
@testable import Flow

final class WorkflowRunTests: XCTestCase {
    private let app = Tool("Notes","com.apple.Notes")
    private let link = Tool("Guide","https://example.org/path")
    private let shortcut = Tool.shortcut("Study")!
    private let safari = "com.apple.Safari"
    private let finder = "com.apple.finder"
    private var config: Config {
        var c = Config()
        c.profiles[1].tools = [app,link,shortcut]
        return c
    }
    private func context(_ id:String, pin:String? = nil, allowed:Bool = true) -> WorkflowRun.Context {
        .init(app:id,config:config,pinned:pin,allowed:allowed)
    }
    private func resolve(_ item:Tool) -> URL? {
        item.url ?? item.shortcutURL ?? (item == app ? URL(fileURLWithPath:"/test/Notes.app") : nil)
    }
    private var steps: [WorkflowStep] {
        [WorkflowStep(app:safari,trigger:.right),WorkflowStep(app:safari,trigger:.shortcut,delay:12)]
    }
    private func queue() throws -> WorkflowRun {
        try XCTUnwrap(WorkflowRun(steps:steps,config:config,pinned:nil,imported:false,ignoringPin:false))
    }
    func testSelectionsRequireFreshConfirmationAndPauseAfterEveryRequest() throws {
        for item in [app,link,shortcut] {
            var run = try queue()
            let ctx = context(safari)
            var requests:[URL] = []
            run.select(item,context:ctx,resolve:resolve)
            let review = try XCTUnwrap(run.pending)
            XCTAssertEqual(run.index,0)
            run.skip()
            XCTAssertEqual(run.index,0)
            run.confirm(review,context:ctx,resolve:resolve) { requests.append($0); return true }
            XCTAssertEqual(requests,[review.destination])
            XCTAssertTrue(run.paused)
            XCTAssertEqual(run.index,1)
            run.select(item,context:ctx,resolve:resolve)
            XCTAssertNil(run.pending)
            run.resume()
            run.select(item,context:ctx,resolve:resolve)
            let fresh = try XCTUnwrap(run.pending)
            run.confirm(review,context:ctx,resolve:resolve) { _ in XCTFail(); return true }
            XCTAssertEqual(run.pending,fresh)
            run.confirm(fresh,context:ctx,resolve:resolve) { _ in false }
            XCTAssertEqual(run.sent,1)
            XCTAssertNotNil(run.issue)
            XCTAssertNil(run.pending)
            run.skip()
            XCTAssertNil(run.current)
            XCTAssertTrue(run.tools(ctx).isEmpty)
        }
    }

    func testEligibilityExclusionsPinsAndSkippedActions() throws {
        XCTAssertNil(WorkflowRun(steps:steps,config:config,pinned:nil,imported:true,ignoringPin:false))
        XCTAssertNil(WorkflowRun(steps:steps,config:config,pinned:safari,imported:false,ignoringPin:true))
        XCTAssertNil(WorkflowRun(steps:steps,config:config,pinned:"unknown",imported:false,ignoringPin:false))
        var plan = [WorkflowStep(app:finder,trigger:.left),WorkflowStep(app:finder,trigger:.right)]
        plan.append(WorkflowStep(app:"*",trigger:.shortcut))
        var run = try XCTUnwrap(WorkflowRun(steps:plan,config:config,pinned:safari,imported:false,ignoringPin:false))
        XCTAssertTrue(run.tools(context(finder,pin:safari)).isEmpty)
        run.skip()
        XCTAssertTrue(run.tools(context(safari,pin:safari)).isEmpty)
        XCTAssertTrue(run.tools(context(finder)).isEmpty)
        XCTAssertEqual(run.tools(context(finder,pin:safari)),[app,link,shortcut])
        run.skip()
        XCTAssertTrue(run.tools(context(finder,pin:safari)).isEmpty)
        XCTAssertTrue(run.tools(context("",pin:safari)).isEmpty)
        XCTAssertEqual(run.tools(context("test.other",pin:safari)),[app,link,shortcut])
        var excluded = config
        excluded.profiles[3].excluded = true
        var guarded = try XCTUnwrap(WorkflowRun(steps:plan,config:excluded,pinned:safari,imported:false,ignoringPin:false))
        guarded.skip()
        XCTAssertTrue(guarded.tools(.init(app:finder,config:excluded,pinned:safari,allowed:true)).isEmpty)
    }

    func testStaleApprovalNeverOpens() throws {
        let ctx = context(safari)
        var changed = config
        changed.profiles[1].tools = []
        for reason in 0..<9 {
            var run = try queue()
            run.select(Tool("Other","https://example.org/unlisted"),context:ctx,resolve:resolve)
            XCTAssertNil(run.pending)
            run.select(link,context:ctx,resolve:{ _ in nil })
            XCTAssertNil(run.pending)
            run.select(link,context:ctx,resolve:resolve)
            let review = try XCTUnwrap(run.pending)
            var now = ctx
            switch reason {
            case 0: run.pause(); run.resume()
            case 1: run.back()
            case 2: run.stop()
            case 3: now = context(finder)
            case 4: now = context(safari,pin:safari)
            case 5: now = context(safari,allowed:false)
            case 6: now = .init(app:safari,config:changed,pinned:nil,allowed:true)
            default: break
            }
            run.confirm(review,context:now,resolve:{ reason == 7 ? nil : reason == 8 ? self.shortcut.shortcutURL:self.resolve($0) }) {
                _ in XCTFail("Stale approval"); return false
            }
            XCTAssertNil(run.pending)
            XCTAssertEqual(run.sent,0)
        }
    }

    @MainActor func testApprovalRendersWithoutOpening() async throws {
        _ = NSApplication.shared
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file)
        m.config = config
        m.openDestination = { _ in XCTFail(); return false }
        var run = try queue()
        run.select(shortcut,context:context(safari),resolve:resolve)
        let view = WorkflowRunPanel(run).environmentObject(m)
            .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
        let host = NSHostingView(rootView:view)
        let frame = CGRect(origin:.zero,size:host.fittingSize)
        let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = host
        defer { window.contentView = nil }
        host.frame = frame
        host.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(frame.height,510)
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
        host.cacheDisplay(in:host.bounds,to:bitmap)
        if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let output = URL(fileURLWithPath:directory).appendingPathComponent("WorkflowApproval.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
        }
        XCTAssertNil(m.picker)
        XCTAssertNil(m.draft)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}
