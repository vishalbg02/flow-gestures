import XCTest
@testable import FlowCore

final class LiftIdentityTests:XCTestCase {
    private let down = Frame(1,0.04,0.40,id:9)
    private let move = Frame(1.04,0.04,0.65,id:9)

    func testOnlyAConsistentOrAnonymousLiftCanCommitThePreview() throws {
        for (payload,valid) in [("0 0 0",true),("1 9 5",true),("1 9 6",true),("1 10 5",false),("1 10 7",false)] {
            let lift = try XCTUnwrap(Frame(line:"F 3 1.08 \(payload) 0 0 0"))
            var router = LiveRouter()
            let c = Config()
            router.sample(.clear,at:0,button:false)
            let key = Press.one(.option)
            for frame in [down,move] { XCTAssertNil(router.receive(frame,config:c,app:"*",current:key)) }
            XCTAssertNotNil(router.preview)
            let effect = router.receive(lift,config:c,app:"*",current:key)
            XCTAssertEqual(effect != nil,valid,payload)
            XCTAssertNil(router.preview)
            XCTAssertNil(router.receive(Frame(1.09,0,0,count:0),config:c,app:"*",current:key))
            router.sample(.clear,at:1.15,button:false)
            for f in [Frame(1.3,0.04,0.40,id:11),Frame(1.34,0.04,0.65,id:11)] {
                XCTAssertNil(router.receive(f,config:c,app:"*",current:key))
            }
            XCTAssertNotNil(router.receive(Frame(1.38,0,0,count:0),config:c,app:"*",current:key))
        }
    }

    func testWrongFingerCannotCompleteOrArmATapPair() throws {
        for wrong in [0,1,2] {
            var detector = Recognizer()
            var hits = [Int]()
            for index in 0..<5 {
                let t = 1 + Double(index)*0.16
                let id = 20+index
                let up = try XCTUnwrap(Frame(line:"F 2 \(t+0.04) 1 \(wrong == index ? 45 : id) 5 0.55 0.05 0"))
                let tap = Frame(t,0.55,0.05,id:id)
                for frame in [tap,up] {
                    if detector.receive(frame,config:Config(),held:true,recent:true) != nil { hits.append(index) }
                }
            }
            XCTAssertEqual(hits,wrong == 0 ? [2,4] : wrong == 1 ? [3] : [1,4])
        }
    }
}
