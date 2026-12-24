import XCTest
@testable import FlowCore

final class ActivationReviewTests: XCTestCase {
    private func direct() -> Config {
        var config = Config()
        config.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1.25))
        return config
    }
    func testReportedRightEdgeCollisionHasARegressionCase() throws {
        let current = try XCTUnwrap(ActivationReview.compare(direct(),edge:.right,app:"*").first)
        XCTAssertTrue(current.current)
        XCTAssertEqual(current.intended,2)
        XCTAssertEqual(current.trials.count,7)
        XCTAssertEqual(current.trials.filter(\.unexpected).map(\.attempt),[.point])
        XCTAssertEqual(current.trials.first(where:{$0.unexpected})?.action,.volume)
        XCTAssertFalse(current.recentPoint.unexpected)
    }
    func testExtraControlFindsTheFreshKeyBlindSpot() throws {
        let fresh = try XCTUnwrap(ActivationReview.compare(direct(),edge:.right,app:"*").first { $0.tuning.fresh })
        XCTAssertEqual(fresh.accidental,0)
        XCTAssertTrue(fresh.recentPoint.unexpected)
        XCTAssertEqual(fresh.conflicts.count,1)
    }
    func testAlternativeMotionsAndHoldPreserveGain() throws {
        let config = direct()
        let rows = ActivationReview.compare(config,edge:.right,app:"*")
        XCTAssertEqual(rows.count,4)
        XCTAssertTrue(rows.allSatisfy { $0.intended == 2 && $0.tuning.gain == 1.25 })
        let turn = try XCTUnwrap(rows.first { $0.tuning.usesTurn })
        XCTAssertTrue(turn.conflicts.isEmpty)
        let delay = try XCTUnwrap(rows.first { $0.tuning.holdMS != nil })
        XCTAssertEqual(delay.accidental,1)
        XCTAssertEqual(config,direct())
    }
    func testExclusionsAndUnsupportedGestures() {
        var config = direct()
        config.profiles[3].excluded = true
        XCTAssertTrue(ActivationReview.compare(config,edge:.right,app:config.profiles[3].id).isEmpty)
        XCTAssertTrue(ActivationReview.compare(config,edge:.corner,app:"*").isEmpty)
        XCTAssertTrue(ActivationReview.compare(config,edge:.right,app:"missing").isEmpty)
        config.update(.left,app:"*",action:.zoom)
        XCTAssertTrue(ActivationReview.compare(config,edge:.left,app:"*").isEmpty)
        let top = ActivationReview.compare(config,edge:.top,app:"*")
        XCTAssertFalse(top.contains { $0.tuning.holdMS != nil || ($0.tuning.usesTurn && $0.tuning.key != .option) })
        XCTAssertFalse(top.contains { $0.tuning.usesTurn && $0.tuning.fresh })
        XCTAssertEqual(top.filter { $0.tuning.key == .option && !$0.tuning.usesTurn && $0.tuning.fresh }.count,1)
        XCTAssertTrue(top.contains { $0.tuning.usesTurn && $0.intended == 2 && $0.conflicts.isEmpty })
    }
    func testAppSpecificRuleUsesItsOwnAction() throws {
        let rows = ActivationReview.compare(direct(),edge:.right,app:"com.apple.Safari")
        let first = try XCTUnwrap(rows.first)
        XCTAssertEqual(first.trials.first?.action,.tools)
        XCTAssertEqual(Set(rows.map(\.id)).count,rows.count)
    }
    func testLocalSummaryIsBoundedAndOmitsRawInput() throws {
        let tune = Tuning(key:nil,fresh:false,gain:1)
        func report(_ rows:Int) -> MovementSummary {
            MovementSummary(completed:Date(),edge:.right,tuning:tune,misses:0,unexpected:1,
                            outcomes:Array(repeating:"Slide • Matched • Right edge • Volume",count:rows))
        }
        XCTAssertThrowsError(try report(6).encoded())
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try report(7).encoded()
        let saved = try decoder.decode(MovementSummary.self,from:data)
        XCTAssertEqual(saved.outcomes.count,7)
        XCTAssertEqual(saved.activation,"Slide only")
        XCTAssertEqual(saved.unexpected,1)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
        XCTAssertEqual(Set(json.keys),["completed","edge","activation","misses","unexpected","outcomes"])
    }
}
