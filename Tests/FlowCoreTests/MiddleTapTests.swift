import XCTest
@testable import FlowCore

final class MiddleTapTests: XCTestCase {
    private let app = "com.apple.finder"
    private let points: [Trigger:(Double,Double)] = [.topMiddle:(0.5,0.96),.leftMiddle:(0.03,0.5),.rightMiddle:(0.97,0.5),.center:(0.5,0.5)]

    private func setup(easy: Bool, key: Key = .option) -> Config {
        var c = Config.personal.settingEasy(easy)
        for tap in points.keys { c.update(tap,app:"*",action:.spotlight,tuning:Tuning(key:key,fresh:false,gain:1)) }
        return c
    }
    private func tap(_ p: (Double,Double), _ c: Config, keys: Press, drift: Double = 0, button: Bool = false) -> [Trigger] {
        var r = LiveRouter(), hits = [Trigger]()
        r.sample(.clear,at:0.9,button:false); r.sample(keys,at:0.95,button:false)
        for t in [1.0,1.2] {
            for f in [Frame(t,p.0,p.1),Frame(t+0.04,p.0+(p.0 > 0.6 ? -drift:drift),p.1),Frame(t+0.06,0,0,count:0)] {
                if r.receive(f,config:c,app:app,current:keys,button:button && f.count > 0) != nil, let hit = r.matched { hits.append(hit) }
            }
        }
        return hits
    }
    private func slide(_ edge: Trigger, _ c: Config, keys: Press, inward: Bool) -> Trigger? {
        var r = LiveRouter(), path = [(Double,Double)]()
        r.sample(.clear,at:0.9,button:false); r.sample(keys,at:0.95,button:false)
        if inward { for i in 0..<9 { path.append((Double(i)*0.02,0)) } }
        for i in 0...10 { path.append((inward ? 0.17:0,Double(i)*0.022)) }
        for (i,p) in path.enumerated() {
            let deep = 0.03+p.0, along = 0.45+p.1
            let f = switch edge {
            case .left: Frame(1+Double(i)*0.012,deep,along)
            case .right: Frame(1+Double(i)*0.012,1-deep,along)
            case .top: Frame(1+Double(i)*0.012,along,1-deep)
            default: Frame(1+Double(i)*0.012,along,deep)
            }
            _ = r.receive(f,config:c,app:app,current:keys,soundEnabled:true)
        }
        return r.receive(Frame(1+Double(path.count)*0.012,0,0,count:0),config:c,app:app,current:keys,soundEnabled:true) == nil ? nil:r.matched
    }

    func testEveryMiddleHasItsOwnDoubleTap() {
        for easy in [true,false] { for key in [Key.option,.shift] {
            let c = setup(easy:easy,key:key)
            XCTAssertNil(c.error)
            for (trigger,p) in points {
                XCTAssertEqual(tap(p,c,keys:.one(key)),[trigger],"\(trigger) \(easy) \(key)")
                for keys in [Press.clear,.one(.command)] { XCTAssertEqual(tap(p,c,keys:keys),[],"\(trigger) \(easy) \(keys)") }
                XCTAssertEqual(tap(p,c,keys:.one(key),drift:0.05),[],"moving \(trigger)")
                XCTAssertEqual(tap(p,c,keys:.one(key),button:true),[],"click \(trigger)")
            }
        } }
    }

    func testSlidesKeepWorkingAroundTheMiddleTaps() {
        for edge in Studio.edges {
            XCTAssertEqual(slide(edge,setup(easy:true),keys:.clear,inward:false),edge,"easy \(edge)")
            // Precise top and bottom turns and the taps hold the same key.
            let keys: Press = edge.vertical ? .clear:.one(.option)
            XCTAssertEqual(slide(edge,setup(easy:false),keys:keys,inward:true),edge,"precise \(edge)")
        }
        // The tap's key alone never turns into a side slide.
        for edge in [Trigger.left,.right] { for easy in [true,false] {
            XCTAssertNil(slide(edge,setup(easy:easy),keys:.one(.option),inward:!easy),"\(edge) \(easy)")
        } }
    }

    func testMiddlesAlwaysNeedAKeyAndStayOffInOlderFiles() {
        var c = setup(easy:true)
        for (trigger,p) in points {
            c.update(trigger,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
            XCTAssertEqual(c.tuning(for:trigger,app:app).key,.option)
            XCTAssertEqual(tap(p,c,keys:.clear),[])
            XCTAssertEqual(Config.personal.resolve(trigger,app:app).action,.off)
            XCTAssertEqual(tap(p,.personal,keys:.one(.option)),[])
        }
        // Side segments limit slides only.
        var short = setup(easy:true); short.end = 0.25
        XCTAssertEqual(tap(points[.leftMiddle]!,short,keys:.one(.option)),[.leftMiddle])
        XCTAssertNil(slide(.left,short,keys:.clear,inward:false))
    }

    func testSuggestionsFillOnlyEmptySpots() throws {
        var c = Config.personal.settingEasy(true)
        c.update(.topLeft,app:"*",action:.lock)
        let full = c.suggestingTaps()
        XCTAssertNil(full.error)
        XCTAssertEqual(full.resolve(.topLeft,app:app).action,.lock)
        XCTAssertEqual(full.resolve(.corner,app:app).action,.mute)
        for tap in Studio.allTaps { XCTAssertNotEqual(full.resolve(tap,app:app).action,.off,"\(tap)") }
        XCTAssertEqual(full.suggestingTaps(),full)
        XCTAssertEqual(try JSONDecoder().decode(Config.self,from:JSONEncoder().encode(full)),full)
        for edge in Studio.edges { XCTAssertEqual(full.resolve(edge,app:app),c.resolve(edge,app:app)) }
    }
}
