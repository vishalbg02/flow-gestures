import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class BottomTurnReviewTests:XCTestCase {
    private func bottom(_ config:Config) throws -> GestureAudit.Proposal {
        let reports = config.profiles.map { GestureAudit($0,config:config) }
        return try XCTUnwrap(GestureAudit.compareDefaults(config,reports:reports,selecting:[.bottom],centerBottom:true))
    }

    @MainActor func testReviewStagesOnlyTheComparedRuleAndDoesNotSave() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        m.page = .audit
        m.config = Config() // Legacy slide rules require a migration.
        let saved = m.config
        m.selected = saved.profiles[1].id
        let proposal = try bottom(saved)
        XCTAssertTrue(m.reviewAuditDraft(proposal,from:saved))
        XCTAssertEqual(m.selected,"*")
        XCTAssertEqual(m.edge,.bottom)
        XCTAssertEqual(m.editorTab,3)
        var expected = saved
        expected.update(.bottom,app:"*",tuning:.bottomCenter(from:saved.tuning(for:.bottom,app:"*")))
        XCTAssertEqual(m.draft,expected)
        XCTAssertEqual(m.config,saved)
        XCTAssertFalse(m.canTryAuditDraft)
        XCTAssertFalse(m.runtime.capturing || m.runtime.running || m.live || m.sound.enabled || m.stabilize)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    @MainActor func testReviewRejectsStaleOrBusyWorkspace() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        m.config = Config() // Legacy slide rules require a migration.
        let saved = m.config
        let proposal = try bottom(saved)
        m.page = .test
        XCTAssertFalse(m.reviewAuditDraft(proposal,from:saved))
        m.page = .audit
        m.config.flip.toggle()
        XCTAssertFalse(m.reviewAuditDraft(proposal,from:saved))
        m.config = saved
        m.paused = true
        XCTAssertFalse(m.reviewAuditDraft(proposal,from:saved))
        m.paused = false
        m.live = true
        XCTAssertFalse(m.reviewAuditDraft(proposal,from:saved))
        m.live = false
        m.pinned = saved.profiles[1].id
        XCTAssertFalse(m.reviewAuditDraft(proposal,from:saved))
        m.pinned = nil
        m.picker = saved.resolve(.bottom,app:"*")
        XCTAssertFalse(m.reviewAuditDraft(proposal,from:saved))
        m.picker = nil
        XCTAssertNil(m.draft)
        m.draft = saved
        XCTAssertFalse(m.reviewAuditDraft(proposal,from:saved))
        XCTAssertEqual(m.draft,saved)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    @MainActor func testReviewCardFitsCompactWindow() async throws {
        _ = NSApplication.shared
        let saved = Config()
        let root = BottomTurnReview(proposal:try bottom(saved),current:saved,practice:{ XCTFail() },review:{ XCTFail() })
            .frame(width:550).environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
        let view = NSHostingView(rootView:root)
        let frame = CGRect(origin:.zero,size:view.fittingSize)
        let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = view
        defer { window.contentView = nil }
        view.frame = frame
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(frame.width,550)
        XCTAssertTrue((120...320).contains(frame.height))
        if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            let out = URL(fileURLWithPath:dir).appendingPathComponent("BottomReview.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:out)
        }
    }
}
