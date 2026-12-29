import XCTest
@testable import FlowCore

final class CalibrationTests: XCTestCase {
    private func measured(_ travels: [Double], config: Config = .personal, edge: Trigger = .right) throws -> Calibration {
        var run = try XCTUnwrap(Calibration(edge,config:config,app:"*"))
        for travel in travels { run.add(travel) }
        return run
    }

    func testSuggestionMakesOneSlideCoverHalfTheRange() throws {
        for (travel,gain) in [(0.375,1.0),(0.25,1.5),(0.30,1.25),(0.50,0.75),(0.14,2.0),(0.95,0.5)] {
            let run = try measured([travel,-travel,travel])
            XCTAssertTrue(run.complete)
            XCTAssertEqual(try XCTUnwrap(run.suggestion),gain,accuracy:1e-9)
            if (0.1875...0.75).contains(travel) { XCTAssertEqual(run.reach(gain),Calibration.target,accuracy:0.03) }
        }
        // The range limit can fall short of the target. Report what it really covers.
        let short = try measured([0.14,0.14,0.14])
        XCTAssertEqual(short.reach(2),0.14*2/0.75,accuracy:1e-9)
        XCTAssertFalse(try measured([0.375,0.38,0.37]).changes)
    }

    func testUnevenSlidesNeedMoreSamplesAndIgnoreOutliers() throws {
        var run = try measured([0.30,0.13,0.31])
        XCTAssertEqual(run.needed,5)
        XCTAssertFalse(run.complete)
        XCTAssertNil(run.suggestion)
        run.add(0.29); run.add(0.95)
        XCTAssertTrue(run.complete)
        XCTAssertEqual(run.middle,0.30)
        XCTAssertFalse(run.add(0.3))
        XCTAssertEqual(run.count,5)
    }

    func testInvalidTravelNeverCounts() throws {
        var run = try measured([])
        for bad in [0,0.05,-0.119,1.01,.nan,.infinity] { XCTAssertFalse(run.add(bad)) }
        XCTAssertEqual(run.count,0)
        XCTAssertTrue(run.add(0.12))
    }

    func testOnlyLevelEdgesCanBeCalibrated() {
        var config = Config.personal
        for edge in Trigger.allCases {
            XCTAssertEqual(Calibration(edge,config:config,app:"*") != nil,edge.vertical,edge.rawValue)
        }
        config.update(.top,app:"*",action:.keylight)
        XCTAssertNotNil(Calibration(.top,config:config,app:"*"))
        config.profiles.append(Profile("app.off","Off",config.profiles[0].tools))
        config.profiles[1].excluded = true
        XCTAssertNil(Calibration(.right,config:config,app:"app.off"))
    }

    func testApplyChangesOnlyTheMovementInUseAndUndoKeepsLaterEdits() throws {
        var config = Config()
        config.update(.right,app:"com.apple.Safari",action:.volume)
        for (app,owner) in [("*","*"),("com.apple.Safari","*"),("unknown.app","*")] {
            var run = try XCTUnwrap(Calibration(.right,config:config,app:app))
            for _ in 0..<3 { run.add(0.25) }
            XCTAssertEqual(run.owner,owner)
            var next = try XCTUnwrap(run.applied(to:config))
            XCTAssertNil(next.error)
            XCTAssertEqual(next.tuning(for:.right,app:app).gain,1.5)
            XCTAssertEqual(next.tuning(for:.left,app:app),config.tuning(for:.left,app:app))
            XCTAssertEqual(run.undone(in:next),config)
            next.haptics.toggle()
            var expected = config
            expected.haptics.toggle()
            XCTAssertEqual(run.undone(in:next),expected)
            next.update(.right,app:owner,tuning:Tuning(key:.fn,fresh:false,gain:1))
            XCTAssertNil(run.undone(in:next))
        }
        config.update(.right,app:"com.apple.Safari",tuning:Tuning(key:.shift,fresh:false,gain:1))
        var own = try XCTUnwrap(Calibration(.right,config:config,app:"*",pinned:"com.apple.Safari"))
        for _ in 0..<3 { own.add(0.25) }
        let next = try XCTUnwrap(own.applied(to:config))
        XCTAssertEqual(own.owner,"com.apple.Safari")
        XCTAssertEqual(next.tuning(for:.right,app:"*"),config.tuning(for:.right,app:"*"))
        XCTAssertEqual(own.undone(in:next),config)
        // Stale measurements never overwrite a newer choice.
        XCTAssertNil(own.applied(to:next))
        var changed = config
        changed.update(.right,app:"com.apple.Safari",action:.brightness)
        XCTAssertNil(own.applied(to:changed))
    }

    func testCalibratedEasySlideKeepsItsGainWhenEasyEnds() throws {
        let easy = Config.personal.settingEasy(true)
        let next = try XCTUnwrap(try measured([0.25,0.25,0.25],config:easy).applied(to:easy))
        XCTAssertTrue(next.tuning(for:.right,app:"*").isEasy)
        let turned = next.settingEasy(false).tuning(for:.right,app:"*")
        XCTAssertTrue(turned.usesTurn)
        XCTAssertEqual(turned.gain,1.5)
    }
}
