import XCTest
@testable import Flow

final class DisplayLevelTests:XCTestCase {
    func testReadoutsReportActualLevelsIncludingMute() {
        XCTAssertEqual(LevelReadout.percent(0.05),"5%")
        XCTAssertEqual(LevelReadout.percent(0.546),"55%")
        XCTAssertEqual(LevelReadout.volume(0.5,muted:true),"Muted, 50%")
        XCTAssertEqual(LevelReadout.volume(0,muted:false),"0%")
        XCTAssertEqual(LevelReadout.percent(.nan),"Unavailable")
    }

    private let initial = ScreenLevel(display:11,value:0.5)

    func testStaleDisplayOrOutsideAdjustmentCancelsBeforeWrite() {
        let fixtures:[ScreenLevel?] = [
            nil, .init(display:0,value:0.5), .init(display:12,value:0.5),
            .init(display:11,value:0.501), .init(display:11,value:.nan), .init(display:11,value:1.1)
        ]
        for sample in fixtures {
            let driver = BrightnessDriver(read:{ sample },write:{ _,_ in XCTFail("Stale state wrote a level"); return true })
            let result = driver.apply(0.75,from:initial)
            XCTAssertEqual(result.level,sample?.valid == true ? sample : nil)
            XCTAssertFalse(result.note.contains("set to"))
        }
    }

    func testBoundsAndReportedValueComeFromReadback() {
        for (target,expected) in [(2.0,1.0),(-0.2,0.05),(0.7549,0.7549)] {
            var screen = initial
            var writes = 0
            let driver = BrightnessDriver(read:{ screen },write:{ value,display in
                writes += 1
                XCTAssertEqual(display,self.initial.display)
                XCTAssertEqual(value,expected)
                screen = ScreenLevel(display:display,value:value == 0.7549 ? 0.7551:value)
                return true
            })
            let result = driver.apply(target,from:initial)
            XCTAssertEqual(writes,1)
            XCTAssertEqual(result.level,screen)
            XCTAssertEqual(result.note,"Brightness set to \(Int((screen.value*100).rounded()))%")
        }
    }

    func testInvalidOrDuplicateTargetsSkipSetter() {
        let driver = BrightnessDriver(read:{ self.initial },write:{ _,_ in XCTFail(); return true })
        for target in [Double.nan,.infinity,-.infinity,initial.value] {
            XCTAssertEqual(driver.apply(target,from:initial).level,initial)
        }
    }

    func testFailedOrInconsistentReadbackNeverRetriesOrClaimsSuccess() {
        for scenario in 0..<5 {
            var screen:ScreenLevel? = initial
            var writes = 0
            let driver = BrightnessDriver(read:{ screen },write:{ level,id in
                writes += 1
                switch scenario {
                case 0: screen = nil
                case 1: screen = ScreenLevel(display:12,value:level)
                case 2: screen = ScreenLevel(display:id,value:.nan)
                case 3: screen = ScreenLevel(display:id,value:level)
                default: break // Setter accepted but the level stayed the same.
                }
                return scenario != 3
            })
            let result = driver.apply(0.75,from:initial)
            XCTAssertEqual(writes,1)
            XCTAssertEqual(result.level,screen?.valid == true ? screen : nil)
            XCTAssertFalse(result.note.contains("set to"))
        }
    }

    func testDragCoalescesChangesAndRejectsStaleRelease() {
        var edit = LevelEdit<ScreenLevel>()
        XCTAssertEqual(edit.change(0.6),0.6,"Keyboard adjustment")
        XCTAssertNil(edit.end(initial))
        edit.begin(initial)
        for value in 0...100 {
            XCTAssertNil(edit.change(Double(value)/100))
        }
        XCTAssertEqual(edit.end(initial),1)
        XCTAssertNil(edit.end(initial))
        for changed:ScreenLevel? in [nil,.init(display:12,value:0.5),.init(display:11,value:0.6)] {
            edit.begin(initial)
            XCTAssertNil(edit.change(0.9))
            XCTAssertNil(edit.end(changed))
            XCTAssertNil(edit.draft)
            XCTAssertFalse(edit.editing)
        }
        edit.begin(initial)
        XCTAssertNil(edit.change(0.8))
        edit.cancel()
        XCTAssertNil(edit.end(initial))
        XCTAssertNil(edit.change(.nan))
    }

    func testLiveSliderFollowsVerifiedReadbacksAndIgnoresLateCallbacks() {
        var edit = LevelEdit<ScreenLevel>()
        edit.begin(initial,live:true)
        let actual = ScreenLevel(display:11,value:0.611)
        var confirm: ((ScreenLevel) -> Void)?
        edit.update(0.61,current:initial) { level,source,verified in
            XCTAssertEqual(level,0.61)
            XCTAssertEqual(source,self.initial)
            confirm = verified
        }
        edit.update(0.7,current:initial) { _,_,_ in XCTFail("Wrote while unverified") }
        confirm?(actual)
        edit.update(0.8,current:actual) { _,source,verified in
            XCTAssertEqual(source,actual)
            confirm = verified
        }
        XCTAssertNil(edit.end(actual))
        edit.begin(initial,live:true)
        confirm?(actual)
        edit.update(0.62,current:initial) { _,_,verified in verified(actual) }
        edit.update(0.83,current:self.initial) { _,_,_ in XCTFail("Changed outside FLOW") }
        edit.update(0.84,current:actual) { _,_,_ in XCTFail("Rearmed cancelled drag") }
        XCTAssertNil(edit.end(actual))
        edit.begin(initial,live:false)
        edit.update(0.85,current:initial) { _,_,_ in XCTFail("Expected a draft") }
        XCTAssertEqual(edit.end(initial),0.85)
    }

    func testSoundDragRejectsChangedMuteAndSupportsNonDragEdits() {
        let audible = SoundSnapshot(device:7,property:1,value:0.5,muted:false,canMute:true)
        let muted = SoundSnapshot(device:7,property:1,value:0.5,muted:true,canMute:true)
        var edit = LevelEdit<SoundSnapshot>()
        edit.begin(audible)
        XCTAssertNil(edit.change(0.6))
        XCTAssertNil(edit.end(muted))
        XCTAssertEqual(edit.change(0.55),0.55)
        XCTAssertNil(edit.draft)
    }

    @MainActor func testWorkspacePracticeAndPauseBlockHardwareAndStaleStateRefreshes() async {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        var reads = 0
        let latest = ScreenLevel(display:11,value:0.6)
        let driver = BrightnessDriver(read:{ reads += 1; return latest },write:{ _,_ in XCTFail(); return false })
        m.light = initial
        m.runtime.running = true
        m.brightness(0.75,from:initial,driver:driver)
        m.runtime.running = false
        m.paused = true
        m.brightness(0.75,from:initial,driver:driver)
        XCTAssertEqual(reads,0)
        XCTAssertEqual(m.light,initial)
        m.paused = false
        m.brightness(0.75,from:initial,driver:driver)
        XCTAssertEqual(reads,1)
        XCTAssertEqual(m.light,latest)
        XCTAssertTrue(m.controlNote.contains("changed"))
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    func testAutomaticBrightnessDriftDoesNotInterruptASlide() {
        for (moved,display,allowed) in [(0.53,11,true),(0.47,11,true),(0.5625,11,false),(0.53,12,false)] as [(Double,UInt32,Bool)] {
            var screen = ScreenLevel(display:display,value:moved)
            var writes = 0
            let driver = BrightnessDriver(read:{ screen },write:{ value,id in
                writes += 1
                screen = ScreenLevel(display:id,value:value+0.005)
                return true
            })
            let result = driver.apply(0.75,from:initial,drift:BrightnessDriver.ambientDrift)
            XCTAssertEqual(result.verified,allowed)
            XCTAssertEqual(writes,allowed ? 1:0)
        }
        // An ignored write is still never reported as success.
        let stuck = BrightnessDriver(read:{ self.initial },write:{ _,_ in true })
        XCTAssertFalse(stuck.apply(0.5+1.0/64,from:initial,drift:BrightnessDriver.ambientDrift).verified)
    }
}
