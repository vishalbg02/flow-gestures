import XCTest
@testable import FlowCore

/// Constructed paths through the production router. No hardware or dispatch.
final class CenterMatrixTests:XCTestCase {
    private func config(reverse:Bool = false) -> Config {
        var c = Config()
        c.reverse = reverse
        c.update(.bottom,app:"*",action:.tracks,tuning:.bottomCenter(from:c.tuning(for:.bottom,app:"*")))
        return c
    }

    private func stroke(x:Double = 0.5,y:Double = 0.03,depth:Double = 0.12,
                        slide:Double = 0.24,steps:Int = 12,dt:Double = 0.008) -> [Frame] {
        (0...3*steps).map { i in
            let rise = Double(min(i,steps))/Double(steps)
            let turn = Double(max(i-steps,0))/Double(2*steps)
            return Frame(Double(i)*dt,x+turn*slide,y+rise*depth,area:1)
        }
    }

    private enum Fault:CaseIterable {
        case extra, swapped, click, interrupted, gap, app, pinned, key, approach
    }
    private func play(_ path:[Frame],config:Config,key:Press = .clear,fault:Fault? = nil,
                      at:Int = -1,file:StaticString = #filePath,line:UInt = #line) -> LiveEffect? {
        var router = LiveRouter()
        router.sample(.clear,at:-0.2,button:false)
        router.sample(key,at:-0.05,button:false)
        let end = Frame(path.last!.time+0.008,0,0,count:0)
        for (i,raw) in (path+[end]).enumerated() {
            let event = i == at ? fault : nil
            if event == .interrupted { router.interrupt() }
            if event == .approach {
                let partial = Frame(line:"F 1 \(raw.time) 1 1 2 0.5 0.03 1")!
                XCTAssertNil(router.receive(partial,config:config,app:"*",current:key),file:file,line:line)
            }
            // Keep timestamps monotonic after a simulated input stall.
            let t = raw.time + (fault == .gap && i >= at ? 0.15:0)
            let frame = Frame(t,raw.x,raw.y,count:event == .extra ? 2:raw.count,
                              id:event == .swapped ? 2:raw.id,area:raw.area)
            let effect = router.receive(frame,config:config,app:event == .app ? "org.example.other":"*",
                                        pinned:event == .pinned ? "*":nil,
                                        current:event == .key ? .one(.shift):key,button:event == .click)
            if i == path.count { return effect }
            XCTAssertNil(effect,"Fired before lift at frame \(i)",file:file,line:line)
        }
        return nil
    }

    func testBothDirectionsDepthSpeedAndStartMatrix() {
        let rates:[(Int,Double)] = [(4,0.005),(8,0.008),(16,0.013),(24,0.024)]
        var total = 0
        for reverse in [false,true] {
            let c = config(reverse:reverse)
            XCTAssertNil(c.error)
            for sign in [-1.0,1.0] {
                let expected = LiveEffect.media((sign > 0) != reverse ? .next:.previous)
                for depth in [0.06,0.08,0.12,0.14,0.15,0.17,0.19] {
                    for x in [1.0/3,0.5,2.0/3] {
                        for y in [0.0,0.03,0.06] {
                            for (steps,dt) in rates {
                                let path = stroke(x:x,y:y,depth:depth,slide:sign*0.24,steps:steps,dt:dt)
                                XCTAssertEqual(play(path,config:c),expected,"\(x), \(y), depth \(depth), \(steps) steps at \(dt)")
                                total += 1
                            }
                        }
                    }
                }
            }
        }
        XCTAssertEqual(total,1008)
    }

    func testStartAndMotionLimits() {
        let c = config()
        for sign in [-1.0,1.0] {
            let expected = LiveEffect.media(sign > 0 ? .next:.previous)
            for x in [0.20,0.31,1.0/3-0.0001,2.0/3+0.0001,0.69,0.80] {
                XCTAssertNil(play(stroke(x:x,slide:sign*0.19),config:c))
            }
            for y in [0.0601,0.09,0.12,0.25] {
                XCTAssertNil(play(stroke(y:y,slide:sign*0.24),config:c))
            }
            for depth in [0.0,0.02,0.0549,0.2001,0.25] {
                XCTAssertNil(play(stroke(depth:depth,slide:sign*0.24),config:c))
            }
            for length in [0.0,0.08,0.12,0.17,0.1799] {
                XCTAssertNil(play(stroke(slide:sign*length),config:c))
            }
            for x in [1.0/3,0.4,0.5,0.6,2.0/3] {
                for length in [0.18,0.1801,0.26] {
                    XCTAssertEqual(play(stroke(x:x,slide:sign*length),config:c),expected,"x \(x) slide \(sign*length)")
                }
                XCTAssertNil(play(stroke(x:x,slide:sign*0.179999),config:c))
            }
        }
    }

    func testReversalBacktrackAndPivotReturnAreLatchedUntilLift() {
        let c = config()
        for sign in [-1.0,1.0] {
            let forward = stroke(slide:sign*0.28)
            for retreat in [0.076,0.14,0.28,0.32,0.51] {
                var path = forward
                let pivot = 0.5 + sign*(0.28-retreat)
                path.append(Frame(0.30,pivot,0.15))
                path.append(Frame(0.31,0.5+sign*0.26,0.15))
                XCTAssertNil(play(path,config:c),"retreat \(retreat)")
            }
            // Return exactly to the pivot before a long slide in the other direction.
            var crossed = stroke(slide:sign*0.07)
            crossed.append(Frame(0.30,0.5,0.15))
            crossed.append(Frame(0.31,0.5-sign*0.26,0.15))
            XCTAssertNil(play(crossed,config:c))
            var small = forward
            small.append(Frame(0.30,0.5+sign*0.24,0.15))
            XCTAssertEqual(play(small,config:c),.media(sign > 0 ? .next:.previous))
        }
    }

    func testModifiersAndInterruptionAtEveryContactSample() {
        let c = config()
        var total = 0
        for sign in [-1.0,1.0] {
            let path = stroke(slide:sign*0.24)
            for key:Press in [.one(.option),.one(.control),.one(.shift),.one(.command),.one(.fn),.precision,.mixed] {
                XCTAssertNil(play(path,config:c,key:key))
            }
            for fault in Fault.allCases {
                for i in 1...path.count {
                    if i == path.count && (fault == .extra || fault == .swapped) { continue }
                    XCTAssertNil(play(path,config:c,fault:fault,at:i),"\(fault), frame \(i)")
                    total += 1
                }
            }
        }
        XCTAssertEqual(total,662)
    }

    func testOneResultPerLiftAndRecoveryOnTheNextContact() {
        let c = config()
        var router = LiveRouter()
        var sent = [LiveEffect]()
        for i in 0..<30 {
            let sign = i.isMultiple(of:2) ? 1.0 : -1.0
            let base = Double(i)*0.50
            let cancelled = i.isMultiple(of:3)
            for (j,f) in stroke(slide:sign*0.24).enumerated() {
                let frame = Frame(base+f.time,f.x,f.y,count:cancelled && j == 25 ? 2:1,id:i+1)
                XCTAssertNil(router.receive(frame,config:c,app:"*",current:.clear))
            }
            let effect = router.receive(Frame(base+0.30,0,0,count:0),config:c,app:"*",current:.clear)
            XCTAssertEqual(effect,cancelled ? nil:.media(sign > 0 ? .next:.previous))
            if let effect { sent.append(effect) }
            XCTAssertNil(router.receive(Frame(base+0.31,0,0,count:0),config:c,app:"*",current:.clear))
        }
        XCTAssertEqual(sent.filter { $0 == .media(.next) }.count,10)
        XCTAssertEqual(sent.filter { $0 == .media(.previous) }.count,10)
    }

    func testPointingDiagonalDriftAndWideningContact() {
        let c = config()
        for sign in [-1.0,1.0] {
            for depth in [0.0,0.03,0.06,0.10,0.16,0.19] {
                let diagonal = (0...40).map { i in
                    let t = Double(i)/40
                    return Frame(t*0.4,0.5+sign*0.25*t,0.03+depth*t)
                }
                XCTAssertNil(play(diagonal,config:c))
            }
            let clean = stroke(slide:sign*0.24)
            for start in [8,15,27,35] {
                let palm = clean.enumerated().map { i,f in
                    Frame(f.time,f.x,f.y,area:(start...start+1).contains(i) ? 380:57)
                }
                XCTAssertNil(play(palm,config:c))
            }
            for offset in [0.05,-0.05] {
                var drift = clean
                drift.append(Frame(0.30,0.5+sign*0.25,0.15+offset))
                XCTAssertNil(play(drift,config:c))
            }
        }
    }
}