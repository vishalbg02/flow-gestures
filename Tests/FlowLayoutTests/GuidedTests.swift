#if DEBUG
import XCTest
import FlowCore
@testable import Flow

final class GuidedTests: XCTestCase {
    func testExamplesNeverCaptureOrScore() async {
        await MainActor.run {
            let session = Session()
            session.start(config: Config(), app: "*", guided: true, examplesOnly: true)
            XCTAssertFalse(session.capturing)
            session.answerExample(.dismissed)
            XCTAssertEqual(session.intro, .slide)
            session.answerExample(.confirmed)
            session.answerExample(.confirmed)
            XCTAssertEqual(session.intro, .point)
            XCTAssertFalse(session.capturing)
            session.answerExample(.dismissed)
            XCTAssertFalse(session.running)
            XCTAssertFalse(session.capturing)
            XCTAssertTrue(session.scores.isEmpty)
            XCTAssertTrue(session.report.isEmpty)
        }
    }

    func testGuideAcrossSixLongReadingBreaks() async throws {
        try await MainActor.run {
            let session = Session()
            session.startGuideFixture()
            session.answerExample(.confirmed)
            session.answerExample(.dismissed)
            for (index,task) in Session.tasks.enumerated() {
                let t = Double(index + 1) * 405
                let sign = index.isMultiple(of:2) ? 1.0 : -1.0
                let fresh = task != "Point with key held"
                session.fixtureStroke([Frame(t,0.94,0.5),Frame(t+0.04,0.94,0.5+sign*0.09),
                                       Frame(t+0.08,0.94,0.5+sign*0.23), Frame(t+0.1,0,0,count:0)],fresh:fresh)
                if fresh {
                    XCTAssertEqual(session.scores.count,index)
                    XCTAssertNotNil(session.pendingDirection)
                    guard session.pendingDirection != nil else { return }
                    session.fixtureChoice(task == "Slide" ? .confirmed : .dismissed,at:t+401)
                }
                XCTAssertNil(session.pendingDirection)
                XCTAssertEqual(session.scores.count,index+1)
            }
            let report = try XCTUnwrap(session.fixtureReport)
            XCTAssertEqual(report.scores.filter(\.matched).count,4)
            XCTAssertEqual(report.scores.filter { $0.opened && !$0.contact.isSlide }.count,2)
            XCTAssertEqual(report.scores.filter { ($0.responseMS ?? 0) > 400000 }.count,6)
            XCTAssertFalse(session.running)
            XCTAssertTrue(session.report.isEmpty)
        }
    }

    func testStopClearsPendingDecision() async {
        await MainActor.run {
            let session = Session()
            session.startGuideFixture()
            session.answerExample(.confirmed)
            session.answerExample(.dismissed)
            session.fixtureStroke([Frame(1,0.93,0.5),Frame(1.05,0.93,0.72),Frame(1.1,0,0,count:0)],fresh:true)
            XCTAssertEqual(session.pendingDirection,"up")
            session.stop()
            XCTAssertNil(session.pendingDirection)
            XCTAssertNil(session.fixtureReport)
            XCTAssertFalse(session.running)
        }
    }
}
#endif
