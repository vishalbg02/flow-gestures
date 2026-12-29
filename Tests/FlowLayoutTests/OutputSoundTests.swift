import XCTest
@testable import Flow

private final class SimulatedOutput: SoundDriver {
    var reads = 0
    var device: UInt32 = 11
    var property: UInt32 = 7
    var level = 0.42
    var muted = false
    var canMute = true
    var error: SoundFailure?
    var writes = [SoundChange]()
    var reject = false
    var deferWrite = false
    var onWrite: (() -> Void)?
    func read() throws -> SoundSnapshot {
        reads += 1
        if let error { throw error }
        return SoundSnapshot(device:device,property:property,value:level,muted:muted,canMute:canMute)
    }
    func write(_ change: SoundChange, on output: SoundSnapshot) throws {
        guard output.device == device, !reject else { throw SoundFailure.rejected }
        writes.append(change)
        onWrite?()
        guard !deferWrite else { return }
        switch change {
        case let .level(value): level = value
        case let .mute(value): muted = value
        }
    }
}

final class OutputSoundTests: XCTestCase {
    @MainActor func testNoReadsOrWritesBeforeOptInAndAfterOptOut() async throws {
        let output = SimulatedOutput()
        let sound = OutputSound(driver:output)
        let sample = try output.read()
        XCTAssertFalse(sound.enabled)
        XCTAssertNil(sound.snapshot())
        sound.apply(1,from:sample)
        sound.toggleMute(from:sample)
        XCTAssertEqual(output.reads,1)
        sound.enabled = true
        XCTAssertEqual(sound.snapshot(),sample)
        sound.enabled = false
        let count = output.reads
        sound.apply(0,from:sample)
        XCTAssertEqual(count,output.reads)
        XCTAssertNil(sound.current)
        XCTAssertTrue(output.writes.isEmpty)
    }

    @MainActor func testRefuseInvalidOrFixedOutput() async {
        for error in [SoundFailure.missing,.fixed,.unreadable] {
            let output = SimulatedOutput()
            output.error = error
            let sound = OutputSound(driver:output)
            sound.enabled = true
            XCTAssertFalse(sound.enabled)
            XCTAssertEqual(sound.status,error.message)
            XCTAssertNil(sound.snapshot())
            XCTAssertTrue(output.writes.isEmpty)
        }
        for invalid in [Double.nan,.infinity,-0.01,1.1] {
            let output = SimulatedOutput()
            output.level = invalid
            let sound = OutputSound(driver:output)
            sound.enabled = true
            XCTAssertFalse(sound.enabled)
            XCTAssertNil(sound.current)
        }
    }

    @MainActor func testBoundsDuplicateAndInvalidTargets() async throws {
        let output = SimulatedOutput()
        let sound = OutputSound(driver:output)
        sound.enabled = true
        let sample = try XCTUnwrap(sound.snapshot())
        sound.apply(.nan,from:sample)
        sound.apply(.infinity,from:sample)
        sound.apply(sample.value,from:sample)
        XCTAssertTrue(output.writes.isEmpty)
        sound.apply(1.5,from:sample)
        XCTAssertEqual(sound.current?.value,1)
        sound.apply(-0.5,from:try XCTUnwrap(sound.snapshot()))
        XCTAssertEqual(sound.current?.value,0)
        XCTAssertEqual(output.writes,[.level(1),.level(0)])
        XCTAssertFalse(output.muted)
    }

    @MainActor func testOnlyExplicitToggleCanUnmute() async throws {
        let output = SimulatedOutput()
        output.muted = true
        let sound = OutputSound(driver:output)
        sound.enabled = true
        let muted = try XCTUnwrap(sound.snapshot())
        sound.apply(0.8,from:muted)
        XCTAssertTrue(output.writes.isEmpty)
        XCTAssertTrue(output.muted)
        sound.toggleMute(from:muted)
        sound.toggleMute(from:muted)
        XCTAssertFalse(output.muted)
        sound.toggleMute(from:try XCTUnwrap(sound.snapshot()))
        XCTAssertTrue(output.muted)
        XCTAssertEqual(output.writes,[.mute(false),.mute(true)])
        XCTAssertEqual(output.level,0.42)
    }

    @MainActor func testReadOnlyMuteCanNeverToggle() async throws {
        let output = SimulatedOutput()
        output.canMute = false
        let sound = OutputSound(driver:output)
        sound.enabled = true
        let sample = try XCTUnwrap(sound.snapshot())
        sound.toggleMute(from:sample)
        XCTAssertTrue(output.writes.isEmpty)
        sound.apply(0.3,from:sample)
        XCTAssertEqual(output.writes,[.level(0.3)])
    }

    @MainActor func testOutsideAdjustmentAndDeviceChangeCancelCommit() async throws {
        let output = SimulatedOutput()
        let sound = OutputSound(driver:output)
        sound.enabled = true
        let initial = try XCTUnwrap(sound.snapshot())
        output.level = 0.6
        sound.apply(0.7,from:initial)
        XCTAssertEqual(output.level,0.6)
        let second = try XCTUnwrap(sound.snapshot())
        output.device = 22
        sound.toggleMute(from:second)
        // The old gesture cannot reach the new output, but the next one can.
        XCTAssertTrue(sound.enabled)
        XCTAssertEqual(sound.current?.device,22)
        XCTAssertTrue(output.writes.isEmpty)
        XCTAssertFalse(output.muted)
        sound.apply(0.5,from:try XCTUnwrap(sound.snapshot()))
        XCTAssertEqual(output.writes,[.level(0.5)])
    }

    @MainActor func testReadbackFailuresDoNotRetryOrChangeOtherDevice() async throws {
        for scenario in 0..<4 {
            let output = SimulatedOutput()
            let sound = OutputSound(driver:output)
            sound.enabled = true
            let sample = try XCTUnwrap(sound.snapshot())
            output.reject = scenario == 0
            output.onWrite = { [weak output] in
                if scenario == 1 { output?.device = 22 }
                if scenario == 2 { output?.error = .unreadable }
                if scenario == 3 { output?.muted = true }
            }
            sound.apply(0.25,from:sample)
            XCTAssertEqual(sound.enabled,[1,2].contains(scenario))
            XCTAssertFalse(sound.pending)
            XCTAssertNil(sound.current)
            XCTAssertEqual(output.writes.count,scenario == 0 ? 0:1)
        }
    }

    @MainActor func testInvalidRouteIdentifiersNeverArmSound() async {
        for missingDevice in [true,false] {
            let output = SimulatedOutput()
            if missingDevice { output.device = 0 } else { output.property = 0 }
            let sound = OutputSound(driver:output)
            sound.enabled = true
            XCTAssertFalse(sound.enabled)
            XCTAssertNil(sound.current)
            XCTAssertTrue(output.writes.isEmpty)
        }
    }

    @MainActor func testMuteCannotReportSuccessAfterUnrelatedLevelOrRouteChange() async throws {
        for scenario in 0..<3 {
            let output = SimulatedOutput()
            let sound = OutputSound(driver:output)
            sound.enabled = true
            let sample = try XCTUnwrap(sound.snapshot())
            output.onWrite = { [weak output] in
                if scenario == 0 { output?.level = 0.77 }
                if scenario == 1 { output?.property = 8 }
                if scenario == 2 { output?.canMute = false }
            }
            sound.toggleMute(from:sample)
            XCTAssertEqual(sound.enabled,scenario != 0)
            XCTAssertNil(sound.current)
            XCTAssertFalse(sound.pending)
            XCTAssertEqual(output.writes,[.mute(true)])
            XCTAssertEqual(sound.status,(scenario == 0 ? SoundFailure.unverified : .route).message)
        }
    }

    @MainActor func testLateLevelReadbackOnDifferentDeviceNeverRetries() async throws {
        let output = SimulatedOutput()
        let sound = OutputSound(driver:output)
        sound.enabled = true
        output.deferWrite = true
        sound.apply(0.2,from:try XCTUnwrap(sound.snapshot()))
        XCTAssertTrue(sound.pending)
        output.device = 22
        output.level = 0.2
        for _ in 0..<50 where sound.pending { try await Task.sleep(for:.milliseconds(20)) }
        XCTAssertTrue(sound.enabled)
        XCTAssertFalse(sound.pending)
        XCTAssertEqual(sound.status,SoundFailure.route.message)
        XCTAssertNil(sound.current)
        XCTAssertEqual(output.writes,[.level(0.2)])
    }

    @MainActor func testLateReadbackBlocksOverlappingWrite() async throws {
        let output = SimulatedOutput()
        let sound = OutputSound(driver:output)
        sound.enabled = true
        output.deferWrite = true
        let sample = try XCTUnwrap(sound.snapshot())
        sound.apply(0.2,from:sample)
        XCTAssertTrue(sound.pending)
        XCTAssertNil(sound.snapshot())
        sound.toggleMute(from:sample)
        output.level = 0.2
        for _ in 0..<50 where sound.pending { try await Task.sleep(for:.milliseconds(20)) }
        XCTAssertTrue(sound.enabled)
        XCTAssertFalse(sound.pending)
        XCTAssertEqual(sound.current?.value,0.2)
        XCTAssertEqual(output.writes,[.level(0.2)])
    }

    @MainActor func testDisarmingCancelsPendingReadback() async throws {
        let output = SimulatedOutput()
        let sound = OutputSound(driver:output)
        sound.enabled = true
        output.deferWrite = true
        sound.apply(0.2,from:try XCTUnwrap(sound.snapshot()))
        XCTAssertTrue(sound.pending)
        sound.enabled = false
        let count = output.reads
        try await Task.sleep(for:.milliseconds(100))
        XCTAssertFalse(sound.pending)
        XCTAssertNil(sound.current)
        XCTAssertEqual(output.reads,count)
        XCTAssertEqual(output.writes,[.level(0.2)])
    }

    @MainActor func testStuckOutputDisarms() async throws {
        let output = SimulatedOutput()
        let sound = OutputSound(driver:output)
        sound.enabled = true
        output.deferWrite = true
        sound.toggleMute(from:try XCTUnwrap(sound.snapshot()))
        for _ in 0..<60 where sound.pending { try await Task.sleep(for:.milliseconds(20)) }
        XCTAssertFalse(sound.enabled)
        XCTAssertEqual(sound.status,SoundFailure.unverified.message)
        XCTAssertEqual(output.writes,[.mute(true)])
    }

    @MainActor func testSwitchingOrLosingAnOutputKeepsSoundOn() async throws {
        let output = SimulatedOutput()
        let sound = OutputSound(driver:output)
        sound.enabled = true
        output.device = 22
        output.level = 0.8
        XCTAssertEqual(sound.snapshot()?.device,22)
        for error in [SoundFailure.missing,.fixed,.unreadable] {
            output.error = error
            XCTAssertNil(sound.snapshot())
            XCTAssertTrue(sound.enabled)
            XCTAssertEqual(sound.status,error.message)
        }
        output.error = nil
        output.device = 23
        XCTAssertEqual(sound.snapshot()?.device,23)
        XCTAssertEqual(sound.status,"Volume 80%")
        XCTAssertTrue(output.writes.isEmpty)
    }

    @MainActor func testResumeWaitsForAnOutputThatIsStillConnecting() async throws {
        let output = SimulatedOutput()
        output.error = .missing
        let sound = OutputSound(driver:output)
        sound.resume()
        XCTAssertTrue(sound.enabled)
        XCTAssertNil(sound.current)
        output.error = nil
        XCTAssertNotNil(sound.snapshot())
    }

    @MainActor func testOutputThatRoundsToItsOwnStepsStaysOnAndReportsTheRealLevel() async throws {
        let output = SimulatedOutput()
        let sound = OutputSound(driver:output)
        sound.enabled = true
        output.onWrite = { [weak output] in output?.level = 0.6875 }
        output.deferWrite = true
        sound.apply(0.70,from:try XCTUnwrap(sound.snapshot()))
        XCTAssertTrue(sound.pending)
        for _ in 0..<60 where sound.pending { try await Task.sleep(for:.milliseconds(20)) }
        XCTAssertTrue(sound.enabled)
        XCTAssertEqual(sound.current?.value,0.6875)
        XCTAssertEqual(sound.status,"Volume 69%")
        XCTAssertEqual(output.writes,[.level(0.70)])
        // More than one step away is not rounding.
        output.onWrite = { [weak output] in output?.level = 0.5 }
        sound.apply(0.2,from:try XCTUnwrap(sound.snapshot()))
        for _ in 0..<60 where sound.pending { try await Task.sleep(for:.milliseconds(20)) }
        XCTAssertFalse(sound.enabled)
        XCTAssertEqual(sound.status,SoundFailure.unverified.message)
    }
}
