import AppKit
import SwiftUI
import FlowCore

/// Only active for an explicitly requested filter. Recheck at level release
/// even if the last periodic check was recent. Neither query opens a prompt.
struct StabilizationWatch {
    private var checked:Double?
    mutating func healthy(at now:Double,committing:Bool,available:() -> Bool,trusted:() -> Bool) -> Bool {
        if !committing, let checked, (0..<1).contains(now-checked) { return true }
        guard available(), trusted() else { checked = nil; return false }
        checked = now
        return true
    }
}

/// Keep the actual focus identity separate from the profile shown on Controls.
/// Returning to the same profile through another window must cancel a stroke.
struct LiveTarget: Equatable {
    let foreground: String
    let profileApp: String
    let inControls: Bool

    init?(foreground: String?, ownID: String?, dashboard: Bool, shown: String) {
        guard let foreground, !foreground.isEmpty, foreground != "com.apple.loginwindow" else { return nil }
        inControls = foreground == ownID
        guard !inControls || dashboard else { return nil }
        self.foreground = foreground
        profileApp = inControls ? (shown.isEmpty ? "*" : shown) : foreground
    }
}

extension Workspace {
    var liveTarget: LiveTarget? {
        guard live, acceptsBackgroundGestures, !page.isPracticePage, issue == nil else { return nil }
        #if DEBUG
        if let target = input.testTarget { return target() }
        #endif
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let own = Bundle.main.bundleIdentifier
        let local = app == own
        let dashboard = local && page == .controls && NSApp.isActive &&
            controlsWindow.window?.isKeyWindow == true && controlsWindow.window?.attachedSheet == nil &&
            NSApp.modalWindow == nil
        return LiveTarget.current(front:app,own:own,last:local ? lastApp:"",dashboard:dashboard,
                                  windowOpen:local && BackgroundFocus.hasWindow(),shown:local ? front : "")
    }
}

/// Targets always use the level at touchdown. Only verified hardware
/// readbacks can authorize the next step. Discard the whole object on lift.
@MainActor final class LevelStroke {
    var sound: SoundSnapshot?
    var screen: ScreenLevel?
    var requested: Double?
    var detents = Detents()
    init(sound: SoundSnapshot?,screen: ScreenLevel?) {
        self.sound = sound
        self.screen = screen
    }
}

/// Independent of the foreground practice session. Only one helper can be active.
@MainActor final class LiveInput {
    nonisolated static let connectedNote = "Trackpad connected"
    nonisolated static let liftNote = "Trackpad reconnected. Touch and lift once to resume."
    private var practice: GuidedLesson?
    private var readyForLesson: Double?
    private var child: Process?
    private var retiring: Process?
    private var pipe: Pipe?
    private var worker: Task<Void,Never>?
    private var timer: Timer?
    private var token = UUID()
    // One reconnect per failure. A second one soon after means the device is
    // not healthy, while an unrelated failure hours later deserves its own.
    static let retryInterval = 60.0
    private var lastRetry: Double?
    private var activity: NSObjectProtocol?
    private var router = LiveRouter()
    private var stream = LiveStream(start:0,wall:LiveStream.elapsedClock())
    private weak var feedback: Feedback?
    private var contacting = false
    private let motion = PointerGate()
    let pin = PointerPin()
    private var watch = StabilizationWatch()
    private var soundBase: SoundSnapshot?
    private var baseline: ScreenLevel?
    private var stroke: LevelStroke?
    var displayDriver = DisplayLight.driver
    var keyboardDriver = KeyboardLight.driver
    var microphoneDriver = MicrophoneLevel.driver, warmthDriver = ScreenWarmth.driver
    private var levelDriver: BrightnessDriver {
        switch router.action {
        case .keylight: keyboardDriver
        case .micLevel: microphoneDriver
        case .warmth: warmthDriver
        default: displayDriver
        }
    }
    private var lastHUD: LevelPreview?
    private var lastStepPulse: Double?
    private var source: LiveTarget?
    private var guidance: EdgeGuidance?
    private var lastFrame = 0.0
    #if DEBUG
    var simulatedWall: (() -> Date)?
    var simulatedClock: (() -> Double)?
    var configureTestProcess: ((Process, Pipe) -> Void)?
    var testTarget: (() -> LiveTarget?)?
    var testModifiers: Press?
    var testButton: Bool?
    var testLessonFocus: Bool?
    var testPulse: ((TouchCue) -> Void)?
    var lessonConnected: Bool { practice != nil && stream.ready }
    #endif
    private func pulse(_ cue: TouchCue, config: Config) {
        guard config.haptics else { return }
        if cue == .step {
            // Use delivery time so a burst of buffered frames cannot turn
            // separate notches into one buzz.
            let now = time
            if let lastStepPulse, now - lastStepPulse < 0.02 { return }
            lastStepPulse = now
        }
        #if DEBUG
        if let testPulse { testPulse(cue); return }
        #endif
        feedback?.tick(config,cue:cue)
    }

    private var keys:Press {
        #if DEBUG
        if let testModifiers { return testModifiers }
        #endif
        return Self.modifiers
    }
    private var clicking:Bool {
        #if DEBUG
        if let testButton { return testButton }
        #endif
        return NSEvent.pressedMouseButtons != 0
    }
    private var time: Double {
        #if DEBUG
        if let simulatedClock { return simulatedClock() }
        #endif
        return Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW))/1e9
    }

    func invalidate() {
        practice?.interrupt()
        guidance = nil
        stream.invalidate(at:time,touching:contacting)
        if lastHUD != nil { feedback?.closePreview() }
        router = LiveRouter()
        motion.release(); pin.release(); soundBase = nil
        baseline = nil; lastHUD = nil; source = nil; stroke = nil
        lastStepPulse = nil
    }
    private var wall: Date {
        #if DEBUG
        if let simulatedWall { return simulatedWall() }
        #endif
        return LiveStream.elapsedClock()
    }

    /// Without this, App Nap can delay the timer and pipe while FLOW has no
    /// visible window. The Mac and its display still sleep on schedule.
    func stayResponsive(_ on: Bool) {
        if on, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options:.userInitiatedAllowingIdleSystemSleep,
                                                             reason:"Trackpad gestures are on")
        } else if !on, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }
    var responsive: Bool { activity != nil }

    func stop() {
        practice = nil; readyForLesson = nil
        watch = StabilizationWatch()
        motion.close(); pin.release()
        token = UUID()
        timer?.invalidate(); timer = nil
        worker?.cancel(); worker = nil
        try? pipe?.fileHandleForWriting.close()
        if let child { retiring = child.isRunning ? child : nil }
        pipe = nil; child = nil
        contacting = false
        invalidate()
        feedback = nil
    }
    func begin(_ owner: Workspace, waitForLift: Bool = false, practice: GuidedLesson? = nil) {
        lastRetry = nil
        startHelper(owner,waitForLift:waitForLift,practice:practice)
    }

    private func startHelper(_ owner: Workspace, waitForLift: Bool, practice: GuidedLesson? = nil) {
        stop()
        // Closing stdin requests shutdown. The old helper may still own the
        // device until its run loop wakes, unregisters and stops the pad.
        if let retiring, retiring.isRunning {
            let id = token
            worker = Task { @MainActor [weak self, weak owner] in
                for _ in 0..<100 {
                    if !retiring.isRunning { break }
                    do { try await Task.sleep(for:.milliseconds(10)) } catch { return }
                }
                guard let self, self.token == id, let owner else { return }
                if practice != nil {
                    guard owner.lesson.running, owner.lessonFocused else {
                        owner.stopLesson("Practice paused. Return to this window to try again.")
                        return
                    }
                } else if !owner.live { return }
                guard !retiring.isRunning, !owner.paused, !owner.needsRecovery else {
                    owner.inputFailed("Trackpad still busy. Try again in a moment.")
                    return
                }
                self.launchHelper(owner,waitForLift:waitForLift,practice:practice)
            }
            return
        }
        launchHelper(owner,waitForLift:waitForLift,practice:practice)
    }

    private func launchHelper(_ owner: Workspace, waitForLift: Bool, practice: GuidedLesson?) {
        retiring = nil
        self.practice = practice
        feedback = owner.feedback
        if practice == nil && owner.stabilize {
            if SystemAccess.trusted() && motion.open() { motion.focused = true }
            else {
                motion.close()
                owner.stabilize = false
            }
        }
        let id = token
        let process = Process(), output = Pipe(), control = Pipe()
        process.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource")
        process.arguments = ["--speed"]
        #if DEBUG
        configureTestProcess?(process, control)
        #endif
        process.standardInput = control; process.standardOutput = output; process.standardError = FileHandle.nullDevice
        stream = LiveStream(start:time,wall:wall,waitForLift:waitForLift)
        do { try process.run() } catch { owner.inputFailed("Trackpad unavailable. Open the packaged app."); return }
        child = process; pipe = control
        let reader = output.fileHandleForReading
        worker = Task.detached(priority:.userInitiated) { [weak self, weak owner] in
            do {
                for try await line in reader.bytes.lines {
                    guard !Task.isCancelled else { return }
                    await self?.consume(line,id:id,owner:owner)
                }
            } catch {
                await self?.ended(id,owner:owner,clean:false)
                return
            }
            await self?.ended(id,owner:owner,clean:true)
        }
        let watch = Timer(timeInterval:0.016,repeats:true) { [weak self,weak owner] _ in
            MainActor.assumeIsolated {
                guard let self, self.token == id, let owner else { return }
                let now = self.time
                guard self.check(owner,now:now) else { return }
                if let lesson = self.practice {
                    if let ready = self.readyForLesson, now > ready {
                        self.readyForLesson = nil
                        owner.lesson = LessonFeedback(phase:.ready,text:lesson.start)
                    }
                    if self.contacting && now-self.lastFrame > 0.12 && !self.stream.waitForLift {
                        self.invalidate()
                        owner.lesson = LessonFeedback(phase:.retry,text:"Lift your finger, then try again.")
                    }
                    let keys = self.keys
                    let held = lesson.route.tuning.key.map { keys == .one($0) } ?? false
                    if held != owner.lessonKeyHeld { owner.lessonKeyHeld = held }
                    if self.practice?.sample(keys,time:now,button:self.clicking) == true {
                        owner.lesson = LessonFeedback(phase:.retry,text:"Lift and try two quicker taps. " + lesson.start)
                    }
                    return
                }
                self.checkStabilization(owner,now:now,committing:false)
                if self.contacting && now-self.lastFrame > 0.12 && !self.stream.waitForLift {
                    self.invalidate()
                    owner.gestureHint = nil
                }
                self.router.sample(self.keys,at:now,button:self.clicking)
                let resting = self.router.preview == nil && (self.stroke == nil || self.router.continuedLevelChange == nil)
                if !owner.stabilize || resting { self.motion.release() }
                if resting { self.pin.release() }
                if self.router.preview == nil && self.lastHUD != nil {
                    owner.feedback.closePreview()
                    self.lastHUD = nil
                }
            }
        }
        timer = watch; RunLoop.main.add(watch,forMode:.common)
    }
    /// The filter needs permission. Without it, pin the pointer instead.
    private func holdPointer(_ owner: Workspace) {
        guard practice == nil, owner.live, owner.preferences != nil, owner.keepsPointerStill else { return }
        pin.hold(button:clicking)
    }
    private func checkStabilization(_ owner:Workspace,now:Double,committing:Bool) {
        guard owner.stabilize,
              !watch.healthy(at:now,committing:committing,available:{ motion.available },
                             trusted:{ SystemAccess.trusted() }) else { return }
        // Cancel the current stroke and clear its baselines before a buffered
        // release can change a level. Unrelated future gestures stay available.
        invalidate()
        motion.close()
        owner.stabilize = false
    }

    private func ended(_ id: UUID, owner: Workspace?, clean: Bool) {
        guard id == token,let owner,owner.live || practice != nil else { return }
        invalidate()
        guard clean else { owner.inputFailed("Gesture input interrupted. Enable it again to reconnect."); return }
        let now = time
        stream.finish(at:now)
        _ = check(owner,now:now)
    }

    private func check(_ owner: Workspace, now: Double, drainingPacket: Bool = false) -> Bool {
        if practice != nil {
            guard owner.lesson.running, owner.lessonFocused else {
                owner.stopLesson("Practice paused. Return to this window to try again.")
                return false
            }
            if now - stream.start > 180 {
                owner.stopLesson("Practice paused. Try again whenever you’re ready.")
                return false
            }
        }
        guard owner.live || practice != nil, let child else { return false }
        // Signal numbers can coincide with recoverable helper exit codes.
        let status: Int32? = child.isRunning ? nil : (child.terminationReason == .exit ? child.terminationStatus : -1)
        let health = stream.health(now:now,wall:wall,exitStatus:status)
        switch health {
        case .reading: return true
        case .finishing:
            // The helper can exit before the reader observes EOF. Drop the
            // current preview and pointer lease while waiting for the drain.
            invalidate()
            owner.gestureHint = nil
            // A buffered contact can be the first packet of a stroke.
            if drainingPacket { stream.invalidate(at:now,touching:true) }
        case .rotate:
            owner.gestureHint = nil
            owner.liveNote = "Reconnecting…"
            startHelper(owner,waitForLift:stream.waitForLift)
        case .congested, .deviceStopped, .interrupted:
            // Share one bounded retry between recoverable failures.
            // Drop all old state, including an in-flight level or pending tap.
            guard owner.live, practice == nil, !owner.paused, !owner.needsRecovery,
                  lastRetry.map({ now - $0 >= Self.retryInterval }) ?? true, !stream.recovering else {
                owner.inputFailed(health == .deviceStopped ?
                    "Trackpad disconnected. Turn on gestures again when ready." : health == .interrupted ?
                    "Session interrupted. Enable gestures again when ready." :
                    "Trackpad input fell behind. Start again when ready.")
                return false
            }
            lastRetry = now
            owner.gestureHint = nil
            owner.liveNote = "Reconnecting…"
            startHelper(owner,waitForLift:true)
        case .noTrackpad: owner.inputFailed("No trackpad found. Connect one, then turn on gestures.")
        case .disconnected: owner.inputFailed("Gesture input ended. Enable it again to reconnect.")
        case .timeout: owner.inputFailed("Trackpad did not respond. Enable gestures again to retry.")
        }
        return false
    }
    static var modifiers: Press {
        let flags = NSEvent.modifierFlags.intersection([.option,.command,.control,.function,.shift])
        switch flags {
        case []: return .clear
        case [.shift,.option]: return .precision
        case .option: return .one(.option)
        case .command: return .one(.command)
        case .shift: return .one(.shift)
        case .control: return .one(.control)
        case .function: return .one(.fn)
        default: return .mixed
        }
    }
    private func consume(_ line: String,id: UUID,owner: Workspace?) {
        guard token == id,let owner,owner.live || practice != nil else { return }
        let now = time
        guard check(owner,now:now,drainingPacket:true) else { return }
        if line == "READY", stream.handshake(at:now) {
            if practice != nil { readyForLesson = now + 0.45 }
            else {
                owner.resumeConnected()
                owner.liveNote = stream.waitForLift ? Self.liftNote : Self.connectedNote
            }
            return
        }
        guard let frame = stream.parse(line,now:now) else {
            guard stream.discardInterruptedPacket(line,now:now) else {
                owner.inputFailed("Incomplete trackpad data. Turn on gestures again to reconnect.")
                return
            }
            invalidate()
            contacting = false
            owner.gestureHint = nil
            let message = "Touch interrupted. Lift your finger, then start again."
            if practice != nil { owner.lesson = LessonFeedback(phase:.retry,text:message) }
            else { owner.liveNote = message }
            return
        }
        if frame.approaching {
            if contacting { invalidate() }
            return
        }
        if contacting && frame.count == 0 && (router.preview != nil || stroke != nil) {
            checkStabilization(owner,now:now,committing:true)
        }
        let wasDown = contacting
        contacting = frame.count > 0
        lastFrame = now
        defer {
            if !contacting {
                // A focus change can still block the action between matching
                // the lift and dispatch. Never leave a preview behind.
                if lastHUD != nil { owner.feedback.closePreview() }
                motion.release(); pin.release(); soundBase = nil; baseline = nil; lastHUD = nil; source = nil; guidance = nil
                lastStepPulse = nil; stroke = nil
            }
        }
        let recovering = stream.recovering
        let waiting = stream.waitForLift
        let accepted = stream.accepts(frame,now:now)
        if recovering {
            if !stream.recovering {
                if let practice { owner.lesson = LessonFeedback(phase:.ready,text:practice.start) }
                else { owner.liveNote = Self.connectedNote }
            }
            return
        }
        // The stroke was already invalidated. Moving the cutoff forward
        // for every buffered sample would also reject its genuine lift.
        if waiting {
            if !stream.waitForLift, owner.liveNote == Self.liftNote { owner.liveNote = Self.connectedNote }
            return
        }
        // Practice has no live target, system readback or action dispatch.
        if practice != nil {
            guard accepted else {
                invalidate()
                if contacting && readyForLesson == nil {
                    owner.lesson = LessonFeedback(phase:.retry,text:"Lift your finger and start again.")
                }
                return
            }
            readyForLesson = nil
            let ready = practice?.turnReady == true
            let step = practice?.levelStep ?? 0
            if let result = practice?.receive(frame,keys:keys,button:clicking) {
                if result.phase == .success { pulse(.confirmed,config:owner.config) }
                else if result.phase == .ready && practice?.route.trigger.doubleTap == true { pulse(.firstTap,config:owner.config) }
                else if !ready && practice?.turnReady == true { pulse(.bend,config:owner.config) }
                else if result.phase == .moving, let next = practice?.levelStep, step != next {
                    pulse(.step,config:owner.config)
                }
                if owner.lesson != result { owner.lesson = result }
                if result.phase == .success { stop() }
            }
            return
        }
        guard accepted,
              let target = owner.liveTarget, !wasDown || source == target else { invalidate(); return }
        let app = target.profileApp
        if !wasDown && contacting {
            source = target
            if target.inControls {
                guidance = EdgeGuidance(frame,config:owner.config,app:app,pin:owner.pinned,sound:owner.sound.enabled,keys:keys)
            }
        }
        if !wasDown && !contacting { return }
        let wasReady = router.turnReady, wasArmed = router.armed, oldZone = router.zone
        let effect = router.receive(frame,config:owner.config,app:app,pinned:owner.pinned,
                                    current:keys,button:clicking,soundEnabled:owner.sound.enabled)
        if !wasReady && router.turnReady && router.activeSupported {
            pulse(.bend,config:owner.config)
        }
        // The finger is still down here, so this is the tap people feel.
        if !wasArmed && router.armed { pulse(.confirmed,config:owner.config) }
        // From a corner, the direction of the slide picks the edge.
        let switched = wasDown && contacting && oldZone != nil && router.zone != nil && router.zone != oldZone
        if switched, target.inControls {
            guidance = EdgeGuidance(frame,config:owner.config,app:app,pin:owner.pinned,sound:owner.sound.enabled,keys:keys,edge:router.zone)
        }
        if let guidance {
            let adjusting = stroke != nil && router.continuedLevelChange != nil
            let tip = guidance.hint(router:router,down:contacting,
                                    matched:effect != nil || (stroke != nil && !contacting),
                                    adjusting:adjusting)
            if tip != owner.gestureHint { owner.gestureHint = tip }
        }
        if (!wasDown || switched) && contacting {
            baseline = nil; soundBase = nil
            if router.action == .brightness || router.action?.isDial == true { baseline = levelDriver.read() }
            if owner.sound.enabled && (router.action == .volume || router.action == .mute || router.zone == .bottom) {
                soundBase = owner.sound.snapshot()
            }
        }
        let volume = router.action == .volume
        let base = volume ? soundBase?.value : baseline?.value
        if stroke != nil && !contacting {
            // The final proposal describes the same movement we already applied.
            // Never write again on release, including during delayed readback.
            return
        }
        if owner.config.applyOnLift != true, contacting, let edge = router.zone,
           let change = stroke == nil ? router.preview : router.continuedLevelChange,
           let base, !volume || (owner.sound.enabled && soundBase?.muted == false) {
            if owner.stabilize {
                checkStabilization(owner,now:now,committing:true)
                guard source == target else { return }
                motion.renew(now)
            } else { holdPointer(owner) }
            let level = LiveRoute.liveLevel(base:base,change:router.eased(change),coarse:volume && owner.sound.coarse == soundBase?.device,
                                            minimum:volume ? 0:levelDriver.minimum)
            let began = stroke == nil
            let active = stroke ?? LevelStroke(sound:volume ? soundBase:nil,screen:volume ? nil:baseline)
            stroke = active
            guard active.requested != level, owner.liveTarget == target else { return }
            // While an audio write is settling, subsequent contact frames
            // coalesce. Only a new, valid frame may issue another write.
            guard volume ? (active.sound != nil && !owner.sound.pending) : active.screen != nil else { return }
            let previous = active.requested ?? base
            active.requested = level
            let dial = router.action.flatMap { $0.isDial ? $0:nil }
            owner.perform(volume ? .volume(change) : dial.map { .dial($0,change) } ?? .brightness(change),from:target,trigger:edge,
                          baseline:active.screen,soundBase:active.sound,stroke:active,display:levelDriver)
            if volume ? (active.sound == nil && !owner.sound.pending) : active.screen == nil {
                invalidate()
                if target.inControls { owner.gestureHint = volume ? owner.sound.status : owner.controlNote }
                return
            }
            if volume ? active.sound != nil || owner.sound.pending : active.screen != nil,
               let mark = active.detents.mark(from:previous,to:level,minimum:volume ? 0:levelDriver.minimum) ??
                (began ? (abs(level-previous) < 0.005 ? .end:.step):nil) {
                // Every slide starts with a tap, even a short one between two
                // notches or one that is already at its end.
                pulse(mark == .end ? .confirmed:.step,config:owner.config)
            }
            return
        }
        if let change = router.preview, let base, !volume || (owner.sound.enabled && soundBase?.muted == false) {
            if owner.stabilize { motion.renew(now) } else { holdPointer(owner) }
            let level = LiveRoute.level(base:base,change:change,precise:router.precise,minimum:volume ? 0:levelDriver.minimum)
            let preview = LevelPreview(level:level)
            if preview != lastHUD {
                if preview.shouldTick(from:lastHUD?.level ?? base) { pulse(.step,config:owner.config) }
                if owner.config.hud, preview.percent != lastHUD?.percent {
                    let label = volume ? "Volume" : levelDriver.name
                    let kind:LevelReading.Kind = .init(router.action ?? .brightness)
                    owner.feedback.show("\(label) \(preview.percent)% on lift",icon:kind.symbol(preview.level),level:.init(kind:kind,value:preview.level),
                                        still:owner.reduce,style:owner.config.hudStyle,untilLift:true)
                }
                lastHUD = preview
            }
        } else {
            motion.release(); pin.release()
            if lastHUD != nil && effect == nil { owner.feedback.closePreview(); lastHUD = nil }
        }
        guard let effect, let trigger = router.matched, !contacting else { return }
        // The router has let go of its action by now. One-time slides already
        // tapped before the lift.
        let settled: Bool = switch effect { case .volume, .brightness, .dial: true; default: false }
        if trigger.doubleTap || settled { pulse(.confirmed,config:owner.config) }
        owner.perform(effect,from:target,trigger:trigger,baseline:baseline,soundBase:soundBase,precise:router.precise,display:levelDriver)
    }
}

/// Ticks sit at fixed levels, like the notches of a dial: every 2% and both
/// ends. A finger resting on a notch cannot make it chatter.
struct Detents {
    enum Mark { case step, end }
    private var last: Int?

    mutating func mark(from previous: Double,to level: Double,minimum: Double) -> Mark? {
        let old = Int((previous*100).rounded()), new = Int((level*100).rounded()), low = Int((minimum*100).rounded())
        guard old != new else { return nil }
        if let last, abs(new-last) >= 2 { self.last = nil }
        let end = new >= 100 || new <= low
        let notch = end ? new:new > old ? new/2*2:(new+1)/2*2
        guard end || (new > old ? notch > old:notch < old), notch != last else { return nil }
        last = notch
        return end ? .end:.step
    }
}

/// Two distinct steps at the clamp can round to the same percentage.
struct LevelPreview: Equatable {
    let level: Double
    var percent: Int { Int((level*100).rounded()) }
    func shouldTick(from previous: Double) -> Bool { abs(level-previous) > 0.0001 }
}

/// A new preview replaces the panel but does not replace the last completed
/// action. Delayed readbacks may still update that row without reopening a HUD.
struct FeedbackTimeline {
    enum Update { case ignore, history, historyAndHUD }
    var latestAction: UUID?
    private var visibleAction: UUID?
    private(set) var holding = false

    mutating func present(action: UUID?, untilLift: Bool) {
        visibleAction = action
        holding = untilLift
    }
    mutating func close() {
        visibleAction = nil
        holding = false
    }
    func update(for action: UUID) -> Update {
        guard latestAction == action else { return .ignore }
        return visibleAction == action ? .historyAndHUD : .history
    }
}

enum TouchCue: Equatable {
    case bend, firstTap, confirmed, step

    /// Notches while sliding, with a firmer tap for a result or the end of a level.
    func pulse(style: String?) -> HapticPulse {
        let force: HapticPulse.Force = switch style {
        case "light": self == .confirmed ? .crisp:.soft
        case "strong": .full
        default: self == .confirmed ? .full:.crisp
        }
        return HapticPulse(force:force,spare:pattern(style:style))
    }

    func pattern(style: String?) -> NSHapticFeedbackManager.FeedbackPattern {
        if style == "strong" { return .generic }
        if style == "light" { return .alignment }
        switch self {
        case .bend, .firstTap: return .alignment
        case .confirmed: return .generic
        case .step: return .levelChange
        }
    }
}
