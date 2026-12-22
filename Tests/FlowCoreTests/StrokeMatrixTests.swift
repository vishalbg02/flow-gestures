import XCTest
@testable import FlowCore

/// Synthetic recordings at 125 Hz. No system effects or external app lookups.
final class StrokeMatrixTests: XCTestCase {
    private func path(_ edge:Trigger, positive:Bool, duration:Double) -> [Frame] {
        let n = max(3,Int(duration * 125))
        let x = edge == .left ? 0.035 : 0.965
        let y = edge == .bottom ? 0.035 : 0.965
        return (0...n).map { i in
            let position = 0.5 + (positive ? 0.28 : -0.28) * Double(i) / Double(n)
            return Frame(1+Double(i)*0.008,edge.vertical ? x:position,edge.vertical ? position:y,area:10)
        } + [Frame(1+Double(n+1)*0.008,0,0,count:0)]
    }

    func testDirectionsSpeedsKeysAndAxis() {
        var count = 0
        for edge in Studio.edges {
            for key in Key.allCases {
                for flip in [false,true] {
                    var c = Config(); c.key = key; c.flip = flip
                    c.update(edge,app:"*",action:.brightness)
                    for duration in [0.04,0.08,0.16,0.35,0.85,1.7] {
                        for positive in [false,true] {
                            var router = LiveRouter()
                            router.sample(.clear,at:0,button:false)
                            router.sample(.one(key),at:0.94,button:false)
                            var proposals = 0
                            for frame in path(edge,positive:positive,duration:duration) {
                                guard let hit = router.receive(frame,config:c,app:"*",current:.one(key)) else { continue }
                                proposals += 1
                                XCTAssertEqual(frame.count,0)
                                guard case .brightness(let change) = hit else { XCTFail("Wrong action"); return }
                                XCTAssertEqual(change > 0,positive != (flip && edge.vertical))
                            }
                            XCTAssertEqual(proposals,1)
                            count += 1
                        }
                    }
                }
            }
        }
        XCTAssertEqual(count,480)
    }

    func testInterruptEveryStageIncludingLift() {
        var count = 0
        for edge in Studio.edges {
            let stroke = path(edge,positive:true,duration:0.24)
            for position in stroke.indices {
                // An app switch only interrupts a stroke after the first frame.
                for reason in 0..<(position == 0 ? 4 : 5) {
                    var router = LiveRouter()
                    var c = Config()
                    c.update(edge,app:"*",action:.brightness)
                    router.sample(.clear,at:0,button:false)
                    router.sample(.one(.option),at:0.95,button:false)
                    for (i,frame) in stroke.enumerated() {
                        let disturbed = i == position
                        let f = disturbed && reason == 2 ? Frame(frame.time,frame.x,frame.y,count:2) : frame
                        if disturbed && reason == 3 { router.interrupt() }
                        let key = disturbed && reason == 1 ? Press.clear : .one(.option)
                        let app = disturbed && reason == 4 ? "other.app" : "com.apple.finder"
                        let proposal = router.receive(f,config:c,app:app,current:key,button:disturbed && reason == 0)
                        XCTAssertNil(proposal,"\(edge) \(position) \(reason)")
                    }
                    count += 1
                }
            }
        }
        XCTAssertEqual(count,636)
    }
}
