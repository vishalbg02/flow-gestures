#if DEBUG
import XCTest
import FlowCore
@testable import Flow

private final class LoopSound: SoundDriver {
    var level = 0.44
    var delayed = false
    var muted = false
    var mutes = false
    var writes = [Double]()
    func read() throws -> SoundSnapshot {
        SoundSnapshot(device:1,property:2,value:level,muted:muted,canMute:true)
    }
    func write(_ change:SoundChange, on output:SoundSnapshot) throws {
        guard case .level(let value) = change else {
            if mutes { muted.toggle() } else { XCTFail("Unexpected mute change") }
            return
        }
        writes.append(value)
        if !delayed { level = value }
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
        init(ready: Bool = true, sound: OutputSound? = nil, lesson: Bool = false, edge: Trigger = .right, slowStop: Bool = false, preferences: UserDefaults? = nil) {
            owner = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
                              initialConfig:.personal,sound:sound,preferences:preferences)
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
                            congested) exit 8 ;;
                            lost) exit 9 ;;
                            nopad) exit 4 ;;
                            killed) kill -9 $$ ;;
                            malformed) echo invalid ;;
                        esac
                    done
                    """ + (slowStop ? "\nsleep 0.2" : "")]
                XCTAssertFalse(processes.contains(where:{ $0.isRunning }), "Overlapping helper launches")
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
        func connected(_ count: Int, sound: Bool = false) async throws {
            try await wait { self.processes.count == count && self.owner.liveNote == LiveInput.connectedNote }
            XCTAssertTrue(owner.live)
            XCTAssertEqual(owner.sound.enabled,sound)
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

    func testCalibrationPipeMeasuresThreeSlidesWithoutActionsAndDropsAnInterruptedOne() async throws {
        let audio = LoopSound()
        let h = Harness(sound:OutputSound(driver:audio),lesson:true)
        defer { h.owner.endLive() }
        h.owner.stopLesson()
        h.owner.startLesson(calibrating:true)
        try await h.wait { h.owner.input.lessonConnected }
        let before = h.owner.config
        h.now = 101
        try await h.wait { h.owner.lesson.text.contains("Slide 1 of 3") }
        var frame = 0
        func send(_ time: Double, _ x: Double, _ y: Double, down: Bool = true) throws {
            frame += 1
            try h.send("F \(frame) \(time) \(down ? "1 9 \(frame == 1 ? 3:4) \(x) \(y) 0" : "0 0 0 0 0 0")")
        }
        for stroke in 0..<4 {
            let time = 101 + Double(stroke)
            h.now = time
            try send(time-0.08,0.96,0.45)
            try send(time-0.06,0.88,0.45)
            try send(time-0.04,0.88,0.70)
            try await h.wait { h.owner.lesson.text.contains("full slide") }
            if stroke == 1 {
                // The contact stalls. Its late lift must not be measured.
                h.now = time + 0.2
                try await h.wait { h.owner.lesson.phase == .retry }
                h.now = time + 0.25
                try send(time+0.23,0,0,down:false)
                try await Task.sleep(for:.milliseconds(60))
                continue
            }
            try send(time-0.02,0,0,down:false)
            let next = stroke == 0 ? "Slide 2 of 3" : stroke == 2 ? "Slide 3 of 3" : "150%"
            try await h.wait { h.owner.lesson.text.contains(next) }
        }
        XCTAssertEqual(h.owner.lesson.phase,.success)
        XCTAssertEqual(h.owner.lesson.calibration?.suggestion,1.5)
        XCTAssertEqual(h.owner.config,before)
        XCTAssertFalse(h.owner.live || h.owner.sound.enabled || h.owner.stabilize)
        XCTAssertTrue(audio.writes.isEmpty && h.owner.lastAction.isEmpty)
    }

    func testPracticePipeAcceptsOptionHeldOverTenSecondsOnBothHorizontalEdges() async throws {
        for edge in [Trigger.top,.bottom] {
            let audio = LoopSound()
            let h = Harness(sound:OutputSound(driver:audio),lesson:true,edge:edge)
            defer { h.owner.endLive() }
            h.owner.input.testModifiers = .one(.option)
            try await h.wait { h.owner.input.lessonConnected && h.owner.lessonKeyHeld }
            h.now = 111
            try await h.wait { h.owner.lesson.phase == .ready }
            let start = edge == .top ? 0.96 : 0.04
            let inside = edge == .top ? 0.87 : 0.13
            try h.send("F 1 110.93 1 9 3 0.50 \(start) 0")
            try h.send("F 2 110.95 1 9 4 0.50 \(inside) 0")
            try h.send("F 3 110.97 1 9 4 0.72 \(inside) 0")
            try await h.wait { h.owner.lesson.text.contains("Lift now") }
            try h.send("F 4 110.99 0 0 0 0 0 0")
            try await h.wait { h.owner.lesson.phase == .success }
            XCTAssertFalse(h.owner.lessonKeyHeld || h.owner.live || h.owner.sound.enabled)
            XCTAssertTrue(h.owner.lastAction.isEmpty && audio.writes.isEmpty)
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
        XCTAssertEqual(output.writes.count,1)
        XCTAssertEqual(output.level,0.68,accuracy:0.00001)
        // A slower change earns another tick. Several level changes delivered
        // together share one tick, while the final position still wins.
        h.now = 102.08
        try h.send("F 8 102.04 1 9 4 0.88 0.76 0")
        try h.send("F 9 102.05 1 9 4 0.88 0.81 0")
        try h.send("F 10 102.06 0 0 0 0 0 0")
        try await h.wait { output.writes.count == 3 }
        XCTAssertEqual(cues,[.bend,.step,.step])
        XCTAssertEqual(output.level,0.85,accuracy:0.00001)

        h.owner.config.haptics = false
        h.now = 103
        try h.send("F 11 102.96 1 9 3 0.96 0.50 0")
        try h.send("F 12 102.97 1 9 4 0.88 0.50 0")
        try h.send("F 13 102.98 1 9 4 0.88 0.30 0")
        try h.send("F 14 102.99 0 0 0 0 0 0")
        try await h.wait { output.writes.count == 4 }
        XCTAssertEqual(cues,[.bend,.step,.step])
    }

    func testLiveVolumeTracksOriginalLevelAcrossReversalAndClamps() async throws {
        let output = LoopSound()
        let h = Harness(sound:OutputSound(driver:output))
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [external] in external }
        h.now = 101
        try h.send("F 1 100.92 1 9 3 0.96 0.50 0")
        try h.send("F 2 100.93 1 9 4 0.88 0.50 0")
        try h.send("F 3 100.94 1 9 4 0.88 0.60 0")
        try h.send("F 4 100.95 1 9 4 0.88 0.70 0")
        try await h.wait { output.writes.count == 1 }
        XCTAssertEqual(output.level,0.68,accuracy:0.0001)
        try h.send("F 5 100.96 1 9 4 0.88 0.71 0")
        try h.send("F 6 100.97 1 9 4 0.88 0.97 0")
        try h.send("F 7 100.98 1 9 4 0.88 0.99 0")
        try h.send("F 8 100.99 1 9 4 0.88 0.53 0")
        try h.send("F 9 101.00 1 9 4 0.88 0.50 0")
        try await h.wait { output.level == 0.44 }
        XCTAssertEqual(output.writes,[0.68,0.71,1,0.44])
        h.now = 101.08
        try h.send("F 10 101.03 1 9 4 0.88 0.30 0")
        try await h.wait { output.writes.count == 5 }
        XCTAssertEqual(output.level,0.20,accuracy:0.0001)
        try h.send("F 11 101.04 0 0 0 0 0 0")
        try h.send("malformed")
        try await h.wait { !h.owner.live }
        XCTAssertEqual(output.writes.count,5)
    }

    func testRemovingTheOnlyTrackpadExplainsWhatToConnect() async throws {
        let h = Harness(ready:false)
        defer { h.owner.endLive() }
        try await h.wait { h.processes.count == 1 }
        try h.send("nopad")
        try await h.wait { !h.owner.live }
        XCTAssertEqual(h.owner.liveNote,"No trackpad found. Connect one, then turn on gestures.")
    }

    func testSlideStaysOnItsDisplayWhenThePointerMovesToAnother() async throws {
        let h = Harness()
        defer { h.owner.endLive() }
        try await h.connected(1)
        var levels: [UInt32:Double] = [5:0.5,6:0.3]
        var pointer: UInt32 = 5
        var writes = [UInt32]()
        let read = { (id: UInt32) in levels[id].map { ScreenLevel(display:id,value:$0) } }
        h.owner.light = ScreenLevel(display:6,value:0.3)
        h.owner.input.displayDriver = BrightnessDriver(read:{ read(pointer) },write:{ level,id in
            levels[id] = level
            writes.append(id)
            return true
        },reread:read,answersLater:{ _ in true })
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.93 1 9 3 0.04 0.50 0")
        try h.send("F 2 100.94 1 9 4 0.12 0.50 0")
        try h.send("F 3 100.95 1 9 4 0.12 0.70 0")
        try await h.wait { writes.count == 1 }
        pointer = 6
        try h.send("F 4 100.96 1 9 4 0.12 0.02 0")
        try h.send("F 5 100.97 0 0 0 0 0 0")
        try await h.wait { writes.count == 2 }
        XCTAssertEqual(writes,[5,5])
        XCTAssertEqual(levels,[5:0.05,6:0.3])
        XCTAssertEqual(h.owner.light,ScreenLevel(display:6,value:0.3))
    }

    func testEveryLevelFollowsTheFingerOnItsOwnDeviceWithThePointerPinned() async throws {
        let access = SystemAccess.trusted
        SystemAccess.trusted = { false }
        defer { SystemAccess.trusted = access }
        for action in [Action.keylight,.micLevel,.warmth] {
            let suite = "test.flow." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
            defer { defaults.removePersistentDomain(forName:suite) }
            let h = Harness(preferences:defaults)
            defer { h.owner.endLive() }
            try await h.connected(1)
            h.owner.config.update(.left,app:"*",action:action)
            var writes = [Action:[Double]](), placed = 0, freed = 0
            func driver(_ item: Action) -> BrightnessDriver {
                var level = 0.5
                return BrightnessDriver(read:{ ScreenLevel(display:7,value:level) },write:{ value,_ in
                    level = value; writes[item,default:[]].append(value); return true
                },minimum:0,name:item.rawValue,fades:true)
            }
            h.owner.input.displayDriver = driver(.brightness); h.owner.input.keyboardDriver = driver(.keylight)
            h.owner.input.microphoneDriver = driver(.micLevel); h.owner.input.warmthDriver = driver(.warmth)
            h.owner.input.pin.driver = .init(locate:{ .zero },place:{ _ in placed += 1 },free:{ freed += 1 })
            h.owner.input.testTarget = { [controls] in controls }
            h.now = 101
            try h.send("F 1 100.93 1 9 3 0.04 0.50 0")
            try h.send("F 2 100.94 1 9 4 0.12 0.50 0")
            try h.send("F 3 100.95 1 9 4 0.12 0.70 0")
            try await h.wait { writes[action]?.count == 1 }
            XCTAssertTrue(h.owner.input.pin.holding && placed > 0)
            try h.send("F 4 100.96 1 9 4 0.12 0.02 0")
            try h.send("F 5 100.97 0 0 0 0 0 0")
            try await h.wait { writes[action]?.count == 2 && !h.owner.input.pin.holding }
            XCTAssertEqual(writes,[action:[0.74,0]],"Only its own device, down to zero")
            XCTAssertEqual(freed,1)
            XCTAssertEqual(h.owner.notice,"")
        }
    }

    func testEveryActionOnEveryEdgeGivesHaptics() async throws {
        _ = NSApplication.shared
        // Each edge has its own harness, so the four run side by side.
        try await withThrowingTaskGroup(of:Void.self) { group in
            for (edge,near) in [(Trigger.right,0.96),(.left,0.04),(.top,0.96),(.bottom,0.04)] {
                group.addTask { @MainActor in
                    for action in edge.choices where action != .off { try await self.feel(action,on:edge,near:near) }
                }
            }
            try await group.waitForAll()
        }
    }
    private func feel(_ action: Action, on edge: Trigger, near: Double) async throws {
        let h = Harness(sound:OutputSound(driver:LoopSound()))
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.config = Config.personal.settingEasy(true)
        h.owner.config.haptics = true; h.owner.config.hud = false
        h.owner.config.update(edge,app:"*",action:action,detail:action == .shortcut ? ActionDetail(shortcut:"Focus"):ActionDetail(forward:KeyStroke(0,[.command])))
        var cues = [TouchCue](), down = true, felt = 0
        h.owner.input.testPulse = { cues.append($0); if down { felt += 1 } }
        stub(h)
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [controls] in controls }
        func at(_ along: Double) -> String { edge.vertical ? "\(near) \(along)":"\(along) \(near)" }
        h.now = 101
        try h.send("F 1 100.50 1 9 3 \(at(0.4)) 0")
        for i in 1...12 {
            h.now = 100.5+Double(i)*0.04
            try h.send("F \(i+1) \(h.now) 1 9 4 \(at(0.4+Double(i)*0.025)) 0")
            try await Task.sleep(for:.milliseconds(33))
        }
        try await Task.sleep(for:.milliseconds(30))
        down = false
        h.now = 101.03
        try h.send("F 14 101.02 0 0 0 0 0 0")
        try await Task.sleep(for:.milliseconds(40))
        let name = edge.rawValue + " " + action.rawValue
        XCTAssertGreaterThan(felt,0,name + " while the finger is down")
        if action.isLevel { XCTAssertGreaterThanOrEqual(felt,4,name) } else { XCTAssertEqual(cues,[.confirmed],name) }
    }

    /// Nothing in these tests reaches the Mac that runs them.
    private func stub(_ h: Harness) {
        h.owner.openDestination = { _ in true }
        h.owner.commands = CommandDriver(trusted:{ true },press:{ _ in true },microphone:{ "" },app:{ _ in "Notes" },desktop:{ _ in nil },
                                         window:{ $0.title },system:{ _ in nil },shortcut:{ _,_ in true },shortcutNames:{ [] })
        func driver() -> BrightnessDriver {
            var level = 0.5
            return BrightnessDriver(read:{ ScreenLevel(display:7,value:level) },write:{ value,_ in level = value; return true },minimum:0,fades:true)
        }
        h.owner.input.displayDriver = driver(); h.owner.input.keyboardDriver = driver()
        h.owner.input.microphoneDriver = driver(); h.owner.input.warmthDriver = driver()
    }

    func testEveryDoubleTapGivesHaptics() async throws {
        _ = NSApplication.shared
        let places: [(Trigger,String)] = [(.corner,"0.97 0.96"),(.topLeft,"0.03 0.96"),(.bottomLeft,"0.03 0.04"),(.bottomRight,"0.97 0.04"),
            (.media,"0.5 0.04"),(.topMiddle,"0.5 0.96"),(.leftMiddle,"0.04 0.5"),(.rightMiddle,"0.96 0.5"),(.center,"0.5 0.5")]
        XCTAssertEqual(Set(places.map(\.0)),Set(Trigger.allCases.filter(\.doubleTap)))
        try await withThrowingTaskGroup(of:Void.self) { group in
            for (spot,point) in places {
                group.addTask { @MainActor in
                    let speaker = LoopSound()
                    speaker.mutes = true
                    let h = Harness(sound:OutputSound(driver:speaker))
                    defer { h.owner.endLive() }
                    try await h.connected(1)
                    self.stub(h)
                    h.owner.sound.enabled = true
                    h.owner.input.testTarget = { [controls = self.controls] in controls }
                    var cues = [TouchCue](), clock = 100.0, number = 0
                    h.owner.input.testPulse = { cues.append($0) }
                    for action in spot.choices where action != .off {
                        h.owner.config = .personal
                        h.owner.config.haptics = true; h.owner.config.hud = false
                        h.owner.config.update(spot,app:"*",action:action,detail:action == .shortcut ? ActionDetail(shortcut:"Focus"):ActionDetail(forward:KeyStroke(0,[.command])))
                        h.owner.input.testModifiers = h.owner.config.tuning(for:spot,app:"*").key.map { .one($0) } ?? .clear
                        cues = []; clock += 3
                        for frame in [(0.50,"1 9 3 \(point) 0"),(0.54,"0 0 0 0 0 0"),(0.68,"1 9 3 \(point) 0"),(0.72,"0 0 0 0 0 0")] {
                            number += 1
                            h.now = clock + frame.0 + 0.005
                            try h.send("F \(number) \(clock+frame.0) \(frame.1)")
                            try await Task.sleep(for:.milliseconds(30))
                        }
                        try await Task.sleep(for:.milliseconds(30))
                        XCTAssertEqual(cues,[.confirmed],spot.rawValue + " " + action.rawValue)
                        // An open Quick Tools or shortcut review holds gestures.
                        h.owner.toolReview = nil; h.owner.picker = nil
                    }
                }
            }
            try await group.waitForAll()
        }
    }

    func testALevelSetOnLiftIsConfirmed() async throws {
        let h = Harness()
        defer { h.owner.endLive() }
        try await h.connected(1)
        stub(h)
        h.owner.config.haptics = true; h.owner.config.applyOnLift = true
        var cues = [TouchCue]()
        h.owner.input.testPulse = { cues.append($0) }
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.93 1 9 3 0.04 0.50 0")
        try h.send("F 2 100.94 1 9 4 0.12 0.50 0")
        try h.send("F 3 100.95 1 9 4 0.12 0.70 0")
        try await h.wait { cues.contains(.step) }
        XCTAssertFalse(cues.contains(.confirmed))
        try h.send("F 4 100.98 0 0 0 0 0 0")
        try await h.wait { cues.last == .confirmed }
    }

    func testLiveBrightnessAndOnLiftUseTheSameFinalTarget() async throws {
        for onLift in [true,false] {
            let h = Harness()
            defer { h.owner.endLive() }
            try await h.connected(1)
            h.owner.config.applyOnLift = onLift
            var panel = ScreenLevel(display:5,value:0.5)
            var writes = [Double]()
            h.owner.input.displayDriver = BrightnessDriver(read:{ panel },write:{ level,id in
                panel = ScreenLevel(display:id,value:level)
                writes.append(level)
                return true
            })
            h.owner.input.testTarget = { [controls] in controls }
            h.now = 101
            try h.send("F 1 100.93 1 9 3 0.04 0.50 0")
            try h.send("F 2 100.94 1 9 4 0.12 0.50 0")
            try h.send("F 3 100.95 1 9 4 0.12 0.70 0")
            try await h.wait { h.owner.gestureHint?.contains(onLift ? "Lift to apply":"Slide to adjust") == true }
            XCTAssertEqual(writes,onLift ? [] : [0.74])
            try h.send("F 4 100.96 1 9 4 0.12 0.71 0")
            try h.send("F 5 100.97 1 9 4 0.12 0.02 0")
            try h.send("F 6 100.98 0 0 0 0 0 0")
            try await h.wait { h.owner.gestureHint == nil && panel.value == 0.05 }
            XCTAssertEqual(writes,onLift ? [0.05] : [0.74,0.77,0.05])
            XCTAssertEqual(h.owner.light,panel)
        }
    }

    func testLiveSoundDoesNotOverrideExternalAdjustmentsMuteOrChangedFocus() async throws {
        for scenario in 0...3 {
            let output = LoopSound()
            let h = Harness(sound:OutputSound(driver:output))
            defer { h.owner.endLive() }
            try await h.connected(1)
            h.owner.sound.enabled = true
            h.owner.input.testTarget = { [controls] in controls }
            h.now = 101
            try h.send("F 1 100.93 1 9 3 0.96 0.50 0")
            try h.send("F 2 100.94 1 9 4 0.88 0.50 0")
            try h.send("F 3 100.95 1 9 4 0.88 0.70 0")
            try await h.wait { output.writes.count == 1 }
            switch scenario {
            case 0: output.level = 0.39
            case 1: output.muted = true
            case 2: h.owner.input.testTarget = { [external] in external }
            default: h.owner.input.testButton = true
            }
            try h.send("F 4 100.96 1 9 4 0.88 0.80 0")
            try h.send("F 5 100.97 1 9 4 0.88 0.90 0")
            try h.send("F 6 100.98 0 0 0 0 0 0")
            try h.send("malformed")
            try await h.wait { !h.owner.live }
            XCTAssertEqual(output.writes.count,1)
            XCTAssertEqual(output.level,scenario == 0 ? 0.39 : 0.68,accuracy:0.00001)
            XCTAssertEqual(output.muted,scenario == 1)
        }
    }

    func testDeferredReadbackNeverReplaysQueuedMovementAfterLift() async throws {
        let output = LoopSound()
        output.delayed = true
        let h = Harness(sound:OutputSound(driver:output))
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.93 1 9 3 0.96 0.50 0")
        try h.send("F 2 100.94 1 9 4 0.88 0.50 0")
        try h.send("F 3 100.95 1 9 4 0.88 0.70 0")
        try h.send("F 4 100.96 1 9 4 0.88 0.90 0")
        try h.send("F 5 100.97 0 0 0 0 0 0")
        try await h.wait { h.owner.sound.pending && h.owner.gestureHint == nil }
        XCTAssertEqual(output.writes.count,1)
        output.level = try XCTUnwrap(output.writes.last)
        try await h.wait { !h.owner.sound.pending }
        XCTAssertEqual(output.writes.count,1)
        XCTAssertTrue(h.owner.lastAction.contains("68%"))
    }

    func testRightTurnCommitsOnceOnLiftInControlsAndOutside() async throws {
        let output = LoopSound()
        let h = Harness(sound:OutputSound(driver:output))
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.config.applyOnLift = true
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
        h.owner.config.applyOnLift = true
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
        h.owner.config.applyOnLift = true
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

    func testPipePressureDropsOldContactAndOnlyRestartsOnce() async throws {
        let audio = LoopSound()
        let h = Harness(sound:OutputSound(driver:audio))
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.config.applyOnLift = true
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.96 1 9 3 0.96 0.50 0")
        try h.send("F 2 100.97 1 9 4 0.79 0.50 0")
        try h.send("F 3 100.98 1 9 4 0.79 0.70 0")
        try await h.wait { h.owner.gestureHint?.contains("Lift to apply") == true }
        try h.send("congested")
        try await h.wait { h.processes.count == 2 && h.owner.liveNote == LiveInput.liftNote }
        XCTAssertTrue(h.owner.live && h.owner.sound.enabled)
        XCTAssertNil(h.owner.gestureHint)
        h.now = 102
        // A full stroke queued before the first fresh release cannot apply.
        try h.send("F 1 101.92 1 9 3 0.96 0.50 0")
        try h.send("F 2 101.93 1 9 4 0.79 0.50 0")
        try h.send("F 3 101.94 1 9 4 0.79 0.70 0")
        try h.send("F 4 101.95 0 0 0 0 0 0")
        try h.send("F 5 101.96 1 9 3 0.96 0.50 0")
        try h.send("F 6 101.97 1 9 4 0.79 0.50 0")
        try h.send("F 7 101.98 1 9 4 0.79 0.30 0")
        try h.send("F 8 101.99 0 0 0 0 0 0")
        try await h.wait { audio.writes.count == 1 }
        XCTAssertLessThan(audio.level,0.44)
        try h.send("congested")
        try await h.wait { !h.owner.live }
        XCTAssertEqual(h.processes.count,2)
        XCTAssertTrue(h.owner.liveNote.contains("fell behind"))
        XCTAssertFalse(h.owner.sound.enabled)
    }

    func testReorderedPairCannotApplyPreviewAndNextStrokeWorksAfterDashboardCloses() async throws {
        let audio = LoopSound()
        let h = Harness(sound:OutputSound(driver:audio))
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.config.applyOnLift = true
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.96 1 9 3 0.96 0.50 0")
        try h.send("F 2 100.97 1 9 4 0.79 0.50 0")
        try h.send("F 3 100.98 1 9 4 0.79 0.70 0")
        try await h.wait { h.owner.gestureHint?.contains("Lift to apply") == true }
        try h.send("F 5 101.00 0 0 0 0 0 0")
        try h.send("F 4 100.99 1 9 4 0.79 0.80 0")
        try await h.wait { h.owner.liveNote.hasPrefix("Touch interrupted") }
        h.now = 102
        try h.send("F 6 101.98 0 0 0 0 0 0")
        try await h.wait { h.owner.liveNote == LiveInput.connectedNote }
        XCTAssertTrue(audio.writes.isEmpty)
        h.owner.stop() // Dashboard.onDisappear
        h.owner.input.testTarget = { [external] in external }
        XCTAssertTrue(h.owner.live && h.owner.acceptsBackgroundGestures)
        h.now = 103
        try h.send("F 7 102.96 1 9 3 0.96 0.50 0")
        try h.send("F 8 102.97 1 9 4 0.79 0.50 0")
        try h.send("F 9 102.98 1 9 4 0.79 0.70 0")
        try h.send("F 10 102.99 0 0 0 0 0 0")
        try await h.wait { audio.writes.count == 1 }
        XCTAssertEqual(h.processes.count,1)
        h.owner.endLive("Stopped on lock")
        try await h.wait { !h.processes[0].isRunning }
        XCTAssertFalse(h.owner.live)
    }

    func testLostDeviceAndScheduledRotationDiscardUnfinishedStroke() async throws {
        for cause in ["lost","rotate"] {
            let audio = LoopSound()
            let h = Harness(sound:OutputSound(driver:audio))
            defer { h.owner.endLive() }
            try await h.connected(1)
            h.owner.config.applyOnLift = true
            h.owner.sound.enabled = true
            h.owner.input.testTarget = { [controls] in controls }
            h.now = cause == "rotate" ? 715 : 103
            func slide(_ number:Int, _ time:Double) throws {
                try h.send("F \(number) \(time-0.03) 1 9 3 0.96 0.50 0")
                try h.send("F \(number+1) \(time-0.02) 1 9 4 0.80 0.50 0")
                try h.send("F \(number+2) \(time-0.01) 1 9 4 0.80 0.70 0")
            }
            try slide(1,h.now)
            try await h.wait { h.owner.gestureHint?.contains("Lift to apply") == true }
            try h.send(cause)
            try await h.wait { h.processes.count == 2 && h.owner.liveNote == LiveInput.liftNote }
            XCTAssertNil(h.owner.gestureHint)
            XCTAssertTrue(h.owner.live && h.owner.sound.enabled)
            h.now += 1
            try slide(1,h.now)
            try h.send("F 4 \(h.now) 0 0 0 0 0 0")
            try await h.wait { h.owner.liveNote == LiveInput.connectedNote }
            XCTAssertTrue(audio.writes.isEmpty)
            h.now += 1
            try slide(5,h.now)
            try h.send("F 8 \(h.now) 0 0 0 0 0 0")
            try await h.wait { audio.writes.count == 1 }
            if cause == "lost" {
                try h.send("lost")
                try await h.wait { !h.owner.live }
                XCTAssertTrue(h.owner.liveNote.contains("disconnected"))
                XCTAssertFalse(h.owner.sound.enabled)
                XCTAssertEqual(h.processes.count,2)
            }
        }
    }

    func testDeviceLossCannotRestartPracticeOrSpendTwoRetries() async throws {
        let lesson = Harness(lesson:true)
        defer { lesson.owner.endLive() }
        try await lesson.wait { lesson.owner.input.lessonConnected }
        try lesson.send("lost")
        try await lesson.wait { !lesson.owner.lesson.running }
        XCTAssertEqual(lesson.processes.count,1)
        let h = Harness()
        defer { h.owner.endLive() }
        try await h.connected(1)
        try h.send("congested")
        try await h.wait { h.owner.liveNote == LiveInput.liftNote }
        try h.send("lost")
        try await h.wait { !h.owner.live }
        XCTAssertEqual(h.processes.count,2)
    }

    func testUnrelatedFailuresHoursApartEachGetOneReconnect() async throws {
        let h = Harness()
        defer { h.owner.endLive() }
        try await h.connected(1)
        for (index,cause) in ["lost","congested","lost"].enumerated() {
            try h.send(cause)
            try await h.wait { h.processes.count == index+2 && h.owner.liveNote == LiveInput.liftNote }
            XCTAssertTrue(h.owner.live)
            h.now += LiveInput.retryInterval
            try h.send("F 1 \(h.now) 0 0 0 0 0 0")
            try await h.wait { h.owner.liveNote == LiveInput.connectedNote }
        }
        try h.send("lost")
        try await h.wait { h.processes.count == 5 && h.owner.liveNote == LiveInput.liftNote }
        h.now += LiveInput.retryInterval - 1
        try h.send("lost")
        try await h.wait { !h.owner.live }
        XCTAssertEqual(h.processes.count,5)
    }

    func testMissedSleepReconnectsAndDropsTheOldStroke() async throws {
        let audio = LoopSound()
        let h = Harness(sound:OutputSound(driver:audio))
        defer { h.owner.endLive() }
        var wall = Date(timeIntervalSinceReferenceDate:1000)
        h.owner.input.simulatedWall = { wall }
        h.owner.endLive()
        h.owner.live = true
        h.owner.input.begin(h.owner)
        try await h.wait { h.owner.liveNote == LiveInput.connectedNote && h.processes.last?.isRunning == true }
        h.owner.config.applyOnLift = true
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.96 1 9 3 0.96 0.50 0")
        try h.send("F 2 100.97 1 9 4 0.88 0.50 0")
        try h.send("F 3 100.98 1 9 4 0.88 0.70 0")
        try await h.wait { h.owner.gestureHint?.contains("Lift to apply") == true }
        let count = h.processes.count
        wall += 600
        try await h.wait { h.processes.count == count+1 && h.owner.liveNote == LiveInput.liftNote }
        XCTAssertTrue(h.owner.live && h.owner.sound.enabled)
        XCTAssertTrue(audio.writes.isEmpty)
        XCTAssertNil(h.owner.gestureHint)
    }

    func testSavingRulesKeepsGesturesOnAndDropsTheOldStroke() async throws {
        let audio = LoopSound()
        let h = Harness(sound:OutputSound(driver:audio))
        defer { h.owner.endLive() }
        try await h.connected(1)
        var rules = h.owner.config
        rules.applyOnLift = true
        h.owner.commit(rules)
        h.owner.sound.enabled = true
        h.owner.input.testTarget = { [controls] in controls }
        h.now = 101
        try h.send("F 1 100.96 1 9 3 0.96 0.50 0")
        try h.send("F 2 100.97 1 9 4 0.88 0.50 0")
        try h.send("F 3 100.98 1 9 4 0.88 0.70 0")
        try await h.wait { h.owner.gestureHint?.contains("Lift to apply") == true }
        rules.profiles[0].bindings[.left] = .off
        h.owner.commit(rules)
        XCTAssertEqual(h.owner.config,rules)
        XCTAssertTrue(h.owner.live && h.owner.sound.enabled)
        XCTAssertNil(h.owner.gestureHint)
        // Only a lift after the save can start a new gesture.
        h.now = 101.05
        try h.send("F 4 101.04 0 0 0 0 0 0")
        try await Task.sleep(for:.milliseconds(60))
        XCTAssertTrue(audio.writes.isEmpty)
        h.now = 102
        try h.send("F 5 101.96 1 9 3 0.96 0.50 0")
        try h.send("F 6 101.97 1 9 4 0.88 0.50 0")
        try h.send("F 7 101.98 1 9 4 0.88 0.30 0")
        try h.send("F 8 101.99 0 0 0 0 0 0")
        try await h.wait { !audio.writes.isEmpty }
        XCTAssertEqual(audio.writes.count,1)
        XCTAssertLessThan(audio.level,0.44)
        XCTAssertEqual(h.processes.count,1)
    }

    func testSleepAndLockResumeTheSameSession() async throws {
        let audio = LoopSound()
        let h = Harness(sound:OutputSound(driver:audio))
        defer { h.owner.endLive() }
        var available = false
        h.owner.sessionAvailable = { available }
        try await h.connected(1)
        XCTAssertTrue(h.owner.input.responsive)
        h.owner.sound.enabled = true
        // Sleep usually sends several notifications in a row.
        h.owner.suspendLive("Asleep")
        h.owner.suspendLive("Locked")
        XCTAssertFalse(h.owner.live || h.owner.sound.enabled || h.owner.input.responsive)
        XCTAssertEqual(h.owner.liveNote,"Locked")
        XCTAssertFalse(h.owner.resumeLive())
        try await h.wait { !h.processes[0].isRunning }
        available = true
        h.owner.picker = h.owner.config.resolve(.shortcut,app:"*")
        XCTAssertFalse(h.owner.resumeLive(), "Waits for an open picker")
        h.owner.picker = nil
        h.owner.scheduleResume(after:.zero)
        try await h.wait { h.owner.live && h.owner.liveNote == LiveInput.connectedNote }
        XCTAssertTrue(h.owner.sound.enabled)
        XCTAssertEqual(h.processes.count,2)
        XCTAssertNil(h.owner.pendingResume)
        XCTAssertTrue(audio.writes.isEmpty)
    }

    func testDeliberateStopOrPauseNeverResumes() async throws {
        for stop in [{ $0.endLive() },{ $0.suspendLive("Asleep"); $0.endLive() },
                     { $0.suspendLive("Asleep"); $0.togglePause() }] as [(Workspace) -> Void] {
            let h = Harness()
            defer { h.owner.endLive() }
            h.owner.sessionAvailable = { true }
            try await h.connected(1)
            stop(h.owner)
            h.owner.suspendLive("Asleep")
            XCTAssertNil(h.owner.pendingResume)
            h.owner.scheduleResume(after:.zero)
            try await Task.sleep(for:.milliseconds(60))
            XCTAssertFalse(h.owner.live)
            XCTAssertEqual(h.processes.count,1)
        }
    }

    func testResumeAndMenuStartBringBackGesturesAndSound() async throws {
        let name = "flow.tests." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName:name))
        defer { store.removePersistentDomain(forName:name) }
        let h = Harness(sound:OutputSound(driver:LoopSound()),preferences:store)
        defer { h.owner.endLive() }
        h.owner.sessionAvailable = { true }
        XCTAssertFalse(h.owner.startedBefore)
        h.owner.sound.enabled = true
        try await h.connected(1,sound:true)
        XCTAssertTrue(h.owner.startedBefore)
        h.owner.togglePause()
        XCTAssertFalse(h.owner.live || h.owner.sound.enabled)
        try await h.wait { !h.processes[0].isRunning }
        h.owner.togglePause()
        XCTAssertTrue(h.owner.live && h.owner.sound.enabled)
        try await h.connected(2,sound:true)
        // Stopping is deliberate: Pause and Resume must not undo it.
        h.owner.endLive()
        h.owner.togglePause()
        h.owner.togglePause()
        XCTAssertFalse(h.owner.live)
        try await h.wait { !h.processes[1].isRunning }
        h.owner.menuPresented = true
        h.owner.startAgain()
        h.owner.menuPresented = false
        XCTAssertTrue(h.owner.live && h.owner.sound.enabled && h.owner.acceptsBackgroundGestures)
    }

    private func relaunching(_ body:(UserDefaults,() -> Workspace) throws -> Void) throws {
        let name = "flow.tests." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName:name))
        defer { store.removePersistentDomain(forName:name) }
        try body(store) {
            Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
                      initialConfig:.personal,sound:OutputSound(driver:LoopSound()),preferences:store)
        }
    }

    func testGesturesReturnAfterQuitRestartOrPowerCut() throws {
        try relaunching { store,workspace in
            let first = workspace()
            first.live = true
            first.sound.enabled = true
            first.resumeConnected()
            // Nothing else is written, as when the power goes out.
            let next = workspace()
            next.restoreLiveAtLaunch()
            XCTAssertEqual(next.pendingResume,LiveResume(sound:true,stabilize:false,attempts:LiveResume.launchAttempts))
            first.sound.enabled = false
            first.rememberSound()
            XCTAssertEqual(LiveResume.load(store)?.sound,false)
            first.saveLiveForRelaunch()
            first.endLive(forget:false)
            XCTAssertEqual(store.integer(forKey:LiveResume.launchesKey),0)
            XCTAssertNotNil(LiveResume.load(store))
            let paused = workspace()
            paused.paused = true
            paused.restoreLiveAtLaunch()
            XCTAssertNil(paused.pendingResume)
            store.set(false,forKey:LiveResume.startKey)
            let manual = workspace()
            manual.restoreLiveAtLaunch()
            XCTAssertNil(manual.pendingResume)
        }
    }

    func testOpeningFlowStartsGesturesUnlessTurnedOffInSettings() throws {
        for stop in [{ $0.endLive() },{ $0.suspendLive("Asleep"); $0.endLive() },{ $0.togglePause() }] as [(Workspace) -> Void] {
            try relaunching { store,workspace in
                let m = workspace()
                m.live = true
                m.resumeConnected()
                stop(m)
                m.saveLiveForRelaunch()
                XCTAssertNil(LiveResume.load(store))
                // Opening FLOW again starts them, with the same setup.
                let next = workspace()
                next.restoreLiveAtLaunch()
                XCTAssertEqual(next.pendingResume,LiveResume(sound:false,stabilize:false,attempts:LiveResume.launchAttempts))
                store.set(false,forKey:LiveResume.startKey)
                let manual = workspace()
                manual.restoreLiveAtLaunch()
                XCTAssertNil(manual.pendingResume)
            }
        }
        // Someone who never started gestures reads the explanation first.
        try relaunching { _,workspace in
            let m = workspace()
            m.restoreLiveAtLaunch()
            XCTAssertNil(m.pendingResume)
        }
        // Losing the trackpad or going to sleep is not a choice.
        for stop in [{ $0.inputFailed("Lost") },{ $0.suspendLive("Asleep") }] as [(Workspace) -> Void] {
            try relaunching { store,workspace in
                let m = workspace()
                m.live = true
                m.resumeConnected()
                stop(m)
                m.cancelResume()
                XCTAssertNotNil(LiveResume.load(store))
            }
        }
    }

    func testRepeatedCrashesKeepGesturesOff() throws {
        try relaunching { store,workspace in
            LiveResume(sound:false,stabilize:false).save(store)
            for _ in 0..<2 {
                let m = workspace()
                m.restoreLiveAtLaunch()
                XCTAssertNotNil(m.pendingResume)
                XCTAssertEqual(m.notice,"")
            }
            let third = workspace()
            third.restoreLiveAtLaunch()
            XCTAssertNil(third.pendingResume)
            XCTAssertTrue(third.notice.contains("closed unexpectedly"))
            XCTAssertNil(LiveResume.load(store))
        }
    }

    func testRapidRestartWaitsForTeardownAndCanBeCancelled() async throws {
        for cancel in [true,false] {
            let h = Harness(slowStop:true)
            defer { h.owner.endLive() }
            try await h.connected(1)
            h.owner.endLive()
            h.owner.enableLive()
            XCTAssertEqual(h.processes.count,1)
            if cancel {
                h.owner.endLive("Stopped on lock")
                try await h.wait { !h.processes[0].isRunning }
                try await Task.sleep(for:.milliseconds(40))
                XCTAssertEqual(h.processes.count,1)
                XCTAssertEqual(h.owner.liveNote,"Stopped on lock")
                XCTAssertFalse(h.owner.live)
            } else {
                try await h.connected(2)
                XCTAssertFalse(h.processes[0].isRunning)
                h.owner.endLive()
                try await h.wait { !h.processes[1].isRunning }
            }
        }
    }

    func testUnexpectedExitAndBadInputCannotReconnect() async throws {
        for command in ["rotate", "failure", "malformed", "killed"] {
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
