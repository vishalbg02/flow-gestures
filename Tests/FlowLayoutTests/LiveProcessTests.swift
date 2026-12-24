#if DEBUG
import XCTest
import FlowCore
@testable import Flow

private final class LoopSound: SoundDriver {
    var level = 0.44
    var writes = [Double]()
    func read() throws -> SoundSnapshot {
        SoundSnapshot(device:1,property:2,value:level,muted:false,canMute:true)
    }
    func write(_ change:SoundChange, on output:SoundSnapshot) throws {
        guard case .level(let value) = change else { return XCTFail("Unexpected mute change") }
        writes.append(value)
        level = value
    }
}

/// Exercise the pipe, timer, token and Process callbacks with an isolated helper
/// and a memory-only sound output. No system gestures or audio writes.
@MainActor final class LiveProcessTests: XCTestCase {
    @MainActor private final class Harness {
        let owner: Workspace
        var now = 100.0
        var processes: [Process] = []
        var control: FileHandle?
        init(ready: Bool = true, sound: OutputSound? = nil, lesson: Bool = false, edge: Trigger = .right) {
            owner = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
                              initialConfig:.personal,sound:sound)
            owner.config.hud = false
            owner.config.haptics = false
            owner.input.testModifiers = .clear
            owner.input.testButton = false
            owner.input.simulatedClock = { [unowned self] in self.now }
            owner.input.configureTestProcess = { [unowned self] process, pipe in
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = ["-c", (ready ? "echo READY\n" : "") + """
                    while IFS= read -r command; do
                        case "$command" in
                            F*) echo "$command" ;;
                            rotate) exit 0 ;;
                            failure) exit 7 ;;
                            malformed) echo invalid ;;
                        esac
                    done
                    """]
                processes.append(process)
                control = pipe.fileHandleForWriting
            }
            if lesson {
                owner.page = .setup
                owner.lessonEdge = edge
                owner.input.testLessonFocus = true
                owner.startLesson()
            } else {
                owner.live = true
                owner.input.begin(owner)
            }
        }
        func send(_ command: String) throws {
            try XCTUnwrap(control).write(contentsOf: Data((command + "\n").utf8))
        }
        func wait(_ condition: () -> Bool, line: UInt = #line) async throws {
            for _ in 0..<300 {
                if condition() { return }
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            XCTAssertTrue(condition(), owner.liveNote, line: line)
            throw CocoaError(.fileReadUnknown)
        }
        func connected(_ count: Int) async throws {
            try await wait { self.processes.count == count && self.owner.liveNote == LiveInput.connectedNote }
            XCTAssertTrue(owner.live)
            XCTAssertFalse(owner.sound.enabled)
            XCTAssertFalse(owner.stabilize)
        }
    }

    private let controls = LiveTarget(foreground:"local.flow.studio",ownID:"local.flow.studio",dashboard:true,shown:"example.app")
    private let external = LiveTarget(foreground:"example.app",ownID:"local.flow.studio",dashboard:false,shown:"")

    func testLessonPipeNeverDispatchesAndStopsOnSuccessOrLossOfFocus() async throws {
        for (loseFocus,haptics) in [(false,true),(false,false),(true,true)] {
            let audio = LoopSound()
            let h = Harness(sound:OutputSound(driver:audio),lesson:true)
            defer { h.owner.endLive() }
            var pulses = [TouchCue]()
            h.owner.input.testPulse = { pulses.append($0) }
            h.owner.config.haptics = haptics
            try await h.wait { h.owner.input.lessonConnected }
            h.now = 101
            try await h.wait { h.owner.lesson.phase == .ready }
            try h.send("F 1 100.96 1 9 3 0.96 0.50 0")
            try h.send("F 2 100.97 1 9 4 0.88 0.50 0")
            try h.send("F 3 100.98 1 9 4 0.88 0.70 0")
            try await h.wait { h.owner.lesson.text.contains("Lift now") }
            XCTAssertEqual(pulses,haptics ? [.bend,.step] : [])
            if loseFocus { h.owner.input.testLessonFocus = false }
            try h.send("F 4 100.99 0 0 0 0 0 0")
            try await h.wait { !h.owner.lesson.running && !h.processes[0].isRunning }
            XCTAssertEqual(h.owner.lesson.phase,loseFocus ? .stopped:.success)
            XCTAssertFalse(h.owner.live || h.owner.sound.enabled || h.owner.stabilize)
            XCTAssertEqual(audio.writes,[])
            XCTAssertEqual(pulses,!haptics ? [] : loseFocus ? [.bend,.step] : [.bend,.step,.confirmed])
            XCTAssertTrue(h.owner.lastAction.isEmpty)
            XCTAssertNil(h.owner.lesson.point)
            XCTAssertNil(h.owner.picker)
        }
    }

    func testPracticeWithOptionAlreadyDownConfirmsEachTapWithoutActions() async throws {
        for enabled in [true,false] {
            let audio = LoopSound()
            let h = Harness(sound:OutputSound(driver:audio),lesson:true,edge:.media)
            defer { h.owner.endLive() }
            var cues = [TouchCue]()
            h.owner.input.testPulse = { cues.append($0) }
            h.owner.config.haptics = enabled
            h.owner.input.testModifiers = .one(.option)
            try await h.wait { h.owner.input.lessonConnected && h.owner.lessonKeyHeld }
            h.now = 103
            try await h.wait { h.owner.lesson.phase == .ready }
            try h.send("F 1 102.93 1 3 3 0.5 0.04 0")
            try h.send("F 2 102.99 0 0 0 0 0 0")
            try await h.wait { h.owner.lesson.text.contains("Tap again") }
            XCTAssertEqual(cues,enabled ? [.firstTap] : [])
            h.now = 103.2
            try h.send("F 3 103.13 1 4 3 0.5 0.04 0")
            try h.send("F 4 103.19 0 0 0 0 0 0")
            try await h.wait { h.owner.lesson.phase == .success }
            XCTAssertEqual(cues,enabled ? [.firstTap,.confirmed] : [])
            XCTAssertFalse(h.owner.lessonKeyHeld || h.owner.live || h.owner.sound.enabled)
            XCTAssertTrue(h.owner.lastAction.isEmpty && audio.writes.isEmpty)
        }
    }

    func testHapticPatternsAndLiveTurnFeedback() async throws {
        XCTAssertNotEqual(TouchCue.bend.pattern(style:nil),TouchCue.confirmed.pattern(style:nil))
        XCTAssertEqual(TouchCue.step.pattern(style:nil),.levelChange)
        let output = LoopSound()
        let h = Harness(sound:OutputSound(driver:output))
        defer { h.owner.endLive() }
        var cues = [TouchCue]()
        h.owner.input.testPulse = { cues.append($0) }
        h.owner.config.haptics = true
        try await h.connected(1)
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.96 1 9 3 0.96 0.50 0")
        try h.send("F 2 100.97 1 9 4 0.88 0.50 0")
        try h.send("F 3 100.98 1 9 4 0.88 0.70 0")
        try h.send("F 4 100.99 0 0 0 0 0 0")
        try await h.wait { h.owner.gestureHint?.contains("Sound") == true }
        // The next enabled gesture starts with a new touch.
        try await Task.sleep(for:.milliseconds(40))
        XCTAssertTrue(cues.isEmpty)
        h.owner.sound.enabled = true
        h.now = 102
        try h.send("F 5 101.96 1 9 3 0.96 0.50 0")
        try h.send("F 6 101.97 1 9 4 0.88 0.50 0")
        try h.send("F 7 101.98 1 9 4 0.88 0.70 0")
        try await h.wait { cues == [.bend,.step] }
        XCTAssertTrue(output.writes.isEmpty)
        // A slower change earns another tick. Several level changes delivered
        // together share one tick, while the final position still wins.
        h.now = 102.08
        try h.send("F 8 102.04 1 9 4 0.88 0.76 0")
        try h.send("F 9 102.05 1 9 4 0.88 0.81 0")
        try h.send("F 10 102.06 0 0 0 0 0 0")
        try await h.wait { output.writes.count == 1 }
        XCTAssertEqual(cues,[.bend,.step,.step])
        XCTAssertEqual(output.level,0.44 + 7.0/16.0,accuracy:0.00001)

        h.owner.config.haptics = false
        h.now = 103
        try h.send("F 11 102.96 1 9 3 0.96 0.50 0")
        try h.send("F 12 102.97 1 9 4 0.88 0.50 0")
        try h.send("F 13 102.98 1 9 4 0.88 0.30 0")
        try h.send("F 14 102.99 0 0 0 0 0 0")
        try await h.wait { output.writes.count == 2 }
        XCTAssertEqual(cues,[.bend,.step,.step])
    }

    func testRightTurnCommitsOnceOnLiftInControlsAndOutside() async throws {
        let output = LoopSound()
        let h = Harness(sound:OutputSound(driver:output))
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.96 1 9 3 0.96 0.50 0")
        try await h.wait { h.owner.gestureHint?.contains("Move left") == true }
        try h.send("F 2 100.97 1 9 4 0.88 0.50 0")
        try await h.wait { h.owner.gestureHint?.contains("Turn now") == true }
        try h.send("F 3 100.98 1 9 4 0.88 0.70 0")
        try await h.wait { h.owner.gestureHint?.contains("Lift to apply") == true }
        XCTAssertEqual(output.writes,[])
        try h.send("F 4 100.99 0 0 0 0 0 0")
        try await h.wait { output.writes.count == 1 }
        XCTAssertGreaterThan(output.level,0.44)
        XCTAssertTrue(h.owner.lastAction.contains("Right edge"))
        XCTAssertNil(h.owner.gestureHint)
        h.owner.input.testTarget = { [external] in external }
        h.now = 102
        try h.send("F 5 101.96 1 9 3 0.96 0.50 0")
        try h.send("F 6 101.97 1 9 4 0.88 0.50 0")
        try h.send("F 7 101.98 1 9 4 0.88 0.30 0")
        try h.send("F 8 101.99 1 9 5 0.88 0.30 0")
        try await h.wait { output.writes.count == 2 }
        XCTAssertEqual(output.level,0.44,accuracy:0.00001)
        XCTAssertNil(h.owner.gestureHint)
    }

    func testStraightSlideAndFocusSwitchNeverApply() async throws {
        let output = LoopSound()
        let h = Harness(sound:OutputSound(driver:output))
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.94 1 9 3 0.96 0.50 0")
        try h.send("F 2 100.95 1 9 4 0.96 0.70 0")
        try h.send("F 3 100.96 0 0 0 0 0 0")
        try await h.wait { h.owner.gestureHint?.contains("first") == true }
        try h.send("F 4 100.97 1 9 3 0.96 0.50 0")
        try h.send("F 5 100.98 1 9 4 0.88 0.50 0")
        try h.send("F 6 100.99 1 9 4 0.88 0.70 0")
        try await h.wait { h.owner.gestureHint?.contains("Lift to apply") == true }
        h.owner.input.testTarget = { [external] in external }
        try h.send("F 7 101.00 0 0 0 0 0 0")
        try h.send("malformed")
        try await h.wait { !h.owner.live }
        XCTAssertTrue(h.owner.liveNote.hasPrefix("Incomplete"))
        XCTAssertEqual(output.writes,[])
        XCTAssertTrue(h.owner.lastAction.isEmpty)
    }

    func testMissingPacketCancelsPreviewAndFreshTurnWorksWithoutRestart() async throws {
        let output = LoopSound()
        let h = Harness(sound:OutputSound(driver:output))
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.96 1 9 3 0.96 0.50 0")
        try h.send("F 2 100.97 1 9 4 0.88 0.50 0")
        try h.send("F 3 100.98 1 9 4 0.88 0.70 0")
        try await h.wait { h.owner.gestureHint?.contains("Lift to apply") == true }
        try h.send("F 5 100.99 0 0 0 0 0 0")
        try await h.wait { h.owner.liveNote.hasPrefix("Touch interrupted") }
        XCTAssertNil(h.owner.gestureHint)
        h.now = 102
        try h.send("F 6 101.96 1 9 4 0.88 0.80 0")
        try h.send("F 7 101.97 0 0 0 0 0 0")
        try await h.wait { h.owner.liveNote == LiveInput.connectedNote }
        XCTAssertEqual(output.writes,[])
        h.now = 103
        try h.send("F 8 102.96 1 9 3 0.96 0.50 0")
        try h.send("F 9 102.97 1 9 4 0.88 0.50 0")
        try h.send("F 10 102.98 1 9 4 0.88 0.70 0")
        try h.send("F 11 102.99 0 0 0 0 0 0")
        try await h.wait { output.writes.count == 1 }
        XCTAssertEqual(h.processes.count,1)
        try h.send("F 12 103.00 0 0 4 0 0 0")
        try await h.wait { !h.owner.live }
        XCTAssertFalse(h.owner.sound.enabled)
    }

    func testFocusAndTransientUIAreRequired() throws {
        XCTAssertEqual(try XCTUnwrap(controls).profileApp,try XCTUnwrap(external).profileApp)
        XCTAssertNotEqual(controls,external)
        for app in [nil,"","com.apple.loginwindow","local.flow.studio"] {
            XCTAssertNil(LiveTarget(foreground:app,ownID:"local.flow.studio",dashboard:false,shown:"example.app"))
        }
        let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        m.input.testTarget = { [controls] in controls }
        XCTAssertNil(m.liveTarget)
        m.live = true
        XCTAssertEqual(m.liveTarget,controls)
        m.menuPresented = true
        XCTAssertNil(m.liveTarget)
        m.menuPresented = false
        m.issue = "Review"
        XCTAssertNil(m.liveTarget)
        m.issue = nil
        m.paused = true
        XCTAssertNil(m.liveTarget)
    }

    func testSuccessiveRealPipeHandoffsAndStop() async throws {
        let h = Harness()
        defer { h.owner.endLive() }
        try await h.connected(1)
        for index in 1...3 {
            h.now += 615
            try h.send("rotate")
            try await h.connected(index + 1)
            XCTAssertFalse(h.processes[index - 1].isRunning)
            XCTAssertEqual(h.processes[index - 1].terminationStatus, 0)
        }
        h.owner.endLive()
        try await h.wait { h.processes.allSatisfy { !$0.isRunning } }
        XCTAssertEqual(h.processes.count, 4)
        XCTAssertEqual(h.owner.liveNote, "Off")
    }

    func testUnexpectedExitAndBadInputCannotReconnect() async throws {
        for command in ["rotate", "failure", "malformed"] {
            let h = Harness()
            defer { h.owner.endLive() }
            try await h.connected(1)
            h.now += command == "failure" ? 615 : 1
            try h.send(command)
            try await h.wait { !h.owner.live && !h.processes[0].isRunning }
            XCTAssertEqual(h.processes.count, 1)
            XCTAssertTrue(h.owner.liveNote.hasPrefix(command == "malformed" ? "Incomplete" : "Gesture input ended"))
        }
    }

    func testNoHandshakeClosesControlPipe() async throws {
        let h = Harness(ready: false)
        defer { h.owner.endLive() }
        h.now += 4
        try await h.wait { !h.owner.live && !h.processes[0].isRunning }
        XCTAssertTrue(h.owner.liveNote.hasPrefix("Trackpad did not respond"))
        XCTAssertEqual(h.processes.count, 1)
    }

    func testStoppingAndRestartingDropsLateEOF() async throws {
        let h = Harness()
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.endLive()
        h.owner.live = true
        h.owner.input.begin(h.owner)
        try await h.connected(2)
        try await h.wait { !h.processes[0].isRunning }
        XCTAssertTrue(h.owner.live)
        XCTAssertTrue(h.processes[1].isRunning)
    }
}
#endif
