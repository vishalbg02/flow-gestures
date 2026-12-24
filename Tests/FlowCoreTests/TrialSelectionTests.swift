import XCTest
@testable import FlowCore

final class TrialSelectionTests:XCTestCase {
    func testEverySelectedSubsetLeavesOtherEdgesAndOverridesAlone() throws {
        var saved = Config()
        saved.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        let reports = saved.profiles.map { GestureAudit($0,config:saved) }
        let choices = try XCTUnwrap(GestureAudit.compareDefaults(saved,reports:reports)).changed
        XCTAssertEqual(Set(choices),[.left,.bottom,.top])
        for bits in 1..<(1 << choices.count) {
            let selected = Set(choices.indices.filter { bits & (1 << $0) != 0 }.map { choices[$0] })
            let result = try XCTUnwrap(GestureAudit.compareDefaults(saved,reports:reports,selecting:selected))
            XCTAssertEqual(Set(result.changed),selected)
            let after = result.draft.profiles.map { GestureAudit($0,config:result.draft) }
            XCTAssertEqual(after.map(\.collisions).reduce(0,+),result.conflicts)
            XCTAssertEqual(after.map(\.matched).reduce(0,+),result.matches)
            XCTAssertEqual(result.draft.profiles.dropFirst(),saved.profiles.dropFirst())
            for edge in Studio.edges {
                if selected.contains(edge) { XCTAssertTrue(result.draft.tuning(for:edge,app:"*").usesTurn) }
                else { XCTAssertEqual(saved.tuning(for:edge,app:"*"),result.draft.tuning(for:edge,app:"*")) }
            }
        }
        for unsupported:Set<Trigger> in [[],[.bottom,.right],[.media],[.corner,.top]] {
            XCTAssertNil(GestureAudit.compareDefaults(saved,reports:reports,selecting:unsupported))
        }
    }

    func testKeyFailuresHaveDistinctCausesAndStayBlockedUntilLift() throws {
        for edge in [Trigger.top,.bottom] {
            // Exercise all failure reasons, including the timed mode available for Control.
            var saved = Config()
            saved.key = .control
            let config = try XCTUnwrap(GestureAudit.turnDraft(saved,app:"*",edge:edge))
            let track = Movement.turn.frames(edge:edge,up:true,config:config)
            let key = Press.one(.control)
            let failures:[(Press,Double,Press,TurnMiss)] = [
                (.clear,-0.1,key,.keyMissing), (.one(.shift),-0.1,key,.key),
                (key,-0.501,key,.keyEarly), (key,-0.1,.clear,.keyChanged)
            ]
            for (initial,time,mid,reason) in failures {
                var router = LiveRouter()
                router.sample(.clear,at:-1,button:false)
                router.sample(initial,at:time,button:false)
                for (index,frame) in track.enumerated() {
                    XCTAssertNil(router.receive(frame,config:config,app:"*",current:index < 15 ? initial:mid))
                }
                XCTAssertNil(router.receive(Frame(0.81,0,0,count:0),config:config,app:"*",current:mid))
                XCTAssertEqual(router.turnMiss,reason)
                XCTAssertNil(router.matched)
                router.sample(.clear,at:1,button:false)
                router.sample(key,at:1.5,button:false)
                for frame in track {
                    XCTAssertNil(router.receive(Frame(2+frame.time,frame.x,frame.y),config:config,app:"*",current:key))
                }
                XCTAssertNotNil(router.receive(Frame(2.81,0,0,count:0),config:config,app:"*",current:key))
                XCTAssertEqual(router.matched,edge)
                XCTAssertNil(router.turnMiss)
            }
        }
    }
}
