import XCTest
@testable import Flow
@testable import FlowCore

final class LiveStreamTests: XCTestCase {
    private let wall = Date(timeIntervalSince1970:1_000)

    private func ready(waitForLift: Bool = false) -> LiveStream {
        var pipe = LiveStream(start:1,wall:wall,waitForLift:waitForLift)
        XCTAssertTrue(pipe.handshake())
        return pipe
    }

    func testRejectsDroppedDuplicateMalformedAndReorderedPackets() {
        var stream = LiveStream(start:1,wall:wall)
        let first = "F 1 2.0 1 1 4 0.96 0.5 14"
        XCTAssertNil(stream.parse(first))
        XCTAssertTrue(stream.handshake())
        XCTAssertFalse(stream.handshake())
        XCTAssertNotNil(stream.parse(first))
        XCTAssertNil(stream.parse(first))
        XCTAssertNil(stream.parse("F 3 2.01 0 0 0 0 0 0"))
        XCTAssertNil(stream.parse("F 2 1.96 1 1 4 0.84 0.5 14"))
        XCTAssertNil(stream.parse("F 2 2.01 33 0 0 0 0 0"))
        XCTAssertNil(stream.parse("F x 2.01 0 0 0 0 0 0"))
        XCTAssertNotNil(stream.parse("F 2 2.01 0 0 0 0 0 0"))
        stream.finish(at:2.02)
        XCTAssertNil(stream.parse("F 3 2.03 0 0 0 0 0 0"))
    }

    func testPacketsMustMatchTheHelperBeforeCountingAsLift() throws {
        var stream = ready()
        XCTAssertNotNil(stream.parse("F 1 2.0 1 9 4 0.98 0.5 12"))
        for payload in [
            "0 0 4 0 0 0", "0 9 0 0 0 0", "0 0 0 0.1 0 0", "0 0 0 0 0 5",
            "2 8 0 0 0 0", "1 9 4 1.1 0 5", "1 9 3 0 -0.1 5",
            "1 9 4 0 0 -2", "1 9 4 0 0 100000001", "1 9 5 0 0 5", "1 9 1 0 -0.01 0"
        ] {
            XCTAssertNil(stream.parse("F 2 2.01 " + payload),payload)
        }
        let release = try XCTUnwrap(stream.parse("F 2 2.02 1 9 5 0.98 0.7 0"))
        XCTAssertEqual(release.count,0)
        XCTAssertFalse(release.approaching)
        XCTAssertEqual(stream.parse("F 3 2.03 1 5 2 1 0 0")?.approaching,true)
        XCTAssertEqual(stream.parse("F 4 2.04 1 5 3 -0.05 1.05 0")?.count,1)
        XCTAssertEqual(stream.parse("F 5 2.05 32 0 0 0 0 0")?.count,32)
        XCTAssertEqual(stream.parse("F 6 2.06 0 0 0 0 0 0")?.count,0)
    }

    func testRecoveryRequiresFreshValidatedLiftAndBoundsCorruption() throws {
        var stream = ready()
        XCTAssertFalse(stream.discardInterruptedPacket("bad",now:2))
        XCTAssertFalse(stream.discardInterruptedPacket("F 400 2.0",now:2))
        XCTAssertTrue(stream.discardInterruptedPacket("F 1 2.0 0 5 4 0 0 0",now:2))
        XCTAssertFalse(stream.discardInterruptedPacket("F 2 2.01",now:2))
        for line in ["F 2 1.99 0 0 0 0 0 0","F 3 2.01 1 9 2 0.8 0.6 0","F 4 2.02 1 9 4 0.8 0.6 0"] {
            let frame = try XCTUnwrap(stream.parse(line))
            XCTAssertFalse(stream.accepts(frame,now:2.03))
            XCTAssertTrue(stream.recovering)
        }
        let lift = try XCTUnwrap(stream.parse("F 5 2.04 0 0 0 0 0 0"))
        XCTAssertFalse(stream.accepts(lift,now:2.04))
        XCTAssertFalse(stream.recovering)
        XCTAssertFalse(stream.discardInterruptedPacket("F 6 2.05",now:2.05))
        var observation = LiveStream(start:1,wall:wall,purpose:.everyday)
        XCTAssertTrue(observation.handshake())
        XCTAssertFalse(observation.discardInterruptedPacket("F 1 2.0",now:2))
    }

    func testSingleInversionDropsBothFramesAndCannotRearmWithBufferedLift() throws {
        var stream = ready()
        XCTAssertNotNil(stream.parse("F 1 1.95 1 9 3 0.95 0.5 0",now:2))
        let lift = "F 3 1.98 0 0 0 0 0 0"
        let late = "F 2 1.97 1 9 4 0.81 0.5 0"
        XCTAssertNil(stream.parse(lift,now:2))
        XCTAssertTrue(stream.discardInterruptedPacket(lift,now:2))
        var invalid = stream
        XCTAssertFalse(invalid.discardInterruptedPacket("F 2 1.97 0 7 2 0 0 0",now:2))
        XCTAssertFalse(invalid.discardInterruptedPacket(late,now:2.2))
        XCTAssertTrue(stream.discardInterruptedPacket(late,now:2.01))
        XCTAssertFalse(stream.discardInterruptedPacket(late,now:2.02))
        for (n,time) in [(4,2.0),(5,2.03)] {
            let f = try XCTUnwrap(stream.parse("F \(n) \(time) 0 0 0 0 0 0",now:2.04))
            XCTAssertFalse(stream.accepts(f,now:2.04))
            XCTAssertEqual(stream.recovering,n == 4)
        }
        XCTAssertTrue(stream.accepts(Frame(2.05,0.95,0.5),now:2.06))
    }

    func testBadTimestampCannotPoisonRemainingSession() throws {
        var stream = ready()
        let bad = "F 1 800 1 9 3 0.95 0.5 0"
        XCTAssertNil(stream.parse(bad,now:2))
        XCTAssertTrue(stream.discardInterruptedPacket(bad,now:2))
        let release = try XCTUnwrap(stream.parse("F 2 2.01 0 0 0 0 0 0",now:2.02))
        XCTAssertFalse(stream.accepts(release,now:2.02))
        XCTAssertFalse(stream.recovering)
        XCTAssertNotNil(stream.parse("F 3 2.04 1 9 3 0.95 0.5 0",now:2.05))
    }

    func testPipePressureRequiresReadyExitAndEOFInEitherOrder() {
        for exitFirst in [true,false] {
            var stream = ready()
            if !exitFirst { stream.finish(at:2) }
            XCTAssertEqual(stream.health(now:2,wall:wall,exitStatus:exitFirst ? 8:nil),.finishing)
            if exitFirst { stream.finish(at:2.1) }
            XCTAssertEqual(stream.health(now:2.1,wall:wall,exitStatus:8),.congested)
            var next = ready(waitForLift:true)
            XCTAssertFalse(next.accepts(Frame(1.3,0,0,count:0),now:2))
            XCTAssertFalse(next.accepts(Frame(2,0.94,0.5),now:2))
            XCTAssertFalse(next.accepts(Frame(2.01,0,0,count:0),now:2.02))
            XCTAssertTrue(next.accepts(Frame(2.03,0.96,0.5),now:2.04))
        }
        var cold = LiveStream(start:1,wall:wall)
        cold.finish(at:2)
        XCTAssertEqual(cold.health(now:2,wall:wall,exitStatus:8),.disconnected)
        var observer = LiveStream(start:1,wall:wall,purpose:.everyday)
        XCTAssertTrue(observer.handshake())
        observer.finish(at:2)
        XCTAssertEqual(observer.health(now:2,wall:wall,exitStatus:8),.disconnected)
    }

    func testDeviceLossRequiresCleanTeardownAndNeverRotatesAsIdle() {
        for exitFirst in [true,false] {
            var stream = ready()
            if !exitFirst { stream.finish(at:616) }
            XCTAssertEqual(stream.health(now:616,wall:wall,exitStatus:exitFirst ? 9:nil),.finishing)
            if exitFirst { stream.finish(at:616.01) }
            XCTAssertEqual(stream.health(now:616.02,wall:wall,exitStatus:9),.deviceStopped)
        }
        var missingEOF = ready()
        XCTAssertEqual(missingEOF.health(now:2,wall:wall,exitStatus:9),.finishing)
        XCTAssertEqual(missingEOF.health(now:2.5,wall:wall,exitStatus:9),.disconnected)
        var observer = LiveStream(start:1,wall:wall,purpose:.everyday)
        XCTAssertTrue(observer.handshake())
        observer.finish(at:2)
        XCTAssertEqual(observer.health(now:2,wall:wall,exitStatus:9),.disconnected)
        var cold = LiveStream(start:1,wall:wall)
        cold.finish(at:2)
        XCTAssertEqual(cold.health(now:2,wall:wall,exitStatus:9),.disconnected)
        // The same status after a handshake is not a missing trackpad.
        var absent = LiveStream(start:1,wall:wall)
        XCTAssertEqual(absent.health(now:2,wall:wall,exitStatus:4),.noTrackpad)
        var late = LiveStream(start:1,wall:wall)
        XCTAssertTrue(late.handshake())
        XCTAssertEqual(late.health(now:2,wall:wall,exitStatus:4),.disconnected)
        var sleep = ready()
        sleep.finish(at:2)
        XCTAssertEqual(sleep.health(now:2,wall:wall.addingTimeInterval(4),exitStatus:9),.interrupted)
    }

    func testWarmupStartsAtReadyAndUsesSampleAndDeliveryTimes() {
        for delay in [0.0,0.6,2.8] {
            let armed = 1 + delay
            var stream = LiveStream(start:1,wall:wall)
            XCTAssertFalse(stream.accepts(Frame(armed,0.96,0.5),now:armed))
            XCTAssertTrue(stream.handshake(at:armed))
            // A touch captured during the guard arrives 40 ms late.
            XCTAssertFalse(stream.accepts(Frame(armed+0.44,0.96,0.5),now:armed+0.48))
            XCTAssertFalse(stream.accepts(Frame(armed+0.50,0.84,0.5),now:armed+0.51))
            XCTAssertFalse(stream.accepts(Frame(armed+0.54,0,0,count:0),now:armed+0.55))
            XCTAssertTrue(stream.accepts(Frame(armed+0.60,0.96,0.5),now:armed+0.61))
        }
        var timeout = LiveStream(start:1,wall:wall)
        XCTAssertFalse(timeout.handshake(at:0.99))
        XCTAssertFalse(timeout.handshake(at:4.01))
    }

    func testNoPacketsOrLateRotationAfterFirstShutdownSignal() {
        for exitFirst in [true,false] {
            var stream = ready()
            if !exitFirst { stream.finish(at:616) }
            XCTAssertEqual(stream.health(now:616,wall:wall,exitStatus:exitFirst ? 0 : nil),.finishing)
            XCTAssertNil(stream.parse("F 1 616.01 0 0 0 0 0 0"))
            XCTAssertFalse(stream.accepts(Frame(616.01,0.96,0.5),now:616.02))
            XCTAssertEqual(stream.health(now:616.1,wall:wall,exitStatus:nil),.finishing)
            stream.finish(at:616.51)
            XCTAssertEqual(stream.health(now:616.51,wall:wall,exitStatus:0),.disconnected)
        }
    }

    func testFocusChangeDropsBufferedContactUntilLift() {
        for touching in [true,false] {
            var stream = ready()
            stream.invalidate(at:2.04,touching:touching)
            XCTAssertFalse(stream.accepts(Frame(2.03,0.96,0.5),now:2.05))
            XCTAssertFalse(stream.accepts(Frame(2.06,0.88,0.5),now:2.07))
            XCTAssertFalse(stream.accepts(Frame(2.09,0,0,count:0),now:2.10))
            XCTAssertTrue(stream.accepts(Frame(2.12,0.96,0.5),now:2.13))
        }
    }

    func testCutoffPreservesBlocksOnStaleAndFutureSamples() {
        for time in [1.80,2.01] {
            var stream = ready()
            XCTAssertFalse(stream.accepts(Frame(time,0.96,0.5),now:2))
            XCTAssertFalse(stream.accepts(Frame(2.03,0.88,0.5),now:2.04))
            XCTAssertFalse(stream.accepts(Frame(2.07,0,0,count:0),now:2.08))
            XCTAssertTrue(stream.accepts(Frame(2.10,0.96,0.5),now:2.11))
        }
    }

    func testCleanExitAndEOFComeInEitherOrder() {
        for exitFirst in [true,false] {
            var stream = ready()
            stream.invalidate(at:615.95,touching:true)
            if !exitFirst { stream.finish(at:616) }
            XCTAssertEqual(stream.health(now:616,wall:wall,exitStatus:exitFirst ? 0 : nil),.finishing)
            if exitFirst { stream.finish(at:616.01) }
            XCTAssertEqual(stream.health(now:616.02,wall:wall,exitStatus:0),.rotate)
            var replacement = ready(waitForLift:stream.waitForLift)
            XCTAssertFalse(replacement.accepts(Frame(2,0.96,0.5),now:2))
            XCTAssertFalse(replacement.accepts(Frame(2.01,0,0,count:0),now:2.02))
            XCTAssertTrue(replacement.accepts(Frame(2.03,0.96,0.5),now:2.04))
        }
    }

    func testFailureTimeoutOrWakeGapCannotRestart() {
        var early = ready()
        early.finish(at:4)
        XCTAssertEqual(early.health(now:4,wall:wall,exitStatus:0),.disconnected)
        var failed = ready()
        failed.finish(at:616)
        XCTAssertEqual(failed.health(now:616,wall:wall,exitStatus:7),.disconnected)
        var hung = ready()
        hung.finish(at:616)
        XCTAssertEqual(hung.health(now:616.51,wall:wall,exitStatus:nil),.disconnected)
        var silent = LiveStream(start:1,wall:wall)
        XCTAssertEqual(silent.health(now:4.1,wall:wall,exitStatus:nil),.timeout)
        var overdue = ready()
        XCTAssertEqual(overdue.health(now:622,wall:wall,exitStatus:nil),.timeout)
        var wake = ready()
        XCTAssertEqual(wake.health(now:1.1,wall:wall.addingTimeInterval(0.1),exitStatus:nil),.reading)
        XCTAssertEqual(wake.health(now:1.2,wall:wall.addingTimeInterval(300),exitStatus:nil),.interrupted)
    }

    func testFrozenAppKeepsTheStreamWhileMissedSleepInterruptsIt() {
        for freeze in [4.0,45,400] {
            var stream = ready()
            XCTAssertEqual(stream.health(now:2,wall:wall.addingTimeInterval(1),exitStatus:nil),.reading)
            XCTAssertEqual(stream.health(now:2+freeze,wall:wall.addingTimeInterval(1+freeze),exitStatus:nil),.reading)
            // Samples captured during the freeze are stale and never act.
            XCTAssertFalse(stream.accepts(Frame(3,0.96,0.5),now:2+freeze))
        }
        // Uptime stands still while the Mac sleeps.
        var slept = ready()
        XCTAssertEqual(slept.health(now:2,wall:wall.addingTimeInterval(1),exitStatus:nil),.reading)
        XCTAssertEqual(slept.health(now:2.1,wall:wall.addingTimeInterval(5),exitStatus:nil),.interrupted)
        // A freeze before the first line must not look like a silent trackpad.
        var starting = LiveStream(start:1,wall:wall)
        XCTAssertEqual(starting.health(now:6,wall:wall.addingTimeInterval(5),exitStatus:nil),.reading)
        XCTAssertTrue(starting.handshake(at:6))
        // The guided observation run keeps its strict rule.
        var observer = LiveStream(start:1,wall:wall,purpose:.everyday)
        XCTAssertTrue(observer.handshake())
        XCTAssertEqual(observer.health(now:5,wall:wall.addingTimeInterval(4),exitStatus:nil),.interrupted)
    }

    func testElapsedClockIgnoresDateChanges() {
        let first = LiveStream.elapsedClock(), second = LiveStream.elapsedClock()
        XCTAssertGreaterThanOrEqual(second,first)
        // Seconds since boot, nowhere near the calendar date.
        XCTAssertGreaterThan(abs(first.timeIntervalSinceNow),86_400*365)
    }
}
