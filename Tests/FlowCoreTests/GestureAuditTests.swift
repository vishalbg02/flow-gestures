import XCTest
@testable import FlowCore

final class GestureAuditTests:XCTestCase {
    func testActiveEdgesAndTapsHaveSeparateControls() throws {
        var c = Config()
        for edge in [Trigger.left,.right] {
            c.update(edge,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        }
        let snapshot = c
        let report = GestureAudit(c.profiles[0],config:c)
        XCTAssertEqual(report.rows.count,6)
        XCTAssertEqual(report.intended,10)
        XCTAssertEqual(report.ordinary,34)
        XCTAssertEqual(report.matched,10)
        XCTAssertEqual(report.collisions,2)
        for row in report.rows {
            if row.id.doubleTap || row.id.vertical { XCTAssertFalse(row.needsReview,row.id.rawValue) }
            else { XCTAssertEqual(row.collisions,["Point just after a key press"]) }
        }
        XCTAssertEqual(c,snapshot)
    }

    func testPinNeverOverridesExclusionAndDisabledIsNotCounted() {
        var c = Config()
        c.profiles[2].excluded = true
        c.update(.media,app:c.profiles[1].id,action:.off)
        let excluded = GestureAudit(c.profiles[2],config:c,pinned:c.profiles[1].id)
        XCTAssertEqual(excluded.intended,0)
        XCTAssertEqual(excluded.ordinary,0)
        XCTAssertTrue(excluded.rows.allSatisfy { $0.action == .off && !$0.needsReview })
        let finder = GestureAudit(c.profiles[3],config:c,pinned:c.profiles[1].id)
        XCTAssertEqual(finder.intended,9)
        XCTAssertEqual(finder.ordinary,29)
        XCTAssertEqual(finder.rows.first?.action,.tools)
        XCTAssertEqual(finder.rows.last?.action,.off)
    }

    func testBatchProposalRetainsAssignmentsAndRespectsOverrides() throws {
        var c = Config()
        c.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        let saved = c
        let reports = c.profiles.map { GestureAudit($0,config:c) }
        XCTAssertEqual(reports.map(\.collisions).reduce(0,+),15)
        let proposal = try XCTUnwrap(GestureAudit.compareDefaults(c,reports:reports))
        XCTAssertEqual(proposal.changed,[.left,.bottom,.top])
        XCTAssertEqual(proposal.matches,50)
        XCTAssertEqual(proposal.conflicts,0)
        XCTAssertEqual(c,saved)
        XCTAssertEqual(c.profiles.dropFirst(),proposal.draft.profiles.dropFirst())
        XCTAssertEqual(c.profiles[0].bindings,proposal.draft.profiles[0].bindings)
        XCTAssertNil(GestureAudit.compareDefaults(c,reports:[]))
        c.profiles[1].excluded = true
        c.update(.top,app:c.profiles[2].id,tuning:Tuning(key:nil,fresh:false,gain:1))
        let partial = try XCTUnwrap(GestureAudit.compareDefaults(c,reports:c.profiles.map { GestureAudit($0,config:c) }))
        XCTAssertEqual(partial.matches,40)
        XCTAssertEqual(partial.conflicts,1)
        XCTAssertTrue(partial.draft.profiles[1].excluded)
        XCTAssertEqual(c.profiles[2],partial.draft.profiles[2])
    }

    func testReportFlagsPointingAndUnsupportedZoom() {
        var c = Config()
        c.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
        c.update(.left,app:"*",action:.zoom)
        let rows = GestureAudit(c.profiles[0],config:c).rows
        XCTAssertTrue(rows[0].collisions.contains("Point without a key"))
        XCTAssertTrue(rows[1].needsReview)
        XCTAssertEqual(rows[1].intended,0)
    }
}
