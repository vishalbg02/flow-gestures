import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class SafariGuideTests:XCTestCase {
    private let id = SafariGuidePlan.safari

    @MainActor func testExampleNeverStagesAndOnlyChangesTheSafariOutcome() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        let demo = SafariGuidePlan(config:m.config,pin:nil,demo:true,turn:false)
        XCTAssertEqual(demo.rows.count,4)
        XCTAssertEqual(demo.rows.map(\.before.action),[.volume,.tools,.volume,.off])
        XCTAssertEqual(demo.rows.map(\.after.action),[.tools,.tools,.volume,.off])
        XCTAssertEqual(demo.rows[0].after.tools.map(\.title),["Notes","Calculator"])
        XCTAssertEqual(demo.rows[1].after.tools.map(\.title),["Terminal","Simulator"])
        for row in demo.rows.dropFirst() { XCTAssertEqual(row.before,row.after) }
        XCTAssertFalse(demo.review(in:m))
        XCTAssertNil(m.draft)
        let actual = SafariGuidePlan(config:m.config,pin:nil,demo:false,turn:false)
        XCTAssertEqual(actual.proposed,m.config)
        XCTAssertFalse(actual.review(in:m))
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    @MainActor func testReviewIsExplicitAndKeepsOtherRulesToolsAndCustomTuning() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        let i = try XCTUnwrap(m.config.profiles.firstIndex { $0.id == id })
        m.config.profiles[i].tools = [Tool("Music","com.apple.Music"),Tool("Clock","com.apple.clock")]
        m.config.update(.right,app:id,action:.brightness,tuning:Tuning(key:.control,fresh:true,gain:1.4))
        let original = m.config
        let plan = SafariGuidePlan(config:original,pin:nil,demo:false,turn:false)
        XCTAssertEqual(plan.rows[0].before.action,.brightness)
        XCTAssertEqual(plan.rows[0].after.tools,original.profiles[i].tools)
        var expected = original
        expected.update(.right,app:id,action:.tools)
        XCTAssertEqual(plan.proposed,expected)
        m.pinned = id
        XCTAssertFalse(plan.review(in:m))
        m.pinned = nil
        m.live = true
        XCTAssertFalse(plan.review(in:m))
        m.live = false
        m.config.flip.toggle()
        XCTAssertFalse(plan.review(in:m))
        m.config = original
        XCTAssertTrue(plan.review(in:m))
        XCTAssertEqual(m.selected,id)
        XCTAssertEqual(m.editorTab,3)
        XCTAssertEqual(m.draft,expected)
        XCTAssertEqual(m.config,original)
        XCTAssertFalse(plan.review(in:m))
        XCTAssertFalse(m.runtime.running || m.sound.enabled || m.stabilize)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    func testMissingProfileKeepsInheritedToolsAndAllowsSaferOptionalTurn() throws {
        var config = Config()
        config.profiles.removeAll { $0.id == id }
        let before = SafariGuidePlan(config:config,pin:nil,demo:false,turn:false)
        XCTAssertTrue(before.canTurn)
        let after = SafariGuidePlan(config:config,pin:nil,demo:false,turn:true)
        XCTAssertEqual(after.proposed.profiles.count,config.profiles.count+1)
        XCTAssertEqual(after.proposed.profiles.last?.tools,config.profiles[0].tools)
        XCTAssertTrue(after.proposed.tuning(for:.right,app:id).usesTurn)
        XCTAssertEqual(after.rehearsal?.intended,2)
        XCTAssertEqual(after.rehearsal?.conflicts,[])
        XCTAssertNil(after.proposed.error)
        for edge in Trigger.allCases where edge != .right {
            let local = after.proposed.resolve(edge,app:id)
            let original = config.resolve(edge,app:id)
            XCTAssertEqual(local.action,original.action)
            XCTAssertEqual(local.tools,original.tools)
        }
    }

    func testExclusionsPinsAndCapacityTakePriority() throws {
        var config = Config()
        let i = try XCTUnwrap(config.profiles.firstIndex { $0.id == id })
        config.profiles[i].excluded = true
        let excluded = SafariGuidePlan(config:config,pin:nil,demo:false,turn:true)
        XCTAssertNotNil(excluded.issue)
        XCTAssertEqual(excluded.proposed,config)
        XCTAssertEqual(excluded.rows[0].after.action,.off)
        config.profiles[i].excluded = false
        for pin in [id,SafariGuidePlan.xcode] {
            let pinned = SafariGuidePlan(config:config,pin:pin,demo:false,turn:true)
            XCTAssertNotNil(pinned.issue)
            XCTAssertEqual(pinned.proposed,config)
            for row in pinned.rows { XCTAssertEqual(row.before,row.after) }
        }
        config.profiles.remove(at:i)
        while config.profiles.count < 100 {
            config.profiles.append(Profile("example.app\(config.profiles.count)","Example",config.profiles[0].tools))
        }
        let full = SafariGuidePlan(config:config,pin:nil,demo:false,turn:false)
        XCTAssertNotNil(full.issue)
        XCTAssertEqual(full.proposed,config)
    }

    @MainActor func testCompactGuide() async throws {
        _ = NSApplication.shared
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        for example in [true,false] {
            let root = SafariGuide(expanded:true,demo:example).environmentObject(m)
                .environment(\.colorScheme,.dark).frame(width:530).background(Color(rgb:0x121620))
            let view = NSHostingView(rootView:root)
            let frame = CGRect(origin:.zero,size:view.fittingSize)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            XCTAssertLessThanOrEqual(frame.height,850)
            XCTAssertGreaterThan(frame.height,300)
            if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
                view.cacheDisplay(in:view.bounds,to:bitmap)
                let url = URL(fileURLWithPath:directory).appendingPathComponent(example ? "SafariExample.png":"SafariGuide.png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:url)
            }
        }
        XCTAssertNil(m.draft)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}
