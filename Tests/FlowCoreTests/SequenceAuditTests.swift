import XCTest
@testable import FlowCore

final class SequenceAuditTests:XCTestCase {
    func testContinuousRecoveryAcrossProfilesSpeedsAndDirections() throws {
        var run = SequenceAudit()
        for key in Key.allCases {
            for flip in [false,true] {
                for reverse in [false,true] {
                    var c = Config()
                    c.key = key
                    c.flip = flip
                    c.reverse = reverse
                    let reports = c.profiles.map { GestureAudit($0,config:c) }
                    let full = try XCTUnwrap(GestureAudit.compareDefaults(c,reports:reports,centerBottom:true))
                    for config in [c,full.draft] {
                        XCTAssertNil(config.error)
                        for profile in config.profiles { run.check(profile,config:config) }
                    }
                }
            }
        }
        XCTAssertEqual(run.expected,4800)
        XCTAssertEqual(run.interruptions,4800)
        XCTAssertEqual(run.blocked,run.interruptions)
        XCTAssertEqual(run.matched,run.expected)
        XCTAssertTrue(run.issues.isEmpty,String(describing:run.issues.first))
    }

    func testPinsExclusionsHoldsAndDisabledEdges() {
        var run = SequenceAudit()
        var config = Config()
        let pin = config.profiles[1].id
        config.profiles[2].excluded = true
        for edge in [Trigger.top,.left,.bottom] { config.update(edge,app:pin,action:.off) }
        for delay in [150,300,500] {
            var activation = Tuning(key:nil,fresh:false,gain:0.5)
            activation.holdMS = delay
            config.update(.right,app:pin,tuning:activation)
            XCTAssertNil(config.error)
            for profile in config.profiles { run.check(profile,config:config,pinned:pin) }
        }
        XCTAssertEqual(run.expected,72)
        XCTAssertEqual(run.blocked,72)
        XCTAssertEqual(run.matched,72)
        XCTAssertTrue(run.issues.isEmpty)
    }

    func testCoveredRightZoneIdentifiesUnreachableRoute() {
        var config = Config()
        config.start = 0.85
        config.width = 0.20
        XCTAssertNil(config.error)
        var run = SequenceAudit()
        run.check(config.profiles[0],config:config)
        XCTAssertEqual(run.expected,24)
        XCTAssertLessThan(run.matched,run.expected)
        XCTAssertTrue(run.issues.contains { $0.edge == .right && $0.profile == "Default" })
    }
}
