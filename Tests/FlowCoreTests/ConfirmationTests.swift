import XCTest
@testable import FlowCore

final class ConfirmationTests: XCTestCase {
    func testNoPreviewWithoutFreshRecognizedMovement() {
        for (detection, fresh) in [(nil as String?,true),("up",false)] {
            var decision = PreviewDecision()
            decision.propose(detected:detection,fresh:fresh,time:1)
            XCTAssertFalse(decision.advance(time:1.5,clear:true,contact:false,choice:.confirmed))
            XCTAssertEqual(decision.result,.noPreview)
            XCTAssertFalse(decision.shown)
        }
    }

    func testConfirmOnceAndRequireRelease() {
        var d = PreviewDecision()
        d.propose(detected:"up",fresh:true,time:0)
        XCTAssertFalse(d.advance(time:0.2,clear:false,contact:false,choice:.confirmed))
        XCTAssertFalse(d.shown)
        XCTAssertFalse(d.advance(time:0.4,clear:true,contact:false,choice:.confirmed))
        XCTAssertTrue(d.shown)
        XCTAssertFalse(d.advance(time:0.43,clear:true,contact:false))
        XCTAssertTrue(d.advance(time:1.4,clear:true,contact:false,choice:.confirmed))
        XCTAssertEqual(d.result,.confirmed)
        XCTAssertFalse(d.advance(time:1.5,clear:true,contact:false,choice:.dismissed))
        XCTAssertEqual(d.result,.confirmed)
        d.propose(detected:"down",fresh:true,time:2)
        XCTAssertNil(d.result)
        XCTAssertNil(d.elapsedMS)
        XCTAssertFalse(d.shown)
    }

    func testCancellation() {
        for (elapsed,clear,multi,choice,outcome) in [
            (0.9,false,false,PreviewDecision.Outcome.confirmed,PreviewDecision.Outcome.interrupted),
            (0.9,true,true,.confirmed,.interrupted),(1.1,true,false,.dismissed,.dismissed)
        ] {
            var d = PreviewDecision()
            d.propose(detected:"down",fresh:true,time:0)
            d.advance(time:1,clear:true,contact:false)
            d.advance(time:elapsed+1,clear:clear,contact:multi,choice:choice)
            XCTAssertEqual(d.result,outcome)
            XCTAssertFalse(d.advance(time:elapsed+1.5,clear:true,contact:false,choice:.confirmed))
            XCTAssertEqual(d.result,outcome)
        }
        var held = PreviewDecision()
        held.propose(detected:"up",fresh:true,time:0)
        held.advance(time:4,clear:false,contact:false)
        XCTAssertFalse(held.shown)
        XCTAssertNil(held.result)
        held.advance(time:20,clear:true,contact:false)
        XCTAssertTrue(held.shown)
    }

    func testUnlimitedReadingTimeForBothResponses() {
        for choice in [PreviewDecision.Outcome.confirmed, .dismissed] {
            var d = PreviewDecision()
            d.propose(detected:"up",fresh:true,time:0)
            d.advance(time:1,clear:true,contact:false)
            d.advance(time:301,clear:true,contact:false)
            XCTAssertNil(d.result)
            XCTAssertTrue(d.advance(time:302,clear:true,contact:false,choice:choice))
            XCTAssertEqual(d.elapsedMS,301000)
            XCTAssertEqual(d.result,choice)
        }
    }

    func testBalancedRoundAndAccidentalConfirmation() throws {
        var round = PracticeRound(confirmation:true)
        var records = [ConfirmationRecord]()
        for i in 0..<8 {
            let fresh = round.needsFresh
            let delta:Double = round.up ? 0.19:-0.19
            let start = Frame(0,0.94,0.5)
            round.observe(start,held:true,recent:fresh,button:false,detection:nil)
            let hit = Detection(trigger:.right,delta:delta,fresh:fresh,first:true)
            round.observe(Frame(0.06,0.94,0.5+delta),held:true,recent:fresh,button:false,detection:hit)
            XCTAssertTrue(round.finish())
            let contact = try XCTUnwrap(round.scores.last)
            var decision = PreviewDecision()
            decision.propose(detected:contact.detected,fresh:contact.keyFresh,time:0.1)
            decision.advance(time:0.2,clear:true,contact:false)
            if contact.isSlide || i == 1 {
                decision.advance(time:0.9,clear:true,contact:false,choice:.confirmed)
            } else {
                decision.advance(time:13.5,clear:true,contact:false,choice:.dismissed)
            }
            records.append(try XCTUnwrap(ConfirmationRecord(contact,decision)))
        }
        for intent in Set(PracticeRound.confirmationTasks) {
            let group = records.filter { $0.contact.intent == intent }
            XCTAssertEqual(group.filter { $0.contact.direction == "up" }.count,group.count/2)
        }
        XCTAssertEqual(records.filter(\.matched).count,4)
        XCTAssertEqual(records.filter(\.unintended).count,1)
        XCTAssertEqual(records.filter { !$0.contact.isSlide && $0.opened }.count,2)
        XCTAssertNil(ConfirmationReport(round:round,records:Array(records.dropLast())))
        let report = try XCTUnwrap(ConfirmationReport(round:round,records:records))
        let saved = try JSONDecoder().decode(ConfirmationReport.self,from:JSONEncoder().encode(report))
        XCTAssertEqual(saved.version,3)
        XCTAssertEqual(saved.timeoutMS,0)
        XCTAssertEqual(saved.scores.count,8)
        XCTAssertEqual(saved.volumeWrites,0)
        XCTAssertEqual(saved.filteredPointerMoves,0)
    }

    func testOppositeDirectionIsNotAValidMatch() throws {
        var d = PreviewDecision()
        d.propose(detected:"down",fresh:true,time:0)
        d.advance(time:0.1,clear:true,contact:false)
        d.advance(time:1,clear:true,contact:false,choice:.confirmed)
        let score = PracticeRound.Score(intent:"Slide",direction:"up",normal:false,recent:false,keyFresh:true,detected:"down",isSlide:true)
        let record = try XCTUnwrap(ConfirmationRecord(score,d))
        XCTAssertTrue(record.unintended)
        XCTAssertFalse(record.matched)
        XCTAssertTrue(record.opened)
    }
}
