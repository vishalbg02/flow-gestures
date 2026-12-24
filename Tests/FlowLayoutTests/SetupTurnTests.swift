import SwiftUI
import AppKit
import XCTest
@testable import Flow
@testable import FlowCore

final class SetupTurnTests:XCTestCase {
    func testBeginnerTextUsesRouterDirectionAndExistingOverrides() throws {
        var c = Config()
        c.flip = true
        c.reverse = true
        let plan = try XCTUnwrap(SetupTurns.check(c))
        XCTAssertEqual(plan.simulate(.right,forward:true)?.previewResult,"Volume decreases")
        XCTAssertEqual(plan.simulate(.left,forward:false)?.previewResult,"Brightness increases")
        XCTAssertEqual(plan.simulate(.bottom,forward:true)?.previewResult,"Previous track")
        XCTAssertEqual(plan.simulate(.top,forward:true)?.previewResult,"Quick Tools appears")
        XCTAssertNil(Rehearsal(.drag,edge:.right,config:plan.preview,app:"*").previewResult)
    }

    func testDefaultExamplesUseActualRouterAndNeverRecommendResidualRisk() throws {
        let c = Config()
        let plan = try XCTUnwrap(SetupTurns.check(c))
        let draft = try XCTUnwrap(plan.proposal?.draft)
        XCTAssertEqual(plan.examples,Studio.edges)
        XCTAssertEqual(plan.before,20)
        XCTAssertEqual(plan.ordinary,170)
        XCTAssertEqual(plan.intended,50)
        for edge in Studio.edges {
            XCTAssertEqual(draft.tuning(for:edge,app:"*").key,edge.vertical ? nil:.option)
            for forward in [true,false] {
                XCTAssertEqual(plan.simulate(edge,forward:forward)?.action,c.resolve(edge,app:"*").action)
            }
        }
        XCTAssertNil(plan.simulate(.corner,forward:true))
        let current = try XCTUnwrap(SetupTurns.check(draft))
        XCTAssertNil(current.proposal)
        XCTAssertEqual(current.before,0)
        XCTAssertEqual(current.preview,draft)
        var conflict = c
        conflict.update(.left,app:c.profiles[1].id,tuning:Tuning(key:nil,fresh:false,gain:1))
        XCTAssertNil(SetupTurns.check(conflict))
        conflict.profiles[1].excluded = true
        let protected = try XCTUnwrap(SetupTurns.check(conflict))
        XCTAssertEqual(protected.preview.profiles[1],conflict.profiles[1])
        conflict.width = 1
        XCTAssertNil(SetupTurns.check(conflict))
    }

    @MainActor func testPreviewReviewCancelAndStalePlansCannotSaveOrStart() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        m.config = Config() // Pre-turn configuration.
        let plan = try XCTUnwrap(SetupTurns.check(m.config))
        let proposal = try XCTUnwrap(plan.proposal)
        m.page = .audit
        XCTAssertTrue(m.reviewAuditDraft(proposal,from:plan.source))
        XCTAssertEqual(m.draft,proposal.draft)
        XCTAssertEqual(m.editorTab,3)
        XCTAssertEqual(m.config,plan.source)
        m.draft = nil
        m.pinned = "*"
        XCTAssertFalse(m.reviewAuditDraft(proposal,from:plan.source))
        m.pinned = nil
        m.config.flip.toggle()
        XCTAssertFalse(m.reviewAuditDraft(proposal,from:plan.source))
        XCTAssertNil(m.draft)
        XCTAssertFalse(m.everyday.running || m.live || m.runtime.running || m.sound.enabled || m.stabilize)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    @MainActor func testSetupTurnPreviewFitsBothThemes() async throws {
        _ = NSApplication.shared
        let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),appearance:true,initialConfig:.personal)
        m.reduce = true
        m.page = .setup
        m.isFirstLesson = true
        for dark in [true,false] {
            m.dark = dark
            let root = SetupView()
                .environmentObject(m).frame(width:712).padding(14)
                .environment(\.colorScheme,dark ? .dark:.light).background(Color(rgb:dark ? 0x121620:0xf8faff))
            let view = NSHostingView(rootView:root)
            let frame = CGRect(origin:.zero,size:view.fittingSize)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            XCTAssertTrue(m.lessonWindow.window === window)
            XCTAssertTrue(m.config.haptics)
            XCTAssertEqual(frame.width,740)
            XCTAssertLessThanOrEqual(frame.height,535)
            XCTAssertFalse(m.lesson.running || m.live || m.sound.enabled)
            if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
                view.cacheDisplay(in:view.bounds,to:bitmap)
                let out = URL(fileURLWithPath:dir).appendingPathComponent(dark ? "SetupTurns.png":"SetupTurnsLight.png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:out)
            }
        }
    }
}
