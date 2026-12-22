import XCTest
@testable import FlowCore

final class BendRecoveryTests: XCTestCase {
    private enum Fault: CaseIterable { case replacement, gap, focus, click, key, pin }

    func testInterruptedBendCannotResumeBeforeLiftAndTheNextStrokeRecovers() {
        // At index 4 the bend is borderline. Index 5 would confirm it,
        // and index 6 is the first sample after confirmation.
        let points: [(Double,Double)] = [
            (0,0),(0.01848,0.00172),(0.04156,0.01023),(0.05359,0.02181),
            (0.07347,0.04115),(0.08307,0.06146),(0.09308,0.09058),(0.10084,0.21897)
        ]
        for edge in [Trigger.left,.right] {
            var config = Config()
            config.update(edge,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
            for direction in [-1.0,1.0] {
                for index in 4...6 {
                    for fault in Fault.allCases {
                        var router = LiveRouter()
                        var time = 0.0
                        for retry in [false,true] {
                            for (i,p) in points.enumerated() {
                                let interrupt = !retry && i == index
                                time += interrupt && fault == .gap ? 0.15 : 0.008
                                let x = edge == .right ? 0.96-p.0 : 0.04+p.0
                                let f = Frame(time,x,0.5+direction*p.1,id:interrupt && fault == .replacement ? 2 : 1)
                                let effect = router.receive(f,config:config,
                                    app:interrupt && fault == .focus ? "example.other" : "example.first",
                                    pinned:interrupt && fault == .pin ? "*" : nil,
                                    current:interrupt && fault == .key ? .one(.shift) : .clear,
                                    button:interrupt && fault == .click,soundEnabled:true)
                                XCTAssertNil(effect)
                                if !retry && i >= index {
                                    XCTAssertTrue(router.cancelled)
                                    XCTAssertNil(router.preview)
                                } else if i == 4 {
                                    XCTAssertFalse(router.turnReady)
                                } else if i == 5 {
                                    XCTAssertTrue(router.turnReady)
                                }
                            }
                            time += 0.008
                            let lift = Frame(time,0,0,count:0)
                            let result = router.receive(lift,config:config,app:"example.first",current:.clear,soundEnabled:true)
                            XCTAssertEqual(result != nil,retry)
                            XCTAssertEqual(router.matched,retry ? edge : nil)
                            if retry { XCTAssertGreaterThan(router.travel*direction,0) }
                            XCTAssertNil(router.receive(lift,config:config,app:"example.first",current:.clear,soundEnabled:true))
                        }
                    }
                }
            }
        }
    }
}
