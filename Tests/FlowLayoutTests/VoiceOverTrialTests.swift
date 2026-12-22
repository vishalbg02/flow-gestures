import XCTest
@testable import Flow

final class VoiceOverTrialTests: XCTestCase {
    func testNeedsScreenReaderAdjustmentAndExplicitConfirmation() {
        var trial = VoiceOverTrial()
        trial.changed(enabled:true)
        XCTAssertEqual(trial.stage,.idle)
        trial.start(enabled:false)
        trial.adjust(6)
        trial.answer(heard:true)
        XCTAssertEqual(trial.stage,.waiting)
        trial.changed(enabled:true)
        trial.answer(heard:true)
        XCTAssertEqual(trial.stage,.listen)
        trial.adjust(6)
        XCTAssertEqual(trial.stage,.confirm)
        trial.adjust(5)
        XCTAssertEqual(trial.stage,.listen)
        trial.adjust(4)
        trial.answer(heard:true)
        XCTAssertEqual(trial.stage,.heard)
        trial.changed(enabled:false)
        XCTAssertEqual(trial.amount,4)
        XCTAssertEqual(trial.stage,.heard)
    }

    func testSwitchingOffInvalidatesPendingAnswerAndRetryResetsSample() {
        var trial = VoiceOverTrial()
        trial.start(enabled:true)
        trial.adjust(.nan)
        XCTAssertEqual(trial.stage,.listen)
        trial.adjust(11)
        XCTAssertEqual(trial.amount,10)
        trial.changed(enabled:false)
        trial.answer(heard:true)
        XCTAssertEqual(trial.stage,.waiting)
        trial.changed(enabled:true)
        XCTAssertEqual(trial.amount,5)
        trial.adjust(-1)
        XCTAssertEqual(trial.amount,0)
        trial.answer(heard:false)
        XCTAssertEqual(trial.stage,.retry)
        trial.start(enabled:true)
        XCTAssertEqual(trial.amount,5)
        XCTAssertEqual(trial.stage,.listen)
    }
}
