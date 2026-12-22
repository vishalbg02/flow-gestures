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
}
