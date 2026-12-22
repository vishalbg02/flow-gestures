import XCTest
@testable import FlowCore

final class PracticeTests: XCTestCase {
    func testGuidedComparisonUsesSameContact() {
        var guide = PracticeRound()
        for i in 0..<6 {
            var detector = Recognizer()
            var key = Activation()
            let now = Double(i*2+1)
            key.sample(clear:true,selected:false,time:now-1)
            key.sample(clear:false,selected:true,time:now-(guide.needsFresh ? 0.2:0.75))
            for j in 0...5 {
                let t = now+Double(j)*0.04
                let frame = Frame(t,0.94,0.5+Double(j)*(guide.up ? 0.04 : -0.04))
                let hit = detector.receive(frame,config:Config(),held:key.held,recent:key.recent(t))
                guide.observe(frame,held:key.held,recent:key.recent(t),button:false,detection:hit)
            }
            XCTAssertTrue(guide.finish())
        }
        XCTAssertTrue(guide.complete)
        XCTAssertEqual(guide.scores.filter { $0.isSlide && $0.recent }.count,2)
        XCTAssertEqual(guide.scores.filter { !$0.isSlide && $0.normal }.count,4)
        XCTAssertEqual(guide.scores.filter { !$0.isSlide && $0.recent }.count,2)
        XCTAssertFalse(guide.finish())
    }
    func testRetryAndDirection() {
        var g = PracticeRound()
        g.observe(Frame(0,0.5,0.4),held:true,recent:true,button:false,detection:nil)
        XCTAssertFalse(g.finish())
        XCTAssertEqual(g.retries,1)
        XCTAssertTrue(g.scores.isEmpty)
        g.observe(Frame(1,0.95,0.4),held:true,recent:true,button:false,detection:nil)
        g.observe(Frame(1.02,0.95,0.3),held:true,recent:true,button:false,detection:Detection(trigger:.right,delta:-0.1,fresh:true,first:true))
        g.observe(Frame(1.04,0.95,0.6),held:true,recent:true,button:false,detection:nil)
        XCTAssertTrue(g.finish())
        XCTAssertFalse(g.scores[0].normal)
        XCTAssertEqual(g.scores[0].detected,"down")
    }
}
