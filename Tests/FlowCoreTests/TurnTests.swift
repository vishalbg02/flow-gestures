import XCTest
@testable import FlowCore

final class TurnTests: XCTestCase {
    private let c = Config()
    private let mode = Tuning(key:nil,fresh:false,gain:1.25,inward:true)

    func testIdenticalPathsComparedOnBothSides() {
        for edge in [Trigger.left,.right] {
            for up in [true,false] {
                for path in Movement.allCases {
                    let frames = path.frames(edge:edge,up:up,config:c)
                    let turn = Movement.match(frames,edge:edge,config:c,turn:true)
                    let baseline = Movement.match(frames,edge:edge,config:c,turn:false)
                    XCTAssertEqual(turn != nil,path == .turn)
                    XCTAssertEqual(baseline != nil,path != .turn)
                    if let hit = turn { XCTAssertEqual(hit.delta > 0, up) }
                }
            }
        }
    }

    func testAnchorAndReversalOnlyOneStart() {
        var config = c
        config.flip = true
        var r = Recognizer()
        let frames = [Frame(0,0.94,0.43),Frame(0.03,0.88,0.45),Frame(0.06,0.88,0.49),
                      Frame(0.09,0.88,0.57),Frame(0.12,0.88,0.37)]
        let hits = frames.compactMap { r.receive($0,config:config,held:true,recent:false,turn:true) }
        XCTAssertEqual(hits.map(\.first),[true,false])
        XCTAssertEqual(hits.first?.delta ?? 0,-0.12,accuracy:0.0001)
        XCTAssertEqual(hits.last?.delta ?? 0,0.08,accuracy:0.0001)
    }

    func testRejectionsStayBlockedUntilLift() {
        for (fault,button,held) in [(Frame(0.04,0.94,0.56),false,true),
                                  (Frame(0.04,0.98,0.5),false,true),
                                  (Frame(0.04,0.88,0.5,count:2),false,true),
                                  (Frame(0.04,0.88,0.5,id:8),false,true),
                                  (Frame(0.04,0.88,0.5),true,true),
                                  (Frame(0.04,0.88,0.5),false,false),
                                  (Frame(0.18,0.88,0.5),false,true)] {
            var r = Recognizer()
            func sample(_ f: Frame) -> Detection? {
                r.receive(f,config:c,held:true,recent:false,turn:true)
            }
            XCTAssertNil(sample(Frame(0,0.94,0.5)))
            XCTAssertNil(r.receive(fault,config:c,held:held,recent:false,button:button,turn:true))
            XCTAssertNil(sample(Frame(fault.time+0.02,0.88,0.5)))
            XCTAssertNil(sample(Frame(fault.time+0.04,0.88,0.6)))
            XCTAssertNil(sample(Frame(0.26,0,0,count:0)))
            XCTAssertNil(sample(Frame(0.3,0.94,0.5)))
            XCTAssertNil(sample(Frame(0.34,0.88,0.5)))
            XCTAssertNotNil(sample(Frame(0.38,0.88,0.6)))
        }
    }

    func testStartingZoneAndDrift() {
        var restricted = c
        restricted.start = 0.25; restricted.end = 0.75
        for start in [Frame(0,0.6,0.5), Frame(0,0.95,0.92),Frame(0,0.95,0.18)] {
            XCTAssertNil(Movement.match([start, Frame(0.03,start.x-0.08,start.y), Frame(0.06,start.x-0.08,start.y-0.12)],edge:.right,config:restricted,turn:true))
        }
        let drift = [Frame(0,0.96,0.5),Frame(0.04,0.9,0.5),Frame(0.08,0.8,0.62),Frame(0.12,0.9,0.73)]
        XCTAssertNil(Movement.match(drift,edge:.right,config:c,turn:true))
    }

    func testLegacyAndOptInProfiles() throws {
        var value = c
        value.update(.left,app:"*",tuning:Tuning(key:.option,fresh:true,gain:1))
        let legacy = try JSONEncoder().encode(value)
        XCTAssertFalse(String(decoding:legacy,as:UTF8.self).contains("inward"))
        var decoded = try JSONDecoder().decode(Config.self,from:legacy)
        XCTAssertFalse(decoded.tuning(for:.left,app:"*").usesTurn)
        decoded.update(.right,app:"com.apple.Safari",tuning:mode)
        XCTAssertNil(decoded.error)
        XCTAssertFalse(decoded.tuning(for:.right,app:"*").usesTurn)
        XCTAssertEqual(decoded.resolve(.right,app:"com.apple.Safari").action,.tools)
        let restored = try JSONDecoder().decode(Config.self,from:JSONEncoder().encode(decoded))
        XCTAssertEqual(restored.tuning(for:.right,app:"com.apple.Safari"),mode)
        decoded.update(.right,app:"com.apple.Safari",inherit:true)
        XCTAssertFalse(decoded.tuning(for:.right,app:"com.apple.Safari").usesTurn)
        decoded.update(.bottom,app:"*",tuning:mode)
        XCTAssertNotNil(decoded.error)
    }
}
