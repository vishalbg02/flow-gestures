import XCTest
@testable import FlowCore

final class HeldOptionTests: XCTestCase {
    private func turn(_ time: Double, top: Bool = false) -> [Frame] {
        let y = top ? 0.87 : 0.13
        return [Frame(time,0.5,top ? 0.96 : 0.04), Frame(time+0.03,0.5,y),
                Frame(time+0.06,0.72,y), Frame(time+0.09,0,0,count:0)]
    }

    private func pair(_ time: Double, x: Double = 0.5, y: Double = 0.04,
                      first: Double = 0.05, second: Double = 0.05) -> [Frame] {
        [Frame(time,x,y), Frame(time+first,0,0,count:0),
         Frame(time+0.2,x,y), Frame(time+0.2+second,0,0,count:0)]
    }

    private func run(_ frames: [Frame], config: Config = .personal,
                     key: Press = .one(.option), pressedAt: Double? = nil,
                     change: (Int,Press)? = nil, click: Int? = nil) -> [LiveEffect] {
        var router = LiveRouter()
        if let pressedAt {
            router.sample(.clear,at:pressedAt-0.01,button:false)
            router.sample(key,at:pressedAt,button:false)
        }
        return frames.enumerated().compactMap { index, frame in
            let current = change?.0 == index ? change?.1 ?? key : key
            let effect = router.receive(frame,config:config,app:"*",current:current,
                                        button:index == click,soundEnabled:true)
            if effect != nil { XCTAssertEqual(frame.count,0) }
            return effect
        }
    }

    func testRepeatTurnsAndTapsWithoutRepressingOption() {
        func sequence(_ t: Double) -> [Frame] {
            turn(t,top:true) + turn(t+1) + pair(t+2,x:0.97,y:0.96) + pair(t+3)
        }
        let expected: [LiveEffect] = [.tools(Config.personal.resolve(.top,app:"*")),
                                      .media(.next), .mute, .media(.toggle)]
        // No key-down history means the helper started while Option was down.
        XCTAssertEqual(run(sequence(61) + sequence(71)),expected + expected)
        XCTAssertEqual(run(sequence(61),pressedAt:1),expected)
    }

    func testSavedTimedOptionRulesAllowRepeatedTurnsAfterLongHolds() throws {
        // Bypass update to reproduce a profile written by a previous version.
        var legacy = Config.factory
        for edge in [Trigger.top,.bottom] {
            legacy.profiles[0].tuning?[edge] = Tuning(key:.option,fresh:true,gain:1,inward:true)
        }
        let saved = try JSONDecoder().decode(Config.self,from:JSONEncoder().encode(legacy))
        let sequence = turn(11,top:true) + turn(12) + turn(61,top:true) + turn(62) + pair(63)
        let tools = LiveEffect.tools(saved.resolve(.top,app:"*"))
        let expected: [LiveEffect] = [tools,.media(.next),tools,.media(.next),.media(.toggle)]
        XCTAssertEqual(run(sequence,config:saved,pressedAt:1),expected)
        XCTAssertEqual(run(sequence,config:saved),expected)
        for top in [true,false] {
            let path = turn(11,top:top)
            for wrong in [Press.clear,.one(.shift),.mixed] {
                XCTAssertTrue(run(path,config:saved,key:wrong,pressedAt:1).isEmpty)
                XCTAssertEqual(run(path + turn(22,top:top),config:saved,pressedAt:1,change:(1,wrong)),
                               [top ? tools : .media(.next)])
            }
        }
    }

    func testSelectingAnOldTurnAgainDoesNotCreateAPhantomEdit() {
        var saved = Config.factory
        let app = saved.profiles[1].id
        let old = Tuning(key:.option,fresh:true,gain:1,inward:true)
        saved.profiles[0].tuning?[.top] = old
        saved.profiles[1].tuning = [.bottom:old]
        let copy = saved
        let held = Tuning(key:.option,fresh:false,gain:1,inward:true)
        XCTAssertEqual(saved.tuning(for:.top,app:app),held)
        XCTAssertEqual(saved.tuning(for:.bottom,app:app),held)
        saved.update(.top,app:"*",tuning:held)
        saved.update(.bottom,app:app,tuning:held)
        XCTAssertEqual(saved,copy)
        saved.update(.top,app:app,tuning:held)
        XCTAssertEqual(saved.profiles[1].tuning?[.top],held)
        saved.update(.bottom,app:app,action:.off,tuning:held)
        XCTAssertEqual(saved.resolve(.bottom,app:app).action,.off)
    }

    func testSavedCenterTurnAndTimedRulesForOtherKeys() throws {
        var legacy = Config.factory
        let timed = Tuning(key:.option,fresh:true,gain:1,inward:true)
        legacy.profiles[0].tuning?[.bottom] = .bottomCenter(from:timed)
        legacy.profiles[0].tuning?[.top] = Tuning(key:.control,fresh:true,gain:1,inward:true)
        legacy.profiles[0].tuning?[.left] = Tuning(key:.option,fresh:true,gain:1)
        let saved = try JSONDecoder().decode(Config.self,from:JSONEncoder().encode(legacy))
        XCTAssertFalse(saved.tuning(for:.bottom,app:"*").tapMode.fresh)
        XCTAssertEqual(run(pair(11),config:saved,pressedAt:1),[.media(.toggle)])
        XCTAssertTrue(run(pair(11,x:0.19),config:saved,pressedAt:1).isEmpty)
        XCTAssertTrue(saved.tuning(for:.left,app:"*").fresh)
        XCTAssertTrue(saved.tuning(for:.top,app:"*").fresh)
        XCTAssertTrue(run(turn(11,top:true),config:saved,key:.one(.control),pressedAt:1).isEmpty)
        XCTAssertEqual(run(turn(11,top:true),config:saved,key:.one(.control),pressedAt:10.95),
                       [.tools(saved.resolve(.top,app:"*"))])
    }

    func testHeldOptionStillRequiresAStableKeyAndDeliberateMovement() {
        for path in [turn(1),turn(1,top:true),pair(1),pair(1,x:0.97,y:0.96)] {
            for key in [Press.clear,.one(.control),.mixed,.precision] {
                XCTAssertTrue(run(path,key:key).isEmpty)
            }
            XCTAssertTrue(run(path,change:(0,.clear)).isEmpty)
            XCTAssertTrue(run(path,change:(2,.one(.shift))).isEmpty)
            XCTAssertTrue(run(path,change:(3,.clear)).isEmpty)
            XCTAssertTrue(run(path,click:1).isEmpty)
        }
        for y in [0.04,0.96] {
            XCTAssertTrue(run([Frame(1,0.5,y),Frame(1.04,0.72,y),Frame(1.08,0,0,count:0)]).isEmpty)
        }
        var extra = turn(1)
        extra.insert(Frame(1.05,0.5,0.13,count:2),at:2)
        XCTAssertTrue(run(extra).isEmpty)
    }

    func testContactChatterAndOuterBottomTapsDoNotControlPlayback() {
        for x in [0.15,0.84] { XCTAssertTrue(run(pair(1,x:x)).isEmpty) }
        for (x,y) in [(0.5,0.04),(0.97,0.96)] {
            XCTAssertTrue(run(pair(1,x:x,y:y,first:0.008)).isEmpty)
            XCTAssertTrue(run(pair(1,x:x,y:y,second:0.008)).isEmpty)
        }
        XCTAssertEqual(run(pair(1,first:0.02,second:0.02)),[.media(.toggle)])
    }

    func testCenterModeRetainsItsTapPolicyAcrossStorage() throws {
        for source in [Config.personal,Config.factory] {
            var config = source
            let mode = source.tuning(for:.bottom,app:"*")
            XCTAssertEqual(run(turn(1),config:source,pressedAt:0),mode.fresh ? [] : [.media(.next)])
            XCTAssertEqual(run(turn(1),config:source,pressedAt:0.95),[.media(.next)])
            config.update(.bottom,app:"*",tuning:.bottomCenter(from:mode))
            let saved = try JSONDecoder().decode(Config.self,from:JSONEncoder().encode(config))
            XCTAssertNil(saved.error)
            XCTAssertEqual(saved.tuning(for:.bottom,app:"*").tapMode.fresh,mode.fresh)
            XCTAssertEqual(run(pair(1),config:saved,pressedAt:0),mode.fresh ? [] : [.media(.toggle)])
            XCTAssertEqual(run(pair(1),config:saved,pressedAt:0.95),[.media(.toggle)])
            XCTAssertEqual(run(turn(1),config:saved,key:.clear),[.media(.next)])
            XCTAssertTrue(run(turn(1),config:saved).isEmpty)
        }
    }
}
