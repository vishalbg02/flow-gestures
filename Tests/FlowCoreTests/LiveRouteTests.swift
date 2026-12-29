import XCTest
@testable import FlowCore

final class LiveRouteTests: XCTestCase {
    private let key = Press.one(.option)
    private let finder = "com.apple.finder"
    private let safari = "com.apple.Safari"
    private let music = "com.apple.Music"
    private let bottom = [Frame(1,0.43,0.05),Frame(1.04,0.54,0.05),Frame(1.08,0.64,0.05),Frame(1.12,0,0,count:0)]
    private let right = [Frame(1,0.94,0.40),Frame(1.04,0.94,0.61),Frame(1.08,0,0,count:0)]
    private let left = [Frame(1,0.04,0.40),Frame(1.04,0.04,0.61),Frame(1.08,0,0,count:0)]
    private func run(_ frames: [Frame], _ config: Config = Config(), app: String = "com.apple.finder",
                     pin: String? = nil, press: Press = .one(.option), since: Double = 0.95) -> [LiveEffect] {
        var r = LiveRouter()
        r.sample(.clear,at:0,button:false)
        r.sample(press,at:since,button:false)
        return frames.compactMap { frame in
            let effect = r.receive(frame,config:config,app:app,pinned:pin,current:press)
            if frame.count != 0 { XCTAssertNil(effect) }
            return effect
        }
    }
    func testOneSwipeOneCommand() {
        XCTAssertEqual(run(bottom),[.media(.next)])
        var c = Config(); c.reverse = true
        XCTAssertEqual(run(bottom,c),[.media(.previous)])
        XCTAssertEqual(run([bottom[0],Frame(1.04,0.52,0.05),Frame(1.08,0,0,count:0)]),[])
        XCTAssertEqual(run([bottom[0],Frame(1.04,0.21,0.05),bottom[3]]),[.media(.previous)])
    }
    func testApplicationRoutingAndExplicitTarget() {
        XCTAssertEqual(run(right),[]) // No volume dispatch.
        XCTAssertEqual(run(right,app:music),[.media(.next)])
        let match = Config().resolve(.right,app:safari)
        XCTAssertEqual(run(right,app:safari),[.tools(match)])
        XCTAssertEqual(match.tools.map(\.title),["Notes","Calculator"])
        XCTAssertEqual(run(right,pin:safari),[.tools(Config().resolve(.right,app:finder,pinned:safari))])
        var c = Config()
        c.profiles[3].excluded = true
        XCTAssertEqual(run(right,c,pin:music),[])
        XCTAssertEqual(run(left,c),[])
        c.update(.left,app:music,action:.off)
        XCTAssertEqual(run(left,c,app:music),[])
    }
    func testTuningFollowsProfileAndInwardTurn() {
        var config = Config()
        config.update(.left,app:music,tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        XCTAssertEqual(run(left,config,app:music,press:.clear),[])
        let turn = Movement.turn.frames(edge:.left,up:false,config:config) + [Frame(0.84,0,0,count:0)]
        XCTAssertEqual(run(turn,config,app:music,press:.clear).count,1)
        XCTAssertEqual(run(turn,config,app:finder,press:.clear),[])
        XCTAssertEqual(run(turn,config,app:finder,pin:music,press:.clear).count,1)
    }
    func testTriggerOnSecondTapOnly() {
        let first = [Frame(1,0.55,0.05), Frame(1.04,0,0,count:0)]
        let second = [Frame(1.22,0.56,0.05), Frame(1.25,0,0,count:0)]
        XCTAssertEqual(run(first),[])
        XCTAssertEqual(run(first + second),[.media(.toggle)])
        XCTAssertEqual(run(first + [Frame(1.22,0.88,0.05),second[1]]),[])
        XCTAssertEqual(run(first + [Frame(1.6,0.55,0.05),Frame(1.64,0,0,count:0)]),[])
    }
    func testReleaseAndInputGuards() {
        XCTAssertEqual(run(left,press:.clear),[])
        XCTAssertEqual(run(left,press:.mixed),[])
        XCTAssertEqual(run(left,since:0.12),[])
        for i in 0..<7 {
            var r = LiveRouter()
            r.sample(.clear,at:0,button:false)
            XCTAssertNil(r.receive(left[0],config:Config(),app:finder,current:key))
            XCTAssertNil(r.receive(left[1],config:Config(),app:finder,current:key))
            XCTAssertNotNil(r.preview)
            switch i {
            case 0: r.sample(.clear,at:1.05,button:false)
            case 1: r.sample(key,at:1.05,button:true)
            case 2: r.interrupt()
            case 3: _ = r.receive(Frame(1.05,0,0,count:2),config:Config(),app:finder,current:key)
            case 4: _ = r.receive(Frame(1.05,0.05,0.63,id:8),config:Config(),app:finder,current:key)
            default: break
            }
            let lift = i == 5 ? Frame(1.4,0,0,count:0) : left[2]
            XCTAssertNil(r.receive(lift,config:Config(),app:i == 6 ? safari:finder,current:key))
        }
    }
    func testBrightnessTargetsAreRelativeAndBounded() throws {
        let effects = run(left)
        guard case let .brightness(value)? = effects.first else { XCTFail("Expected brightness"); return }
        XCTAssertEqual(value,0.28,accuracy:0.0001)
        XCTAssertEqual(LiveRoute.level(base:0.30,change:value,precise:false),0.55,accuracy:0.0001)
        XCTAssertEqual(LiveRoute.level(base:0.30,change:value,precise:true),0.58125,accuracy:0.0001)
        XCTAssertEqual(LiveRoute.level(base:0.9,change:value,precise:true),1)
        XCTAssertEqual(LiveRoute.level(base:0.11,change:-value,precise:true),0.05)
    }
    func testLiveLevelStartsSmallThenMeetsTheFinger() {
        for gain in [0.5,1,2] {
            var c = Config()
            c.update(.left,app:"*",action:.brightness,tuning:Tuning(key:.option,fresh:true,gain:gain))
            let route = LiveRoute(.left,config:c,app:"*",pinned:nil)
            var last = 0.0
            for step in 0...1000 {
                let travel = Double(step)/1000, change = LiveRoute.scaledChange(travel,gain:gain)
                let eased = route.eased(change)
                XCTAssertGreaterThanOrEqual(eased,last)
                XCTAssertLessThanOrEqual(eased,change + 1e-12)
                XCTAssertLessThan(eased-last,0.006)
                XCTAssertEqual(route.eased(-change),-eased,accuracy:1e-12)
                if travel <= 0.12 { XCTAssertLessThanOrEqual(eased,0.01 + 1e-12) }
                if travel >= 0.33 { XCTAssertEqual(eased,change,accuracy:1e-12) }
                last = eased
            }
            XCTAssertEqual(route.eased(0),0)
        }
    }
    func testBothKeysHalveLiveMovement() {
        for chord in [true,false] {
            var c = Config()
            c.precisionChord = true
            c.update(.left,app:"*",action:.brightness,tuning:Tuning(key:.option,fresh:false,gain:1))
            let keys: Press = chord ? .precision:.one(.option)
            var r = LiveRouter()
            r.sample(.clear,at:0.9,button:false); r.sample(keys,at:0.95,button:false)
            _ = r.receive(Frame(1,0.05,0.35),config:c,app:finder,current:keys)
            _ = r.receive(Frame(1.04,0.05,0.75),config:c,app:finder,current:keys)
            XCTAssertNotNil(r.preview)
            XCTAssertEqual(r.slow,chord)
            XCTAssertEqual(r.eased(0.4),chord ? 0.2:0.4,accuracy:1e-12)
        }
    }
    func testOffMeansOff() {
        var c = Config()
        for action in [Action.keys,.shortcut,.volume,.off] {
            c.update(.left,app:"*",action:action)
            XCTAssertTrue(run(left,c).isEmpty)
        }
        let taps = [Frame(1,0.95,0.95),Frame(1.03,0,0,count:0),Frame(1.15,0.95,0.95),Frame(1.20,0,0,count:0)]
        XCTAssertTrue(run(taps).isEmpty)
    }
}
