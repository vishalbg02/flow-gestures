import XCTest
@testable import FlowCore

final class LongApproachTests: XCTestCase {
    // Physical distances modeled on a 122 x 74 mm pad. These are constructed
    // strokes, not observations of how accurately a person can follow the cue.
    private func run(_ edge:Trigger, depth:Double, direction:Double, samples:Int,
                     radius:Double, drift:Double = 0, click:Bool = false) -> LiveRouter {
        let c = Config.personal
        var r = LiveRouter()
        let key:Press = edge.vertical ? .clear : .one(.option)
        let bend = min(depth,14) * radius
        let arc = bend * Double.pi/2
        let distance = depth+20-2*bend+arc
        for i in 0...samples {
            let d = distance * Double(i) / Double(samples)
            let angle = min(Double.pi/2,max(0,(d-depth+bend)/max(0.001,bend)))
            let inward = min(depth-bend,d) + bend*sin(angle)
            let along = bend*(1-cos(angle)) + max(0,d-depth+bend-arc)
            let x = 0.035 + inward/(edge.vertical ? 122:74) + (i == samples ? drift:0)
            let y = 0.50 + direction * along/(edge.vertical ? 74:122)
            let z = edge == .right || edge == .top ? 1-x:x
            let frame = Frame(11+Double(i)*0.008,edge.vertical ? z:y,edge.vertical ? y:z)
            XCTAssertNil(r.receive(frame,config:c,app:"*",current:key,button:click && i == samples/2,soundEnabled:true))
            if along == 0 { XCTAssertNil(r.preview) }
        }
        let effect = r.receive(Frame(11+Double(samples+1)*0.008,0,0,count:0),config:c,app:"*",current:key,soundEnabled:true)
        XCTAssertEqual(effect != nil,r.matched != nil)
        return r
    }

    func testTenToTwentyMillimetersAndRoundedBendsOnEveryEdge() {
        for edge in Studio.edges {
            for direction in [-1.0,1.0] {
                for depth in [10.0,12.5,15,17.5,20] {
                    for radius in [0.0,0.25,0.5,0.75] {
                        for samples in [10,14,20,32,80] {
                            let result = run(edge,depth:depth,direction:direction,samples:samples,radius:radius)
                            XCTAssertEqual(result.matched,edge,"\(edge), \(depth), \(radius), \(samples)")
                            XCTAssertTrue(result.travel * direction > 0)
                        }
                    }
                }
            }
        }
    }

    func testExtendedReachDoesNotAllowDriftClicksOrUnboundedDepth() {
        for edge in Studio.edges {
            for direction in [-1.0,1.0] {
                XCTAssertNil(run(edge,depth:25,direction:direction,samples:32,radius:0).matched)
                XCTAssertNil(run(edge,depth:20,direction:direction,samples:32,radius:0.5,drift:edge.vertical ? -0.06:-0.12).matched)
                XCTAssertNil(run(edge,depth:20,direction:direction,samples:32,radius:0.5,click:true).matched)
            }
        }
    }
}
