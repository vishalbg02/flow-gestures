import XCTest
import SwiftUI
import FlowCore
@testable import Flow

final class FlowPadTests: XCTestCase {
    private let available = [true,false,true,true,false]

    func testOnlyFreshPressAndReleaseInsidePadCanLeaveAChoice() {
        var pad = FlowPadSelection()
        func send(_ input:FlowPadSelection.Input) { pad.apply(input,available:available) }
        send(.drag(0.55))
        send(.release(0.55))
        XCTAssertNil(pad.index)
        send(.begin(0))
        XCTAssertEqual(pad.index,0)
        send(.drag(0.45))
        XCTAssertEqual(pad.index,2)
        XCTAssertNil(pad.confirmedIndex)
        send(.step(forward:true))
        send(.number(4))
        XCTAssertEqual(pad.index,2)
        send(.release(0.61))
        XCTAssertEqual(pad.confirmedIndex,3)
        send(.begin(0.22))
        send(.release(0.22))
        XCTAssertNil(pad.confirmedIndex)
        send(.begin(0.4))
        send(.cancel)
        send(.drag(0.1))
        send(.release(0.1))
        XCTAssertNil(pad.confirmedIndex)
        for x:CGFloat? in [nil,-0.1,1,.infinity,.nan] {
            send(.begin(0.55))
            send(.release(x))
            XCTAssertNil(pad.index)
        }
    }

    func testKeyboardSkipsMissingItemsButKeepsRowNumbersStable() {
        var pad = FlowPadSelection()
        for (key,expected) in [(KeyEquivalent.upArrow,3),(.rightArrow,0),(.downArrow,2),
                               (.leftArrow,0),("4",3),("1",0)] {
            let step = FlowPadSelection.key(key,modifiers:[])!
            pad.apply(step,available:available)
            XCTAssertEqual(pad.confirmedIndex,expected)
        }
        for n in [0,2,5,6,Int.min,Int.max] {
            pad.apply(.number(1),available:available)
            pad.apply(.number(n),available:available)
            XCTAssertNil(pad.confirmedIndex)
        }
        XCTAssertNil(FlowPadSelection.key(.return,modifiers:[]))
        XCTAssertNil(FlowPadSelection.key(.escape,modifiers:[]))
        XCTAssertNil(FlowPadSelection.key("1",modifiers:.command))
        XCTAssertNil(FlowPadSelection.key(.upArrow,modifiers:[.option,.control]))
    }

    func testEveryTwoToFiveRowAvailabilityPatternKeepsPadAndNumbersAligned() {
        for count in 2...5 {
            for mask in 0..<(1 << count) {
                let enabled = (0..<count).map { mask & (1 << $0) != 0 }
                var pad = FlowPadSelection()
                for row in 0..<count {
                    let x = (CGFloat(row) + 0.5) / CGFloat(count)
                    let expected = enabled[row] ? row : nil
                    pad.apply(.begin(x),available:enabled)
                    XCTAssertNil(pad.confirmedIndex)
                    pad.apply(.release(x),available:enabled)
                    XCTAssertEqual(pad.confirmedIndex,expected)
                    pad.apply(.number(row+1),available:enabled)
                    XCTAssertEqual(pad.confirmedIndex,expected)
                }
                pad.apply(.cancel,available:enabled)
                let valid = enabled.indices.filter { enabled[$0] }
                for row in valid + valid {
                    pad.apply(.step(forward:true),available:enabled)
                    XCTAssertEqual(pad.confirmedIndex,row)
                }
            }
        }
    }

    func testWheelRequiresLocalBeginAndSuppressesMomentumAndRepeats() {
        var wheel = FlowPadWheel()
        func move(_ y:Double, _ phase:NSEvent.Phase, inside:Bool = true,
                  momentum:Bool = false, precise:Bool = true) -> FlowPadSelection.Input? {
            wheel.step(dx:0,dy:y,phase:phase,momentum:momentum,precise:precise,inside:inside)
        }
        XCTAssertNil(move(-80,.began,inside:false))
        XCTAssertNil(move(-80,.changed))
        XCTAssertNil(move(-10,.began))
        XCTAssertEqual(move(-4,.changed),.step(forward:true))
        XCTAssertNil(move(-80,.changed))
        XCTAssertNil(move(-80,.ended))
        XCTAssertNil(move(-80,.began,momentum:true))
        XCTAssertNil(move(80,.changed))
        XCTAssertNil(move(80,[]))
        XCTAssertEqual(move(80,.began),.step(forward:false))
        XCTAssertEqual(move(0,.cancelled),.cancel)
        XCTAssertNil(move(80,.changed))
        XCTAssertEqual(move(-1,[],precise:false),.step(forward:true))
        XCTAssertEqual(move(1,[],precise:false),.step(forward:false))
    }

    @MainActor func testStaleInputCannotChooseOrCancelAnIdenticalReopening() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file)
        m.openDestination = { _ in XCTFail("Unexpected launch"); return false }
        let site = Tool("Site","https://example.org")
        m.config.profiles[0].tools = [site,Tool("Second","https://example.com")]
        let match = m.config.resolve(.shortcut,app:"*")
        m.picker = match
        let first = try XCTUnwrap(m.pickerID)
        m.cancelPicker(first)
        XCTAssertNil(m.pickerID)
        m.picker = match
        let next = try XCTUnwrap(m.pickerID)
        XCTAssertNotEqual(first,next)
        m.choosePicker(site,session:first)
        m.cancelPicker(first)
        XCTAssertEqual(m.pickerID,next)
        XCTAssertNil(m.toolReview)
        m.choosePicker(site,session:next)
        let review = try XCTUnwrap(m.toolReview)
        m.cancelPicker(next)
        XCTAssertNil(m.toolReview)
        m.confirmTool(review)
        XCTAssertNil(m.picker)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}
