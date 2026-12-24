import AppKit
import XCTest
@testable import Flow

private final class StripDriver: SoundDriver {
    var value = 0.5
    var device: UInt32 = 7
    var writes = [SoundChange]()
    var muted = false
    var delayed = false
    var rounding = 0.0
    func read() throws -> SoundSnapshot {
        SoundSnapshot(device:device,property:1,value:value,muted:muted,canMute:true)
    }
    func write(_ change: SoundChange, on output: SoundSnapshot) throws {
        guard !muted, output.device == device, case .level(let level) = change else {
            XCTFail("Unexpected command"); return
        }
        if !delayed { value = level + rounding }
        writes.append(change)
    }
}

final class VolumeStripTests: XCTestCase {
    func testScrollMustStartInsideAndMomentumNeverSteps() {
        var wheel = StripWheel()
        func nudge(_ phase: NSEvent.Phase, x: Double = 0, y: Double = 18, inside: Bool = true,
                   momentum: Bool = false, precise: Bool = true) -> Int {
            wheel.step(dx:x,dy:y,phase:phase,momentum:momentum,precise:precise,inside:inside)
        }
        XCTAssertEqual(nudge(.changed),0)
        XCTAssertEqual(nudge([]),0)
        XCTAssertEqual(nudge(.began,y:3),0)
        XCTAssertEqual(nudge([]),0)
        XCTAssertEqual(nudge(.changed),0)
        XCTAssertEqual(nudge(.began,inside:false),0)
        XCTAssertEqual(nudge(.changed),0)
        XCTAssertEqual(nudge(.began,y:4),0)
        XCTAssertEqual(nudge(.changed,y:9),1)
        XCTAssertEqual(nudge(.changed,x:25),0)
        XCTAssertEqual(nudge(.ended),0)
        XCTAssertEqual(nudge(.changed,momentum:true),0)
        XCTAssertEqual(nudge([],momentum:true,precise:false),0)
        XCTAssertEqual(nudge([],y:-1,precise:false),-1)
    }

    @MainActor func testLockAndFocusLossRejectInput() async {
        let m = Workspace(file:URL.temporaryDirectory.appending(path:UUID().uuidString))
        let driver = StripDriver(), strip = m.volumeStrip
        let sound = OutputSound(driver:driver)
        XCTAssertFalse(m.sound.enabled)
        XCTAssertTrue(m.acceptsBackgroundGestures)
        XCTAssertFalse(strip.visible)
        sound.enabled = true
        XCTAssertTrue(strip.begin(sound,applyOnLift:true,permitted:{true}))
        XCTAssertFalse(m.acceptsBackgroundGestures)
        strip.arrow(126,focused:false,modified:false,repeating:false)
        strip.arrow(126,focused:true,modified:true,repeating:false)
        strip.arrow(126,focused:true,modified:false,repeating:true)
        strip.beginDrag()
        strip.drag(-20,height:200,finished:false)
        strip.cancelDrag()
        strip.drag(-20,height:200,finished:true)
        XCTAssertTrue(driver.writes.isEmpty)
        strip.arrow(126,focused:true,modified:false,repeating:false)
        XCTAssertEqual(driver.writes,[.level(0.5+1.0/64)])
        m.endLive("Stopped on lock")
        XCTAssertTrue(m.acceptsBackgroundGestures)
        XCTAssertFalse(strip.visible)
        XCTAssertFalse(m.sound.enabled)
        strip.arrow(125,focused:true,modified:false,repeating:false)
        XCTAssertEqual(driver.writes.count,1)
    }

    @MainActor func testLiveDragUsesOriginalPositionAndVerifiedReadbackWithoutRepeatingOnRelease() async {
        let driver = StripDriver(), strip = VolumeStrip()
        let sound = OutputSound(driver:driver)
        driver.rounding = 0.001
        sound.enabled = true
        XCTAssertTrue(strip.begin(sound,permitted:{true}))
        strip.beginDrag()
        XCTAssertTrue(driver.writes.isEmpty)
        strip.drag(-20,height:200,finished:false)
        XCTAssertEqual(driver.writes,[.level(0.6)])
        strip.nudge(-1)
        strip.drag(-20,height:200,finished:false)
        strip.drag(-50,height:200,finished:false)
        strip.drag(25,height:200,finished:false)
        XCTAssertEqual(driver.writes,[.level(0.6),.level(0.75),.level(0.375)])
        strip.drag(25,height:200,finished:true)
        XCTAssertNil(strip.draft)
        XCTAssertEqual(driver.writes.count,3)
    }

    @MainActor func testLiveDragKeepsLastLevelAndRequiresANewPressAfterCancellation() async {
        for scenario in 0...5 {
            let driver = StripDriver(), strip = VolumeStrip()
            let sound = OutputSound(driver:driver)
            var allowed = true
            sound.enabled = true
            XCTAssertTrue(strip.begin(sound,permitted:{allowed}))
            strip.beginDrag()
            strip.drag(-20,height:200,finished:false)
            switch scenario {
            case 0: strip.cancelDrag()
            case 1: driver.device = 8
            case 2: driver.muted = true
            case 3: driver.value = 0.61
            case 4: allowed = false
            default:
                driver.value = 0.4
                sound.refresh()
                driver.value = 0.6
                sound.refresh()
            }
            strip.drag(-40,height:200,finished:false)
            XCTAssertNil(strip.draft)
            allowed = true
            strip.drag(-50,height:200,finished:true)
            XCTAssertEqual(driver.writes,[.level(0.6)])
            XCTAssertEqual(driver.value,scenario == 3 ? 0.61 : 0.6)
        }
    }

    @MainActor func testSlowReadbackCannotQueueAWriteOrReviveAFinishedDrag() async throws {
        for finish in [false,true] {
            let driver = StripDriver(), strip = VolumeStrip()
            let sound = OutputSound(driver:driver)
            driver.delayed = true
            sound.enabled = true
            XCTAssertTrue(strip.begin(sound,permitted:{true}))
            strip.beginDrag()
            strip.drag(-20,height:200,finished:false)
            XCTAssertTrue(sound.pending)
            strip.drag(-30,height:200,finished:finish)
            driver.value = 0.6
            driver.delayed = false
            for _ in 0..<100 where sound.pending { try await Task.sleep(for:.milliseconds(10)) }
            XCTAssertFalse(sound.pending)
            XCTAssertEqual(driver.writes,[.level(0.6)])
            strip.drag(-50,height:200,finished:true)
            XCTAssertEqual(driver.writes,finish ? [.level(0.6)] : [.level(0.6),.level(0.75)])
        }
    }

    @MainActor func testSessionStartAndOnLiftPreviewNeverWrite() async {
        let driver = StripDriver(), strip = VolumeStrip()
        let sound = OutputSound(driver:driver)
        XCTAssertFalse(strip.begin(sound,permitted:{true}))
        sound.enabled = true
        XCTAssertFalse(strip.begin(sound,permitted:{false}))
        XCTAssertTrue(strip.begin(sound,applyOnLift:true,permitted:{true}))
        strip.beginDrag()
        strip.drag(-50,height:200,finished:false)
        XCTAssertEqual(strip.draft,0.75)
        strip.nudge(1)
        XCTAssertTrue(driver.writes.isEmpty)
        strip.drag(-50,height:200,finished:true)
        XCTAssertEqual(driver.writes,[.level(0.75)])
        strip.nudge(-1)
        XCTAssertEqual(driver.value,0.75-1.0/64)
        strip.nudge(1)
        XCTAssertEqual(driver.value,0.75)
        strip.close()
        strip.nudge(1)
        XCTAssertEqual(driver.writes.count,3)
    }

    @MainActor func testCancelledDragRequiresNewPressEvenAfterReentryOrVolumeRestore() async {
        for scenario in 0...3 {
            let driver = StripDriver(), strip = VolumeStrip()
            let sound = OutputSound(driver:driver)
            sound.enabled = true
            XCTAssertTrue(strip.begin(sound,applyOnLift:true,permitted:{true}))
            strip.beginDrag()
            strip.drag(-20,height:200,finished:false)
            XCTAssertNotNil(strip.draft)
            switch scenario {
            case 0: strip.cancelDrag()
            case 1: strip.drag(.nan,height:200,finished:false)
            case 2:
                driver.value = 0.6
                sound.refresh()
                driver.value = 0.5
                sound.refresh()
            default:
                strip.close()
                XCTAssertTrue(strip.begin(sound,applyOnLift:true,permitted:{true}))
            }
            XCTAssertNil(strip.draft)
            strip.drag(-30,height:200,finished:false)
            XCTAssertNil(strip.draft)
            strip.drag(-50,height:200,finished:true)
            XCTAssertTrue(driver.writes.isEmpty)
            strip.beginDrag()
            strip.drag(-50,height:200,finished:true)
            XCTAssertEqual(driver.writes,[.level(0.75)])
        }
    }

    @MainActor func testPlacementStaysWithinNegativeOriginVisibleArea() async {
        let visible = NSRect(x:-1650,y:-300,width:1560,height:960)
        let placement = VolumeStrip.placement(in:visible)
        XCTAssertEqual(placement,NSRect(x:-212,y:3,width:104,height:354))
        XCTAssertEqual(VolumeStrip.placement(in:NSRect(x:20,y:40,width:134,height:284)),
                       NSRect(x:32,y:52,width:104,height:260))
        XCTAssertNil(VolumeStrip.placement(in:NSRect(x:0,y:0,width:133,height:600)))
        XCTAssertNil(VolumeStrip.placement(in:NSRect(x:0,y:0,width:1024,height:283)))
    }

    @MainActor func testChangedRouteMutedOutsideEditsAndStopCancelDrag() async {
        for scenario in 0...5 {
            let driver = StripDriver(), strip = VolumeStrip()
            let sound = OutputSound(driver:driver)
            var allowed = true
            sound.enabled = true
            XCTAssertTrue(strip.begin(sound,applyOnLift:true,permitted:{allowed}))
            strip.beginDrag()
            strip.drag(-20,height:200,finished:false)
            switch scenario {
            case 0: driver.device = 9
            case 1: driver.muted = true
            case 2: driver.value = 0.61
            case 3: allowed = false
            case 4: sound.enabled = false
            default: strip.close()
            }
            strip.drag(-50,height:200,finished:true)
            XCTAssertTrue(driver.writes.isEmpty)
            XCTAssertNil(strip.draft)
            if [0,4,5].contains(scenario) { XCTAssertFalse(strip.visible) }
        }
    }
}
