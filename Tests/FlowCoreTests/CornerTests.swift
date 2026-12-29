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
        // A tap without a key keeps its corner to itself.
        let reserved = PhysicalZones(setup(key:nil),app:app)
        XCTAssertEqual(reserved.start(x:0.985,y:0.97),.init(owner:.corner,slide:false,tap:.corner))
        XCTAssertEqual(reserved.sideLimits(.left),0.12...0.88)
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
