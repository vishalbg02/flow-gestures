import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class DraftTrialTests:XCTestCase {
    private func proposal(_ saved:Config) throws -> GestureAudit.Proposal {
        let reports = saved.profiles.map { GestureAudit($0,config:saved) }
        return try XCTUnwrap(GestureAudit.compareDefaults(saved,reports:reports))
    }
    #if DEBUG
    @MainActor func testEachDirectionAndAxisInDraftLeavesResultsAlone() async throws {
        for flip in [false,true] {
            var saved = Config()
            saved.flip = flip
            let turns = try proposal(saved)
            for edge in Studio.edges {
                let session = Session()
                session.startCheckFixture(turns.draft,quick:true,edge:edge,draft:true)
                XCTAssertTrue(session.quickTurn)
                func play(_ positive:Bool,key:Press) {
                    let frames = Movement.turn.frames(edge:edge,up:positive,config:turns.draft)
                    session.checkFixture(frames.map { Frame(1+$0.time,$0.x,$0.y) } + [Frame(1.82,0,0,count:0)],modifier:key)
                }
                let correct:Press = edge.vertical ? .clear:.one(.option)
                play(true,key:edge.vertical ? .one(.option):.clear)
                XCTAssertTrue(session.turnTip.contains(edge.vertical ? "keys" : "Option"))
                play(false,key:correct)
                XCTAssertTrue(session.turnTip.contains(edge.vertical ? "up":"right"))
                XCTAssertTrue(session.checks.isEmpty)
                play(true,key:correct)
                XCTAssertEqual(session.checks,[edge.vertical ? "Up":"Right"])
                play(false,key:correct)
                XCTAssertEqual(session.checks,edge.vertical ? ["Up","Down"]:["Right","Left"])
                XCTAssertEqual(session.turnAttempts,[3,1])
                XCTAssertFalse(session.running)
                XCTAssertFalse(session.capturing)
                XCTAssertNil(session.lastTurns)
                XCTAssertTrue(session.report.isEmpty)
                XCTAssertNil(session.remainingTrialEdge([edge]))
                XCTAssertEqual(session.trialResults[edge]?.attempts,[3,1])
                XCTAssertEqual(session.trialResults[edge]?.retries.first?.values.reduce(0,+),2)
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                defer { try? FileManager.default.removeItem(at:folder) }
                XCTAssertThrowsError(try session.saveTrialCounts(Studio.edges,to:folder))
                XCTAssertFalse(FileManager.default.fileExists(atPath:folder.path))
                try session.saveTrialCounts([edge],to:folder)
                let contents = try FileManager.default.contentsOfDirectory(atPath:folder.path)
                XCTAssertEqual(contents,["draft-counts-latest.json"])
                let data = try Data(contentsOf:folder.appendingPathComponent("draft-counts-latest.json"))
                let object = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
                XCTAssertEqual(Set(object.keys),["completed","version","results"])
                let rows = try XCTUnwrap(object["results"] as? [[String:Any]])
                XCTAssertEqual(rows.count,1)
                XCTAssertEqual(Set(rows[0].keys),["edge","attempts","retries","activation"])
                XCTAssertEqual(rows[0]["activation"] as? String,edge.vertical ? "sideTurn" : "keyTurn")
                guard case .saved(let report) = DraftReport.load(from:folder) else { return XCTFail() }
                XCTAssertEqual(report.rows.map(\.activation),Array(repeating:edge.vertical ? .sideTurn : .keyTurn,count:2))
                session.dismissDraftPractice()
                XCTAssertTrue(session.trialResults.isEmpty)
                XCTAssertThrowsError(try session.saveTrialCounts([edge],to:folder))
                XCTAssertFalse(session.quickTurn)
                XCTAssertTrue(session.checks.isEmpty)
                XCTAssertNil(session.trigger)
                XCTAssertTrue(session.checkContext.isEmpty)
            }
        }
    }
    @MainActor func testOneSessionAcrossChangedEdges() async throws {
        let turns = try proposal(Config())
        let session = Session()
        for (index,edge) in turns.changed.enumerated() {
            XCTAssertEqual(session.remainingTrialEdge(turns.changed),edge)
            session.startCheckFixture(turns.draft,quick:true,edge:edge,draft:true)
            for direction in [true,false] {
                let path = Movement.turn.frames(edge:edge,up:direction,config:turns.draft)
                session.checkFixture(path.map { Frame(1+$0.time,$0.x,$0.y) } + [Frame(1.82,0,0,count:0)],
                                     modifier:edge.vertical ? .clear:.one(.option))
            }
            XCTAssertEqual(session.trialResults.count,index+1)
            XCTAssertFalse(session.running || session.capturing)
        }
        XCTAssertNil(session.remainingTrialEdge(turns.changed))
        XCTAssertNil(session.lastTurns)
        session.dismissDraftPractice()
        XCTAssertEqual(session.remainingTrialEdge(turns.changed),turns.changed.first)
    }
    @MainActor func testCenterGuideRequiresFullSlideAndNoKeyForEitherDirection() async throws {
        let saved = Config()
        let reports = saved.profiles.map { GestureAudit($0,config:saved) }
        let trial = try XCTUnwrap(GestureAudit.compareDefaults(saved,reports:reports,selecting:[.bottom],centerBottom:true))
        XCTAssertEqual(trial.changed,[.bottom])
        let session = Session()
        session.startCheckFixture(trial.draft,quick:true,edge:.bottom,draft:true)
        session.checkFixture([Frame(1,0.5,0.03),Frame(1.04,0.5,0.11),Frame(1.08,0.65,0.11)],modifier:.clear)
        XCTAssertNotEqual(session.turnCue,.lift)
        session.checkFixture([Frame(1.12,0.68,0.11)],modifier:.clear)
        XCTAssertEqual(session.turnCue,.lift)
        session.checkFixture([Frame(1.16,0,0,count:0)],modifier:.clear)
        XCTAssertEqual(session.checks,["Right"])
        let left = Movement.turn.frames(edge:.bottom,up:false,config:trial.draft)
        session.checkFixture(left.map { Frame(2+$0.time,$0.x,$0.y) } + [Frame(2.82,0,0,count:0)],modifier:.clear)
        XCTAssertEqual(session.checks,["Right","Left"])
        XCTAssertEqual(session.trialResults[.bottom]?.attempts,[1,1])
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        try session.saveTrialCounts([.bottom],to:folder)
        guard case .saved(let report) = DraftReport.load(from:folder) else { return XCTFail() }
        XCTAssertEqual(report.rows.map(\.activation),[.centerTurn,.centerTurn])
        XCTAssertEqual(report.rows.map(\.method),["Center turn · No key","Center turn · No key"])
        XCTAssertFalse(session.running || session.capturing)
        XCTAssertNil(session.lastTurns)
        XCTAssertEqual(saved,Config())
    }
    #endif

    @MainActor func testLaunchCanPresentOnceAndNeverStartsContactCapture() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:url,appearance:true)
        m.page = .audit
        m.pendingTrial = true
        XCTAssertTrue(m.consumeTrialLaunch(available:true))
        XCTAssertFalse(m.consumeTrialLaunch(available:true))
        m.pendingTrial = true
        XCTAssertFalse(m.consumeTrialLaunch(available:false))
        XCTAssertFalse(m.consumeTrialLaunch(available:true))
        m.pendingTrial = true
        m.paused = true
        XCTAssertFalse(m.consumeTrialLaunch(available:true))
        m.paused = false
        XCTAssertFalse(m.consumeTrialLaunch(available:true))
        XCTAssertFalse(m.runtime.running || m.runtime.capturing || m.live || m.sound.enabled || m.stabilize)
        XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
    }

    @MainActor func testTrialRendersNoActionsOrPersistence() async throws {
        _ = NSApplication.shared
        for edge in [Trigger.left,.bottom] {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let m = Workspace(file:url,appearance:true)
            m.config = Config() // Offer the trial for a pre-turn profile.
            let saved = m.config
            let draft = try XCTUnwrap(GestureAudit.turnDraft(saved,app:"*",edge:edge))
            let offer = GestureAudit.Proposal(draft:draft,changed:edge.vertical ? [.left,.bottom,.top] : [.bottom,.top,.left],matches:2,conflicts:0)
            let root = DraftTrialView(proposal:offer,session:m.runtime)
                .environmentObject(m).environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
            let view = NSHostingView(rootView:root)
            let frame = CGRect(origin:.zero,size:view.fittingSize)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            XCTAssertLessThanOrEqual(frame.height,510)
            XCTAssertLessThanOrEqual(frame.width,610)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            if let path = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let output = URL(fileURLWithPath:path).appendingPathComponent("Draft-\(edge.vertical ? "side":"bottom").png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
            }
            XCTAssertEqual(saved,m.config)
            XCTAssertNil(m.draft)
            XCTAssertFalse(m.live || m.stabilize || m.sound.enabled || m.runtime.running)
            XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
        }
    }
}
