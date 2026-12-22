import XCTest
@testable import FlowCore

final class LaunchTests: XCTestCase {
    private let key = Press.one(.option)
    private let defaultApp = "com.apple.finder"
    private let origin = Frame(1,0.94,0.3)
    private let moving = Frame(1.04,0.94,0.57)
    private let lift = Frame(1.08,0,0,count:0)
    private func router(_ p:Press = .one(.option)) -> LiveRouter {
        var r = LiveRouter()
        r.sample(.clear,at:0,button:false)
        r.sample(p,at:0.92,button:false)
        return r
    }
    func testVolumeOnlyArmedAndOnlyOnLift() {
        for armed in [false,true] {
            var r = router()
            for f in [origin,moving] {
                XCTAssertNil(r.receive(f,config:Config(),app:defaultApp,current:key,soundEnabled:armed))
            }
            XCTAssertEqual(r.preview != nil,armed)
            let end = r.receive(lift,config:Config(),app:defaultApp,current:key,soundEnabled:armed)
            if case .volume(let v) = end { XCTAssertTrue(armed); XCTAssertEqual(v,0.36,accuracy:0.0001) }
            else { XCTAssertFalse(armed) }
            XCTAssertNil(r.receive(lift,config:Config(),app:defaultApp,current:key,soundEnabled:armed))
        }
        XCTAssertEqual(LiveRoute.level(base:0.1,change:-0.6,precise:false,minimum:0),0)
        XCTAssertEqual(LiveRoute.level(base:0.319,change:0,precise:true),0.319)
    }
    func testDirectProfileOrdinaryKeyAndNoKeyAreDistinct() {
        var c = Config()
        c.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
        let attempts = Rehearsal.Attempt.allCases.map { Rehearsal($0,edge:.right,config:c,app:defaultApp) }
        XCTAssertEqual(attempts.filter(\.unexpected).map(\.attempt),[.point])
    }
    func testDisarmDuringContact() {
        var r = router()
        for f in [origin,moving] {
            XCTAssertNil(r.receive(f,config:Config(),app:defaultApp,current:key,soundEnabled:true))
        }
        XCTAssertNil(r.receive(lift,config:Config(),app:defaultApp,current:key,soundEnabled:false))
        XCTAssertNil(r.matched)
    }
    func testPrecontactNeverCommitsLift() throws {
        XCTAssertNil(Frame(line:"F 2 1.06 1 1 8 0.94 0.5 1"))
        for phase in [1,2] {
            let interrupt = try XCTUnwrap(Frame(line:"F 2 1.06 1 1 \(phase) 0.94 0.5 1"))
            var r = router()
            for f in [origin,moving,interrupt,lift] {
                XCTAssertNil(r.receive(f,config:Config(),app:defaultApp,current:key,soundEnabled:true))
            }
            var idle = router()
            let approach = try XCTUnwrap(Frame(line:"F 1 0.96 1 1 \(phase) 0.94 0.5 1"))
            let result = [approach,origin,moving,lift].compactMap {
                idle.receive($0,config:Config(),app:defaultApp,current:key,soundEnabled:true)
            }
            XCTAssertEqual(result.count,1)
        }
    }
    func testCornerMuteAndTapCancellation() {
        let taps = [Frame(1,0.97,0.97), Frame(1.04,0,0,count:0),Frame(1.17,0.96,0.95),Frame(1.21,0,0,count:0)]
        for scenario in 0...3 {
            var r = router()
            var results = [LiveEffect]()
            for (i,f) in taps.enumerated() {
                if i == 2 && scenario == 1 { r.sample(.clear,at:1.09,button:false); r.sample(key,at:1.12,button:false) }
                if i == 2 && scenario == 2 { r.interrupt() }
                if let effect = r.receive(f,config:Config(),app:defaultApp,current:key,soundEnabled:scenario != 3) { results.append(effect) }
            }
            XCTAssertEqual(results,scenario == 0 ? [.mute]:[])
        }
    }
    func testPrecisionRequiresEligibleLevel() {
        for chord in [false,true] {
            var c = Config(); c.precisionChord = chord
            var r = router(.precision)
            let effects = [origin,moving,lift].compactMap {
                r.receive($0,config:c,app:defaultApp,current:.precision,soundEnabled:true)
            }
            XCTAssertEqual(effects.count,chord ? 1:0)
            XCTAssertEqual(r.precise,chord)
            var other = router(.precision)
            for f in [origin,moving,lift] {
                XCTAssertNil(other.receive(f,config:c,app:"com.apple.Safari",current:.precision,soundEnabled:true))
            }
        }
    }
    func testTemporaryPrecisionCancelsMidStrokeKeyChange() {
        var c = Config(); c.precisionChord = true
        var r = router()
        for f in [origin,moving] { _ = r.receive(f,config:c,app:defaultApp,current:key,soundEnabled:true) }
        r.sample(.precision,at:1.05,button:false)
        XCTAssertNil(r.receive(lift,config:c,app:defaultApp,current:.precision,soundEnabled:true))
    }
    func testRehearsalAllZonesAndOrdinaryPointing() {
        for edge in Studio.edges {
            for example in Rehearsal.Attempt.allCases {
                let sample = Rehearsal(example,edge:edge,config:Config(),app:defaultApp)
                XCTAssertEqual(sample.action != nil,sample.deliberate,"\(edge) \(example): \(sample.explanation)")
            }
        }
        var c = Config()
        c.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
        XCTAssertTrue(Rehearsal(.point,edge:.right,config:c,app:defaultApp).unexpected)
        XCTAssertNil(Rehearsal(.palm,edge:.right,config:c,app:defaultApp).action)
        XCTAssertNil(Rehearsal(.held,edge:.right,config:c,app:defaultApp).action)
        c.update(.right,app:"*",tuning:Tuning(key:.option,fresh:false,gain:1))
        XCTAssertTrue(Rehearsal(.held,edge:.right,config:c,app:defaultApp).unexpected)
        XCTAssertEqual(Rehearsal(.forward,edge:.right,config:c,app:"com.apple.Safari").action,.tools)
        c.profiles[3].excluded = true
        XCTAssertNil(Rehearsal(.forward,edge:.right,config:c,app:defaultApp,pin:"com.apple.Safari").action)
    }
    func testHoldAndInwardActivation() {
        for delay in [150,300,500,0] {
            var c = Config()
            var tune = Tuning(key:nil,fresh:false,gain:1,inward:delay == 0)
            if delay != 0 { tune.holdMS = delay }
            c.update(.right,app:"*",tuning:tune)
            XCTAssertNil(c.error)
            for direction in [Rehearsal.Attempt.forward,.backward] {
                XCTAssertEqual(Rehearsal(direction,edge:.right,config:c,app:defaultApp).action,.volume)
            }
            var r = router(.clear)
            for f in [origin,moving,lift] { XCTAssertNil(r.receive(f,config:c,app:defaultApp,current:.clear,soundEnabled:true)) }
        }
    }
    func testValidatedSegmentsBothDirections() {
        var c = Config()
        c.excludeCorners = true; c.end = 0.25
        for d in [Rehearsal.Attempt.forward,.backward] {
            XCTAssertEqual(Rehearsal(d,edge:.right,config:c,app:defaultApp).action,.volume)
        }
        XCTAssertEqual(Recognizer().zone(Frame(0,0.95,0.95),c),.corner)
        XCTAssertNil(Recognizer().zone(Frame(0,0.05,0.04),c))
        c.start = 0.65
        XCTAssertNotNil(c.error)
        XCTAssertNil(Recognizer().zone(Frame(0,0.05,0.5),c))
        c.start = 0; c.end = 0.15; c.width = 0.2
        XCTAssertNotNil(c.error)
        c = Config(); c.hudStyle = "invalid"
        XCTAssertNotNil(c.error)
    }
}
