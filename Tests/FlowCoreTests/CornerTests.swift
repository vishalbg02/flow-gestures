import XCTest
@testable import FlowCore

final class CornerTests: XCTestCase {
    private let app = "com.apple.finder"
    private let points: [Trigger:(Double,Double)] = [.corner:(0.97,0.96),.topLeft:(0.03,0.96),.bottomLeft:(0.03,0.04),.bottomRight:(0.97,0.04)]

    private func setup(easy: Bool = true, key: Key? = .option) -> Config {
        var c = Config.personal.settingEasy(easy)
        for corner in Trigger.corners { c.update(corner,app:"*",action:.overview,tuning:Tuning(key:key,fresh:false,gain:1)) }
        return c
    }
    private func tap(_ point: (Double,Double), _ c: Config, keys: Press) -> [Trigger] {
        var r = LiveRouter(), hits = [Trigger]()
        r.sample(.clear,at:0.9,button:false); r.sample(keys,at:0.95,button:false)
        for t in [1.0,1.2] {
            for f in [Frame(t,point.0,point.1),Frame(t+0.04,point.0,point.1),Frame(t+0.06,0,0,count:0)] {
                if let effect = r.receive(f,config:c,app:app,current:keys) {
                    XCTAssertEqual(effect,.system(.overview))
                    if let hit = r.matched { hits.append(hit) }
                }
            }
        }
        return hits
    }

    func testEveryCornerHasItsOwnDoubleTap() {
        for key in [Key.option,nil] {
            for easy in [true,false] {
                let c = setup(easy:easy,key:key)
                XCTAssertNil(c.error)
                for (corner,point) in points { XCTAssertEqual(tap(point,c,keys:key.map(Press.one) ?? .clear),[corner],"\(corner) \(easy)") }
            }
        }
        // Without its key, a corner tap does nothing.
        for (corner,point) in points { XCTAssertEqual(tap(point,setup(),keys:.clear),[],"\(corner)") }
        var off = setup()
        for corner in Trigger.corners { off.update(corner,app:"*",action:.off) }
        for (corner,point) in points { XCTAssertEqual(tap(point,off,keys:.one(.option)),[],"\(corner)") }
    }

    func testSlidesMayBeginInACornerThatNeedsAKey() {
        let c = setup()
        for (edge,x,from,direction) in [(Trigger.right,0.985,0.97,-1.0),(.left,0.015,0.97,-1),(.right,0.985,0.03,1),(.left,0.015,0.03,1)] {
            var r = LiveRouter()
            r.sample(.clear,at:0.9,button:false)
            for i in 0...8 { _ = r.receive(Frame(1+Double(i)*0.01,x,from+direction*Double(i)*0.03),config:c,app:app,current:.clear,soundEnabled:true) }
            XCTAssertNotNil(r.preview,"\(edge) from \(from)")
            XCTAssertNotNil(r.receive(Frame(1.09,0,0,count:0),config:c,app:app,current:.clear,soundEnabled:true))
            XCTAssertEqual(r.matched,edge)
        }
        let zones = PhysicalZones(c,app:app)
        XCTAssertEqual(zones.sideLimits(.right),0...1)
        XCTAssertEqual(zones.start(x:0.985,y:0.97),.init(owner:.right,slide:true,tap:.corner))
        // An easy slide also shares a corner with a tap that needs no key.
        let shared = PhysicalZones(setup(key:nil),app:app)
        XCTAssertEqual(shared.start(x:0.985,y:0.97),.init(owner:.right,slide:true,tap:.corner))
        XCTAssertEqual(shared.sideLimits(.left),0...1)
        let turns = PhysicalZones(setup(easy:false,key:nil),app:app)
        XCTAssertEqual(turns.start(x:0.985,y:0.97),.init(owner:.corner,slide:false,tap:.corner))
        XCTAssertEqual(turns.sideLimits(.left),0.12...0.88)
    }

    /// From a corner the slide belongs to the edge it follows, wherever the
    /// finger landed and whatever the corner's own double tap is.
    func testSlidesFromEveryCornerFollowTheirDirection() {
        for key in [Key.option,nil] {
            for (corner,off) in [(false,false),(true,false),(true,true)] {
                var c = setup(key:key)
                for spot in Trigger.corners where corner { c.update(spot,app:"*",action:off ? .off:.mute) }
                for edge in Studio.edges { c.update(edge,app:"*",action:edge.vertical ? .brightness:.volume) }
                for right in [false,true] { for top in [false,true] { for (dx,dy) in [(0.005,0.005),(0.055,0.005),(0.005,0.09),(0.05,0.08),(0.03,0.03)] {
                    for side in [true,false] {
                        for lean in [0.0,0.15] {
                            var r = LiveRouter(), started = 0.0
                            r.sample(.clear,at:0.9,button:false)
                            for i in 0...30 {
                                // 0.8 mm per frame, about 10 cm a second.
                                let go = Double(i)*0.8, up = side ? go:go*lean, over = side ? go*lean:go
                                let x = dx+over/122, y = dy+up/74
                                _ = r.receive(Frame(1+Double(i)*0.008,right ? 1-x:x,top ? 1-y:y),config:c,app:app,current:.clear,soundEnabled:true)
                                if started == 0, r.preview != nil { started = go }
                            }
                            let wanted: Trigger = side ? (right ? .right:.left):(top ? .top:.bottom)
                            let note = "\(wanted) from \(dx) \(dy) right \(right) top \(top) lean \(lean)"
                            XCTAssertNotNil(r.receive(Frame(1.25,0,0,count:0),config:c,app:app,current:.clear,soundEnabled:true),note)
                            XCTAssertEqual(r.matched,wanted,note)
                            XCTAssertTrue((0.1...6.5).contains(started),"\(note) began after \(started) mm")
                        }
                    }
                } } }
            }
        }
    }
    func testCornersCanBeKeptOutOfSlides() {
        var c = setup(key:nil)
        c.excludeCorners = true
        XCTAssertNil(c.error)
        for (corner,point) in points {
            var r = LiveRouter()
            r.sample(.clear,at:0.9,button:false)
            for i in 0...12 { XCTAssertNil(r.receive(Frame(1+Double(i)*0.01,point.0,point.1+(point.1 > 0.5 ? -0.03:0.03)*Double(i)),config:c,app:app,current:.clear,soundEnabled:true)) }
            XCTAssertNil(r.receive(Frame(1.13,0,0,count:0),config:c,app:app,current:.clear,soundEnabled:true),"\(corner)")
            XCTAssertEqual(tap(point,c,keys:.clear),[corner])
        }
    }
    func testASideLimitedToItsLowerPartLeavesTheTopCornerToTheTopEdge() {
        var c = setup(key:nil)
        c.end = 0.25
        c.update(.top,app:"*",action:.brightness)
        for corner in Trigger.corners { c.update(corner,app:"*",action:.off) }
        for sideways in [true,false] {
            var r = LiveRouter()
            r.sample(.clear,at:0.9,button:false)
            for i in 0...12 { let d = Double(i)*0.02; _ = r.receive(Frame(1+Double(i)*0.01,sideways ? 0.99-d:0.99,sideways ? 0.97:0.97-d),config:c,app:app,current:.clear,soundEnabled:true) }
            _ = r.receive(Frame(1.13,0,0,count:0),config:c,app:app,current:.clear,soundEnabled:true)
            XCTAssertEqual(r.matched,sideways ? .top:nil)
        }
    }

    func testMovingOrSlowTapsInACornerDoNothing() {
        let c = setup()
        for (corner,point) in points {
            var r = LiveRouter()
            r.sample(.clear,at:0.9,button:false); r.sample(.one(.option),at:0.95,button:false)
            let inward = point.0 > 0.5 ? -0.05:0.05
            for t in [1.0,1.2] {
                XCTAssertNil(r.receive(Frame(t,point.0,point.1),config:c,app:app,current:.one(.option)))
                XCTAssertNil(r.receive(Frame(t+0.04,point.0+inward,point.1),config:c,app:app,current:.one(.option)))
                XCTAssertNil(r.receive(Frame(t+0.06,0,0,count:0),config:c,app:app,current:.one(.option)),"\(corner)")
            }
        }
    }

    func testOlderFilesLoadWithNewCornersOff() throws {
        let old = Config.personal
        XCTAssertNil(old.error)
        for corner in Trigger.optional {
            XCTAssertNil(old.profiles[0].bindings[corner])
            XCTAssertEqual(old.resolve(corner,app:app).action,.off)
        }
        let data = try JSONEncoder().encode(setup())
        XCTAssertEqual(try JSONDecoder().decode(Config.self,from:data),setup())
    }

    func testSwappingSidesMovesEverythingAndUndoesItself() {
        for easy in [true,false] {
            var c = Config.personal
            c.update(.left,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1.6,inward:true))
            c = c.settingEasy(easy)
            let swapped = c.swappingSides()
            XCTAssertNil(swapped.error)
            XCTAssertEqual(swapped.resolve(.left,app:app).action,.volume)
            XCTAssertEqual(swapped.resolve(.right,app:app).action,.brightness)
            XCTAssertEqual(swapped.tuning(for:.right,app:app).gain,1.6)
            XCTAssertEqual(swapped.swappingSides(),c)
            XCTAssertEqual(swapped.settingEasy(false).tuning(for:.right,app:app),c.settingEasy(false).tuning(for:.left,app:app))
        }
    }

    func testOneSpeedForEveryEdgeKeepsMovements() {
        for easy in [true,false] {
            let c = Config.personal.settingEasy(easy), fast = c.settingSpeed(1.5)
            XCTAssertNil(fast.error)
            XCTAssertEqual(fast.speed(app:app),1.5)
            for edge in Studio.edges {
                var mode = c.tuning(for:edge,app:app); mode.gain = 1.5
                XCTAssertEqual(fast.tuning(for:edge,app:app),mode)
            }
        }
    }
}
