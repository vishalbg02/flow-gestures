import XCTest
@testable import FlowCore

final class InwardTurnRouteTests: XCTestCase {
    private func turned(_ edge:Trigger, flip:Bool = false) -> Config {
        var c = Config()
        c.flip = flip
        c.update(edge,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        return c
    }

    private func stroke(_ edge: Trigger, depth:Double = 0.12, travel:Double = 0.25,
                        dt:Double = 0.008, y:Double = 0.5, noise:Double = 0) -> [Frame] {
        let x = edge == .right ? 0.963 : 0.037
        let sign = edge == .right ? -1.0 : 1.0
        var path = [Frame]()
        for i in 0...40 {
            let t = Double(i)
            let dx = min(t/14,1) * depth + noise * sin(t/3)
            let dy = max(0,(t-14)/26) * travel + noise * cos(t/4)
            path.append(Frame(1+t*dt,x+sign*dx,y+dy))
        }
        path.append(Frame(1+41*dt,0,0,count:0))
        return path
    }

    private func run(_ frames:[Frame], _ config:Config, app:String = "*",
                     pin:String? = nil, sound:Bool = true) -> [LiveEffect] {
        var router = LiveRouter()
        return frames.compactMap { frame in
            let proposal = router.receive(frame,config:config,app:app,pinned:pin,current:.clear,soundEnabled:sound)
            if frame.count != 0 { XCTAssertNil(proposal) }
            return proposal
        }
    }

    func testMinimumInwardDepthIsIndependentOfStartPosition() {
        // The helper emits each coordinate independently with six decimals.
        // Generating end = start + depth would mask subtraction errors.
        for edge in [Trigger.left,.right] {
            let config = turned(edge)
            for inset in 2...120 {
                for sign in [-1,1] {
                    for rounded in [false,true] {
                        for depth in [54_999,55_000,55_001] {
                            func point(_ dx:Int, _ dy:Int, _ tick:Int) -> Frame {
                                let x = inset * 1_000 + dx
                                let fromLeft = edge == .right ? 1_000_000 - x : x
                                return Frame(Double(tick) * 0.008, Double(fromLeft) / 1_000_000,
                                             Double(500 + sign * dy) / 1_000)
                            }
                            var path = [point(0,0,0)]
                            if rounded { path += [point(35_000,7,1),point(50_000,30,2)] }
                            path += [point(depth,rounded ? 49 : 0,3),point(depth,75,4),point(depth,160,5),
                                     Frame(0.048,0,0,count:0)]
                            let actions = run(path,config)
                            let context = "\(edge) inset \(inset), depth \(depth), rounded \(rounded), sign \(sign)"
                            if depth < 55_000 {
                                XCTAssertTrue(actions.isEmpty,context)
                            } else {
                                XCTAssertEqual(actions.count,1,context)
                                switch (edge, actions.first) {
                                case (.right,.volume(let delta)),(.left,.brightness(let delta)):
                                    XCTAssertEqual(delta > 0, sign > 0,context)
                                default: XCTFail(context)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    func testNoisyShortAndLongApproachesBothDirections() {
        var cases = 0
        for edge in [Trigger.right,.left] {
            for flip in [false,true] {
                let config = turned(edge,flip:flip)
                for depth in [0.065,0.08,0.10,0.12,0.133] {
                    for travel in [-0.26,0.26] {
                        for dt in [0.004,0.008,0.016,0.04] {
                            for noise in [0.0,0.003,0.006] {
                                let path = stroke(edge,depth:depth,travel:travel,dt:dt,noise:noise)
                                let results = run(path,config)
                                XCTAssertEqual(results.count,1)
                                switch (edge,results.first) {
                                case (.right,.volume(let delta)),(.left,.brightness(let delta)):
                                    XCTAssertEqual(delta > 0,(travel > 0) != flip)
                                default: XCTFail("No valid proposal for \(edge) \(depth), \(travel), \(dt), \(noise)")
                                }
                                cases += 1
                            }
                        }
                    }
                }
            }
        }
        XCTAssertEqual(cases,480)
    }

    func testLongInwardApproachCannotBecomeUnlimitedSidewaysMovement() {
        for edge in [Trigger.left,.right] {
            let c = turned(edge)
            for depth in [-0.025,0.0,0.03,0.05,0.190001,0.2,0.31] {
                XCTAssertTrue(run(stroke(edge,depth:depth),c).isEmpty)
            }
            XCTAssertTrue(run(stroke(edge,travel:0.11),c).isEmpty)
            for motion in [Movement.straight,.diagonal] {
                let frames = motion.frames(edge:edge,up:true,config:c)
                XCTAssertTrue(run(frames + [Frame(0.81,0,0,count:0)],c).isEmpty)
            }
        }
    }

    func testLegLocksAfterTurningAndRejectsDriftEvenIfItReturns() {
        let c = turned(.right)
        var path = stroke(.right,depth:0.065)
        path[24] = Frame(1.192,0.834,0.60)
        XCTAssertTrue(run(path,c).isEmpty)
        XCTAssertEqual(run(path + stroke(.right),c).count,1)
    }

    func testInterruptionsThroughoutAnInwardTurn() {
        var cases = 0
        for edge in [Trigger.left,.right] {
            let config = turned(edge)
            let frames = stroke(edge)
            for at in frames.indices.dropFirst() {
                for fault in 0..<7 {
                    var r = LiveRouter()
                    for (i,sample) in frames.enumerated() {
                        let affected = i == at
                        var f = sample
                        if affected {
                            switch fault {
                            case 0: f = Frame(f.time,f.x,f.y,count:2)
                            case 1: f = Frame(f.time,f.x,f.y,id:99)
                            case 2: f = Frame(f.time+0.2,f.x,f.y,count:f.count)
                            case 3: r.interrupt()
                            default: break
                            }
                        }
                        let app = affected && fault == 4 ? "other.app" : "*"
                        let key:Press = affected && fault == 5 ? .one(.option) : .clear
                        let effect = r.receive(f,config:config,app:app,current:key,
                                               button:affected && fault == 6,soundEnabled:true)
                        XCTAssertNil(effect)
                    }
                    cases += 1
                }
            }
        }
        XCTAssertEqual(cases,574)
    }

    func testComparisonRequiresFullTravelAndCleanLift() {
        let c = turned(.right)
        let start = [Frame(0,0.96,0.4),Frame(0.02,0.88,0.4),Frame(0.04,0.88,0.5)]
        XCTAssertNil(Movement.match(start,edge:.right,config:c,turn:true))
        let complete = start + [Frame(0.06,0.88,0.6)]
        XCTAssertNotNil(Movement.match(complete,edge:.right,config:c,turn:true))
        for end in [Frame(0.08,0.84,0.47),Frame(0.08,0.72,0.65),Frame(0.08,0.88,0.65,count:2)] {
            XCTAssertNil(Movement.match(complete+[end],edge:.right,config:c,turn:true))
        }
    }

    func testDraftReviewCoversInheritedAndExplicitRules() throws {
        var before = Config()
        before.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
        var after = before
        after.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        for profile in before.profiles where !profile.excluded {
            let app = profile.id
            let old = try XCTUnwrap(ActivationReview.evaluate(before,edge:.right,app:app))
            let new = try XCTUnwrap(ActivationReview.evaluate(after,edge:.right,app:app))
            XCTAssertEqual(old.conflicts.count,1)
            XCTAssertEqual(new.intended,2)
            XCTAssertTrue(new.conflicts.isEmpty)
            XCTAssertEqual(old.trials.first?.action,new.trials.first?.action)
        }
        after.profiles[1].excluded = true
        XCTAssertNil(ActivationReview.evaluate(after,edge:.right,app:after.profiles[1].id))
    }

    func testRightEdgeChangePreservesPerAppActionsAndExclusions() {
        var c = turned(.right)
        let frames = stroke(.right)
        XCTAssertEqual(run(frames,c,app:"com.apple.finder",sound:false),[])
        for app in ["com.apple.Safari","com.apple.dt.Xcode"] {
            XCTAssertEqual(run(frames,c,app:app,sound:false),[.tools(c.resolve(.right,app:app))])
        }
        XCTAssertEqual(run(frames,c,app:"com.apple.Music",sound:false),[.media(.next)])
        c.profiles[3].excluded = true
        XCTAssertTrue(run(frames,c,app:"com.apple.finder",pin:"com.apple.Music").isEmpty)
        c.update(.right,app:"com.apple.Safari",tuning:Tuning(key:.control,fresh:true,gain:1))
        XCTAssertTrue(run(frames,c,app:"com.apple.Safari").isEmpty)
    }

    func testTurnGuideAndSimulationRespectExcludedCorners() {
        for edge in [Trigger.left,.right] {
            var c = turned(edge)
            c.start = 0; c.end = 0.25; c.excludeCorners = true
            let frames = Movement.turn.frames(edge:edge,up:false,config:c)
            XCTAssertEqual(Recognizer().zone(frames[0],c),edge)
            XCTAssertEqual(run(frames+[Frame(0.815,0,0,count:0)],c).count,1)
            let rows = ActivationReview.compare(c,edge:edge,app:"*")
            XCTAssertEqual(rows.first?.intended,2)
            XCTAssertTrue(rows.first?.conflicts.isEmpty == true)
            XCTAssertTrue(rows.contains { $0.tuning.caption == "Slide only" && $0.accidental == 1 })
        }
    }
}
