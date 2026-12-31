import XCTest
import AppKit
import FlowCore
@testable import Flow

private final class FeedbackOutput: SoundDriver {
    var device: UInt32 = 4
    var muted = true
    var level = 0.5
    var writes = [SoundChange]()
    func read() -> SoundSnapshot {
        SoundSnapshot(device:device,property:9,value:level,muted:muted,canMute:true)
    }
    func write(_ change: SoundChange, on output: SoundSnapshot) throws {
        // Deliberately defer the device change until the test supplies a readback.
        writes.append(change)
    }
}

final class LiveFeedbackTests: XCTestCase {
    @MainActor func testStrongConfirmationAndImmediateCancellation() async throws {
        var events = [HapticPulse.Force]()
        let feedback = Feedback { events.append($0.force) }
        var config = Config.personal
        config.hapticStyle = nil // Older profiles with no explicit preference.
        feedback.tick(config,cue:.bend)
        feedback.tick(config,cue:.confirmed)
        XCTAssertEqual(events,[.full,.full])
        try await Task.sleep(for:.milliseconds(160))
        XCTAssertEqual(events,[.full,.full,.full])
        feedback.tick(config,cue:.confirmed)
        feedback.cancelTicks()
        config.haptics = false
        feedback.tick(config,cue:.step)
        try await Task.sleep(for:.milliseconds(160))
        XCTAssertEqual(events.count,4)
        config.haptics = true
        config.hapticStyle = "light"
        feedback.tick(config,cue:.step)
        XCTAssertEqual(events.last,.soft)
        feedback.tick(config,cue:.confirmed)
        XCTAssertEqual(events.last,.crisp)
        config.hapticStyle = "standard"
        feedback.tick(config,cue:.step)
        XCTAssertEqual(events.last,.crisp)
        events = []
        feedback.sample(config)
        try await Task.sleep(for:.milliseconds(700))
        XCTAssertEqual(events,[.crisp,.crisp,.crisp,.full])
    }

    func testTickFollowsActualStepAtClampEvenWhenPercentDoesNotChange() {
        for precise in [false,true] {
            let step = 1.0 / (precise ? 64 : 16)
            let base = 0.998 - 10 * step
            let near = LevelPreview(level:LiveRoute.level(base:base,change:10 * step,precise:precise))
            let limit = LevelPreview(level:LiveRoute.level(base:base,change:11 * step,precise:precise))
            XCTAssertEqual(near.percent,limit.percent)
            XCTAssertTrue(near.shouldTick(from:base))
            XCTAssertTrue(limit.shouldTick(from:near.level))
            XCTAssertFalse(limit.shouldTick(from:limit.level))
            XCTAssertTrue(near.shouldTick(from:limit.level))
            XCTAssertFalse(LevelPreview(level:0.05).shouldTick(from:0.05))
        }
    }

    func testLiveTicksSitOnFixedNotchesAndNeverChatter() {
        func slide(_ levels:[Int],minimum:Double = 0) -> [Int:Detents.Mark] {
            var d = Detents(), marks = [Int:Detents.Mark]()
            for (a,b) in zip(levels,levels.dropFirst()) {
                if let mark = d.mark(from:Double(a)/100,to:Double(b)/100,minimum:minimum) { marks[b] = mark }
            }
            return marks
        }
        XCTAssertEqual(slide(Array(49...57)),[50:.step,52:.step,54:.step,56:.step])
        XCTAssertEqual(slide(Array((45...51).reversed())),[50:.step,48:.step,46:.step])
        XCTAssertEqual(slide([53,57,63]),[57:.step,63:.step],"A fast slide still ticks")
        XCTAssertEqual(slide([97,98,99,100]),[98:.step,100:.end])
        XCTAssertEqual(slide([8,7,6,5],minimum:0.05),[6:.step,5:.end])
        var resting = Detents()
        let marks = zip([53,54,53,54,53],[54,53,54,53,54]).compactMap { resting.mark(from:Double($0)/100,to:Double($1)/100,minimum:0) }
        XCTAssertEqual(marks,[.step],"A finger resting on a notch")
    }

    func testDelayedResultCannotReplaceNewPreviewOrReopenDismissedHUD() {
        var timeline = FeedbackTimeline()
        let first = UUID()
        timeline.latestAction = first
        XCTAssertEqual(timeline.update(for:first),.history)
        timeline.present(action:first,untilLift:false)
        XCTAssertEqual(timeline.update(for:first),.historyAndHUD)
        timeline.present(action:nil,untilLift:true)
        XCTAssertTrue(timeline.holding)
        XCTAssertEqual(timeline.update(for:first),.history)
        timeline.close()
        XCTAssertFalse(timeline.holding)
        XCTAssertEqual(timeline.update(for:first),.history)
        timeline.latestAction = UUID()
        XCTAssertEqual(timeline.update(for:first),.ignore)
    }

    @MainActor func testDeferredMuteAndUnmuteUseVerifiedState() async {
        let driver = FeedbackOutput()
        let sound = OutputSound(driver:driver)
        sound.enabled = true
        for mute in [false,true] {
            let reply = expectation(description:"Final mute state")
            sound.toggleMute(from:driver.read()) { output in
                XCTAssertFalse(output.pending)
                XCTAssertEqual(output.status,mute ? "Muted • 50%" : "Volume 50%")
                XCTAssertEqual(output.muteFeedback,mute ? "Muted • 50%" : "Unmuted • 50%")
                XCTAssertEqual(output.feedbackSymbol,mute ? "speaker.slash" : "speaker.wave.2.fill")
                reply.fulfill()
            }
            XCTAssertTrue(sound.pending)
            XCTAssertEqual(sound.feedbackSymbol,"hourglass")
            driver.muted = mute
            await fulfillment(of:[reply],timeout:2)
        }
        XCTAssertEqual(driver.writes,[.mute(false),.mute(true)])
    }

    @MainActor func testDeferredVolumeOnNewDeviceReportsFailureAndDoesNotRetry() async {
        let driver = FeedbackOutput()
        driver.muted = false
        let sound = OutputSound(driver:driver)
        sound.enabled = true
        let reply = expectation(description:"Route changed")
        sound.apply(0.3,from:driver.read()) { output in
            XCTAssertTrue(output.enabled)
            XCTAssertNil(output.current)
            XCTAssertEqual(output.status,SoundFailure.route.message)
            XCTAssertEqual(output.feedbackSymbol,"exclamationmark.triangle")
            reply.fulfill()
        }
        driver.device += 1
        driver.level = 0.3
        await fulfillment(of:[reply],timeout:2)
        XCTAssertEqual(driver.writes,[.level(0.3)])
    }

    @MainActor func testStaleMuteAndMutedLevelNeverClaimSuccess() async {
        let driver = FeedbackOutput()
        let sound = OutputSound(driver:driver)
        sound.enabled = true
        sound.apply(0.8,from:driver.read()) { _ in XCTFail("Muted volume should not verify") }
        XCTAssertEqual(sound.status,"Muted • Unmute to adjust")
        let stale = driver.read()
        driver.level = 0.2
        sound.toggleMute(from:stale) { _ in XCTFail("Stale mute should not verify") }
        XCTAssertEqual(sound.status,SoundFailure.outside.message)
        XCTAssertEqual(sound.muteFeedback,sound.status)
        XCTAssertEqual(sound.feedbackSymbol,"exclamationmark.triangle")
        XCTAssertTrue(driver.writes.isEmpty)
    }

    @MainActor func testDisarmingDropsOldCallbackAndTimeoutFailsOnce() async {
        let driver = FeedbackOutput()
        let sound = OutputSound(driver:driver)
        sound.enabled = true
        sound.toggleMute(from:driver.read()) { _ in XCTFail("Callback belongs to a disabled session") }
        sound.enabled = false
        sound.enabled = true
        let reply = expectation(description:"Current request timed out")
        sound.toggleMute(from:driver.read()) { output in
            XCTAssertFalse(output.enabled)
            XCTAssertEqual(output.status,SoundFailure.unverified.message)
            XCTAssertEqual(output.feedbackSymbol,"exclamationmark.triangle")
            reply.fulfill()
        }
        await fulfillment(of:[reply],timeout:2)
        XCTAssertEqual(driver.writes,[.mute(false),.mute(false)])
    }
}
