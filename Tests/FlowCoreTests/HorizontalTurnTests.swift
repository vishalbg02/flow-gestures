import XCTest
@testable import FlowCore

final class HorizontalTurnTests:XCTestCase {
    private func run(_ frames:[Frame],config:Config,key:Press = .one(.option),fresh:Bool = true,
                     fault:Int? = nil, button:Bool = false) -> [LiveEffect] {
        var router = LiveRouter()
        router.sample(.clear,at:-61,button:false)
        router.sample(key,at:fresh ? -0.05 : -60,button:false)
        var effects = [LiveEffect]()
        for (i,sample) in frames.enumerated() {
            let press:Press = i == fault ? .clear : key
            if let effect = router.receive(sample,config:config,app:"*",current:press,button:button,soundEnabled:true) {
                XCTAssertEqual(sample.count,0)
                effects.append(effect)
            }
        }
        return effects
    }
    func testTurnBothWaysAtEverySpeedAndInterruption() throws {
        for edge in [Trigger.top,.bottom] {
            var c = try XCTUnwrap(GestureAudit.turnDraft(Config(),app:"*",edge:edge))
            c.flip = true
            for reverse in [false,true] {
                c.reverse = reverse
                for right in [true,false] {
                    for dt in [0.003,0.008,0.025] {
                        let frames = Movement.turn.frames(edge:edge,up:right,config:c)
                        let stroke = frames.enumerated().map { Frame(Double($0.offset)*dt,$0.element.x,$0.element.y) }
                            + [Frame(41*dt,0,0,count:0)]
                        let expected:LiveEffect = edge == .top ? .tools(c.resolve(.top,app:"*")) : .media(right != reverse ? .next:.previous)
                        XCTAssertEqual(run(stroke,config:c),[expected])
                        XCTAssertTrue(run(stroke,config:c,key:.clear).isEmpty)
                        XCTAssertEqual(run(stroke,config:c,fresh:false),[expected])
                        XCTAssertTrue(run(stroke,config:c,button:true).isEmpty)
                        for i in stroke.indices {
                            XCTAssertTrue(run(stroke,config:c,fault:i).isEmpty)
                        }
                        let outer = stroke.map { Frame($0.time,$0.x-0.40,$0.y,count:$0.count) }
                        XCTAssertTrue(run(outer,config:c).isEmpty)
                    }
                }
            }
        }
    }
    func testTapAndSwipeRemainExclusive() throws {
        let c = try XCTUnwrap(GestureAudit.turnDraft(Config(),app:"*",edge:.bottom))
        for x in [0.14,0.5,0.86] {
            let tap = [Frame(0,x,0.03),Frame(0.04,0,0,count:0)]
            let pair = tap + [Frame(0.16,x,0.03),Frame(0.2,0,0,count:0)]
            XCTAssertEqual(run(pair,config:c),x == 0.5 ? [.media(.toggle)] : [])
            XCTAssertEqual(run(tap,config:c),[])
            XCTAssertEqual(run(tap + [Frame(0.16,x,0.03),Frame(0.20,x,0.11),Frame(0.25,x+0.15,0.11),Frame(0.29,0,0,count:0)],config:c),x == 0.5 ? [.media(.next)] : [])
        }
    }
    func testAllFourEdgesCanAvoidSimulatedConflictsWithoutChangingTheirActions() throws {
        let baseline = Config()
        var c = baseline
        for edge in Studio.edges {
            c = try XCTUnwrap(GestureAudit.turnDraft(c,app:"*",edge:edge))
            XCTAssertNil(GestureAudit.turnDraft(c,app:"*",edge:edge))
        }
        XCTAssertNil(c.error)
        for profile in c.profiles {
            let audit = GestureAudit(profile,config:c)
            XCTAssertEqual(audit.matched,10)
            XCTAssertEqual(audit.collisions,0)
            for edge in Trigger.allCases {
                XCTAssertEqual(baseline.resolve(edge,app:profile.id),c.resolve(edge,app:profile.id))
            }
        }
        let app = baseline.profiles[1].id
        let local = try XCTUnwrap(GestureAudit.turnDraft(baseline,app:app,edge:.top))
        XCTAssertEqual(baseline.profiles[0],local.profiles[0])
        XCTAssertTrue(local.tuning(for:.top,app:app).usesTurn)
        XCTAssertFalse(local.tuning(for:.top,app:"*").usesTurn)
        XCTAssertNil(GestureAudit.turnDraft(baseline,app:app,edge:.corner))
    }
}
