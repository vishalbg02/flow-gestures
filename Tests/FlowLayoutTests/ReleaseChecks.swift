#if DEBUG
import XCTest
import FlowCore
@testable import Flow

final class ReleaseChecks: XCTestCase {
    func testMovementGuidePausesOnEachLiftAndFinishesDisconnected() async {
        await MainActor.run {
            let session = Session()
            var c = Config()
            c.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
            session.startCheckFixture(c)
            for i in 0...6 {
                XCTAssertTrue(session.running)
                XCTAssertFalse(session.capturing)
                XCTAssertFalse(session.checkCue.isEmpty)
                let frames = [Frame(1,0.94,0.5), Frame(1.04,0.94,i == 1 ? 0.25:0.75,count:i == 4 || i == 5 ? 2:1),Frame(1.08,0,0,count:0)]
                session.checkFixture(frames,modifier:i == 3 ? .one(.option) : .clear,drag:i == 6)
                XCTAssertTrue(session.settled)
                XCTAssertEqual(session.checks.count,i+1)
                session.checkFixture(frames,modifier:.clear)
                XCTAssertEqual(session.checks.count,i+1)
                session.nextCheck()
            }
            XCTAssertFalse(session.running)
            XCTAssertFalse(session.capturing)
            XCTAssertTrue(session.status.contains("2/2 intended"))
            XCTAssertTrue(session.status.contains("1/5 unintended"))
            XCTAssertTrue(session.report.isEmpty)
        }
    }
    func testInwardGuideScoresBothDirectionsAndRejectsAllFiveControls() async {
        await MainActor.run {
            for flipped in [false,true] {
                let session = Session()
                var c = Config()
                c.flip = flipped
                c.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
                session.startCheckFixture(c)
                for i in 0...6 {
                    XCTAssertFalse(session.capturing)
                    if i < 2 {
                        XCTAssertTrue(session.checkCue.contains("toward the center"))
                        XCTAssertTrue(session.checkCue.contains(i == 0 ? "Slide up" : "Slide down"))
                    }
                    let motion:Movement = i < 2 || i >= 5 ? .turn : .straight
                    var frames = motion.frames(edge:.right,up:i != 1,config:c).enumerated().map { index,f in
                        Frame(1+f.time,f.x,f.y,count:i == 4 ? 2:1,area:i == 5 && index > 26 ? 380:57)
                    }
                    frames.append(Frame(1.82,0,0,count:0))
                    session.checkFixture(frames,modifier:i == 3 ? .one(.option) : .clear,drag:i == 6)
                    XCTAssertTrue(session.settled)
                    XCTAssertEqual(session.checks.count,i+1)
                    XCTAssertTrue(session.checks.last?.contains(i < 2 ? "Matched" : "No match") == true)
                    session.nextCheck()
                }
                XCTAssertTrue(session.status.contains("2/2 intended"))
                XCTAssertTrue(session.status.contains("0/5 unintended"))
                XCTAssertFalse(session.running)
                XCTAssertFalse(session.capturing)
                XCTAssertTrue(session.report.isEmpty)
            }
        }
    }

    @MainActor func testTwoTurnsWaitForLiftAndRecoverFromWrongMoves() async {
        for edge in [Trigger.left,.right] {
            for flipped in [false,true] {
                var c = Config()
                c.flip = flipped
                c.update(edge,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
                let session = Session()
                session.startCheckFixture(c,quick:true,edge:edge)
                let x = edge == .right ? 0.96 : 0.04
                let bend = edge == .right ? 0.88 : 0.12
                func stroke(_ y:Double,extra:Bool = false) -> [Frame] {
                    [Frame(1,x,0.5),Frame(1.04,bend,0.5),Frame(1.08,bend,y,count:extra ? 2:1),Frame(1.12,0,0,count:0)]
                }
                XCTAssertTrue(session.quickTurn)
                session.checkFixture([Frame(1,0.5,0.4),Frame(1.04,0,0,count:0)],modifier:.clear)
                XCTAssertTrue(session.turnTip.contains("closer"))
                session.checkFixture(stroke(0.3),modifier:.clear)
                XCTAssertTrue(session.turnTip.contains("up"))
                session.checkFixture(stroke(0.7,extra:true),modifier:.clear)
                session.checkFixture(stroke(0.7),modifier:.clear,drag:true)
                XCTAssertTrue(session.turnTip.contains("one finger"))
                XCTAssertTrue(session.checks.isEmpty)
                let good = stroke(0.7)
                for (f,cue) in zip(good,[Session.TurnCue.inward,.vertical,.lift,.touch]) {
                    session.checkFixture([f],modifier:.clear)
                    XCTAssertEqual(session.turnCue,cue)
                    if f.count > 0 { XCTAssertTrue(session.checks.isEmpty) }
                }
                XCTAssertEqual(session.checks,["Up"])
                XCTAssertTrue(session.running)
                session.checkFixture(stroke(0.3),modifier:.clear)
                XCTAssertEqual(session.checks,["Up","Down"])
                XCTAssertEqual(session.turnAttempts,[5,1])
                XCTAssertEqual(session.lastTurns?.upRetries,["offEdge":1,"wrongDirection":1,"extraTouch":1,"click":1])
                XCTAssertEqual(session.lastTurns?.downRetries,[:])
                XCTAssertTrue(session.report.isEmpty)
                XCTAssertFalse(session.running)
                XCTAssertFalse(session.capturing)
            }
        }
    }

    @MainActor func testTurnCoachSeparatesReasonsAndSavesOnlyOnCompletion() async {
        var c = Config()
        c.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        let session = Session()
        session.startCheckFixture(c,quick:true)
        func trace(_ x:Double,_ y:Double,_ finish:Double = 0.5,key:Press = .clear) {
            session.checkFixture([Frame(1,0.96,0.5),Frame(1.02,x,y),Frame(1.04,x,finish),Frame(1.06,0,0,count:0)],modifier:key)
        }
        trace(0.94,0.5)
        XCTAssertTrue(session.turnTip.contains("farther left"))
        trace(0.95,0.6)
        XCTAssertTrue(session.turnTip.contains("first"))
        trace(0.74,0.5)
        XCTAssertTrue(session.turnTip.contains("shorter"))
        trace(0.88,0.5,0.58)
        XCTAssertTrue(session.turnTip.contains("farther up"))
        trace(0.88,0.5,0.7,key:.one(.option))
        XCTAssertTrue(session.turnTip.contains("keys"))
        session.checkFixture([Frame(1,0.96,0.5),Frame(1.02,0.88,0.5),Frame(1.04,0.88,0.67),Frame(1.06,0.95,0.72),Frame(1.08,0,0,count:0)],modifier:.clear)
        XCTAssertTrue(session.turnTip.contains("straight"))
        trace(0.88,0.5,0.7)
        XCTAssertNil(session.lastTurns)
        trace(0.88,0.5,0.3)
        XCTAssertEqual(session.lastTurns?.upAttempts,7)
        XCTAssertEqual(session.lastTurns?.upRetries,["earlyTurn":1,"tooShort":1,"tooFar":1,"key":1,"shortSlide":1,"drift":1])
        XCTAssertEqual(session.lastTurns?.downAttempts,1)
        XCTAssertFalse(session.capturing)
    }

    @MainActor func testStopTurnLessonAndRestart() async {
        var c = Config()
        c.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        let session = Session()
        session.startCheckFixture(c,quick:true)
        session.checkFixture([Frame(1,0.96,0.5),Frame(1.02,0.88,0.5)],modifier:.clear)
        XCTAssertEqual(session.turnCue,.vertical)
        session.stop()
        XCTAssertFalse(session.running)
        XCTAssertTrue(session.report.isEmpty)
        session.startCheckFixture(c)
        XCTAssertFalse(session.quickTurn)
        XCTAssertTrue(session.checks.isEmpty)
        XCTAssertEqual(session.turnAttempts,[0,0])
        session.stop()
    }

    func testNoBackgroundStartInRehearsalAndDefaultsOff() async {
        await MainActor.run {
            let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
            XCTAssertFalse(m.sound.enabled)
            XCTAssertFalse(m.stabilize)
            XCTAssertFalse(m.screenEdge.enabled)
            for page in [Page.test,.setup,.compare] {
                m.page = page
                m.enableLive()
                XCTAssertFalse(m.live)
            }
            m.togglePause()
            XCTAssertFalse(m.stabilize)
            XCTAssertFalse(m.screenEdge.enabled)
            XCTAssertFalse(m.sound.enabled)
        }
    }
    func testLeaseRejectsStaleOrAmbiguousMotionWithoutInstallingTap() {
        var lease = MotionLease()
        lease.arm(time:1)
        XCTAssertTrue(lease.allows(time:1.01,eventTime:1.005,match:true,buttons:false,focused:true))
        for time in [1.08,2.0] {
            XCTAssertFalse(lease.allows(time:time,eventTime:time,match:true,buttons:false,focused:true))
        }
        XCTAssertFalse(lease.allows(time:1.01,eventTime:1.005,match:false,buttons:false,focused:true))
        XCTAssertFalse(lease.allows(time:1.01,eventTime:1.005,match:true,buttons:true,focused:true))
        XCTAssertFalse(lease.allows(time:1.01,eventTime:1.005,match:true,buttons:false,focused:false))
        for step in 1...100 { lease.arm(time:1+Double(step)*0.05) }
        XCTAssertFalse(lease.allows(time:6,eventTime:6,match:true,buttons:false,focused:true))
        lease.clear()
        XCTAssertFalse(lease.active)
    }
}
#endif
