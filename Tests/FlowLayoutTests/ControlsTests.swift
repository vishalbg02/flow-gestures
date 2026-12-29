import SwiftUI
import XCTest
import FlowCore
@testable import Flow

final class ControlsTests: XCTestCase {
    func testPracticeAndEditorPreventLiveStart() async {
        await MainActor.run {
            let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
            XCTAssertFalse(m.live)
            m.runtime.running = true
            m.enableLive()
            XCTAssertFalse(m.live)
            m.runtime.running = false
            m.edit(tools:true)
            m.enableLive()
            XCTAssertFalse(m.live)
            XCTAssertEqual(m.editorTab,1)
            m.draft = nil
            XCTAssertEqual(m.editorTab,0)
            m.paused = true
            m.enableLive()
            XCTAssertFalse(m.live)
        }
    }
    func testPinAndPauseResetToolsWithoutChangingSettings() async {
        await MainActor.run {
            let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
            let old = m.config
            m.pinned = "com.apple.Safari"
            let rule = m.config.resolve(.shortcut,app:"com.apple.finder",pinned:m.pinned)
            XCTAssertEqual(rule.tools.map(\.title),["Notes","Calculator"])
            m.picker = rule
            m.togglePause()
            XCTAssertNil(m.picker)
            XCTAssertEqual(m.config,old)
            XCTAssertFalse(m.live)
        }
    }
    func testLegacyShortcutAndTurnCaption() async {
        var c = Config()
        c.update(.bottom,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
        XCTAssertEqual(LiveRoute(.media,config:c,app:"*",pinned:nil).instruction,"Tap twice")
        XCTAssertEqual(LiveRoute(.bottom,config:c,app:"*",pinned:nil).instruction,"Slide only")
    }
    @MainActor func testSliderClampsSnapsAndRejectsInvalidValues() {
        XCTAssertEqual(FlowSlider.fit(-1,in:0.05...1,step:nil),0.05)
        XCTAssertEqual(FlowSlider.fit(2,in:0.05...1,step:nil),1)
        XCTAssertEqual(FlowSlider.fit(0.437,in:0...1,step:nil),0.437)
        XCTAssertEqual(FlowSlider.fit(0.437,in:0...1,step:0.25),0.5)
        XCTAssertEqual(FlowSlider.fit(0.98,in:0...0.9,step:0.4),0.8,accuracy:1e-9)
        for value in [Double.nan,.infinity,-.infinity] { XCTAssertEqual(FlowSlider.fit(value,in:0.05...1,step:nil),0.05) }
    }
    @MainActor func testGestureExampleEndsAtRestAndTapsFitTheDoubleTapWindow() {
        for (taps,turn) in [(true,false),(false,true),(false,false)] {
            let pass = WelcomeTrackpad.pass(taps:taps,turn:turn)
            var last = -1.0
            for i in 0..<100 {
                let step = WelcomeTrackpad.step(pass*Double(i)/100,taps:taps,turn:turn)
                XCTAssertGreaterThanOrEqual(step,last); last = step
            }
            XCTAssertEqual(WelcomeTrackpad.step(pass*2,taps:taps,turn:turn),40)
        }
        // Pulses begin at steps 5 and 14 of 40.
        XCTAssertLessThan(WelcomeTrackpad.pass(taps:true,turn:false)*9/40,0.45)
    }
}

/// Real mouse events in an offscreen window. Nothing here reaches the Mac's levels.
final class FlowSliderTests: XCTestCase {
    @MainActor private final class Log: ObservableObject {
        @Published var value = 0.5
        @Published var enabled = true
        var events = [String]()
    }
    private struct Probe: View {
        @ObservedObject var log: Log
        var body: some View {
            FlowSlider(label:"Level",value:Binding(get:{ log.value },set:{ log.value = $0; log.events.append("set") }),
                       onEditingChanged:{ log.events.append($0 ? "begin":"end") },onCancel:{ log.events.append("cancel") })
                .disabled(!log.enabled).frame(width:200,height:40)
        }
    }
    @MainActor private func run(rtl:Bool = false,_ steps:(Log,(NSEvent.EventType,CGFloat) async throws -> Void) async throws -> Void) async throws {
        _ = NSApplication.shared
        let log = Log()
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:200,height:40),styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = NSHostingView(rootView:Probe(log:log).environment(\.layoutDirection,rtl ? .rightToLeft:.leftToRight))
        // SwiftUI gestures need a window that is ordered in. Keep it invisible and off screen.
        window.isReleasedWhenClosed = false; window.alphaValue = 0
        window.setFrameOrigin(NSPoint(x:-9000,y:-9000)); window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil }
        window.contentView?.layoutSubtreeIfNeeded()
        try await Task.sleep(for:.milliseconds(60))
        try await steps(log) { kind,x in
            let event = try XCTUnwrap(NSEvent.mouseEvent(with:kind,location:CGPoint(x:x,y:20),modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                                                         windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1))
            window.sendEvent(event)
            try await Task.sleep(for:.milliseconds(60))
        }
    }

    @MainActor func testDragReportsOneEditAndKeepsTheGrabPoint() async throws {
        try await run { log,send in
            try await send(.leftMouseDown,104)
            XCTAssertEqual(log.value,0.5,accuracy:0.001)
            try await send(.leftMouseDragged,144)
            XCTAssertEqual(log.value,0.7,accuracy:0.01)
            try await send(.leftMouseUp,144)
            XCTAssertEqual(log.events.first,"begin")
            XCTAssertEqual(log.events.last,"end")
            XCTAssertEqual(log.events.filter { $0 != "set" },["begin","end"])
        }
    }
    @MainActor func testTrackClickJumpsAndMirrorsInRightToLeft() async throws {
        for rtl in [false,true] {
            try await run(rtl:rtl) { log,send in
                try await send(.leftMouseDown,40)
                try await send(.leftMouseUp,40)
                XCTAssertEqual(log.value,rtl ? 0.8:0.2,accuracy:0.01)
            }
        }
    }
    @MainActor func testDisablingDuringADragCancelsAndIgnoresTheRest() async throws {
        try await run { log,send in
            try await send(.leftMouseDown,100)
            log.enabled = false
            try await Task.sleep(for:.milliseconds(60))
            let level = log.value
            log.enabled = true
            try await Task.sleep(for:.milliseconds(60))
            try await send(.leftMouseDragged,180)
            try await send(.leftMouseUp,180)
            XCTAssertEqual(log.value,level)
            XCTAssertEqual(log.events.filter { $0 != "set" },["begin","cancel"])
        }
    }
}
