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

/// Independent of the foreground practice session. Only one helper can be active.
@MainActor final class LiveInput {
    private var child: Process?
    private var pipe: Pipe?
    private var worker: Task<Void,Never>?
    private var timer: Timer?
    private var token = UUID()
    private var router = LiveRouter()
    private var stream = LiveStream(start:0,wall:Date())
    private weak var feedback: Feedback?
    private var contacting = false
    private let motion = PointerGate()
    private var watch = StabilizationWatch()
    private var soundBase: SoundSnapshot?
    private var baseline: ScreenLevel?
    private var lastHUD: LevelPreview?
    private var source: String?
    private var lastFrame = 0.0
    #if DEBUG
    var simulatedClock: (() -> Double)?
    var configureTestProcess: ((Process, Pipe) -> Void)?
    #endif
    private var time: Double {
        #if DEBUG
        if let simulatedClock { return simulatedClock() }
        #endif
        return Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW))/1e9
    }

    func invalidate() {
        stream.invalidate(at:time,touching:contacting)
        if lastHUD != nil { feedback?.closePreview() }
        router = LiveRouter()
        motion.release(); soundBase = nil
        baseline = nil; lastHUD = nil; source = nil
    }
    func stop() {
        watch = StabilizationWatch()
        motion.close()
        token = UUID()
        timer?.invalidate(); timer = nil
        worker?.cancel(); worker = nil
        try? pipe?.fileHandleForWriting.close()
        pipe = nil; child = nil
        contacting = false
        invalidate()
        feedback = nil
    }
    func begin(_ owner: Workspace, waitForLift: Bool = false) {
        stop()
        feedback = owner.feedback
        if owner.stabilize {
            if AXIsProcessTrusted() && motion.open() { motion.focused = true }
            else {
                motion.close()
                owner.stabilize = false
                owner.notice = "Pointer stabilization unavailable. Check Accessibility and the built-in trackpad."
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
        stream = LiveStream(start:time,wall:Date(),waitForLift:waitForLift)
        do { try process.run() } catch { owner.endLive("Trackpad unavailable. Open the packaged app."); return }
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
                self.checkStabilization(owner,now:now,committing:false)
                if self.contacting && now-self.lastFrame > 0.12 { self.invalidate() }
                self.router.sample(Self.modifiers,at:now,button:NSEvent.pressedMouseButtons != 0)
                if self.router.preview == nil || !owner.stabilize { self.motion.release() }
                if self.router.preview == nil && self.lastHUD != nil {
                    owner.feedback.closePreview()
                    self.lastHUD = nil
                }
            }
        }
        timer = watch; RunLoop.main.add(watch,forMode:.common)
    }
    private func checkStabilization(_ owner:Workspace,now:Double,committing:Bool) {
        guard owner.stabilize,
              !watch.healthy(at:now,committing:committing,available:{ motion.available },
                             trusted:{ AXIsProcessTrusted() }) else { return }
        // Cancel the current stroke and clear its baselines before a buffered
        // release can change a level. Unrelated future gestures stay available.
        invalidate()
        motion.close()
        owner.stabilize = false
        owner.notice = "Pointer stabilization stopped. Check Accessibility and restart gestures to use it again."
    }

    private func ended(_ id: UUID, owner: Workspace?, clean: Bool) {
        guard id == token,let owner,owner.live else { return }
        invalidate()
        guard clean else { owner.endLive("Gesture input interrupted. Enable it again to reconnect."); return }
        let now = time
        stream.finish(at:now)
        _ = check(owner,now:now)
    }

    private func check(_ owner: Workspace, now: Double) -> Bool {
        guard owner.live, let child else { return false }
        let status = child.isRunning ? nil : child.terminationStatus
        switch stream.health(now:now,wall:Date(),exitStatus:status) {
        case .reading: return true
        case .finishing:
            // The helper can exit before the reader observes EOF. Drop the
            // current preview and pointer lease while waiting for the drain.
            invalidate()
        case .rotate:
            owner.liveNote = "Reconnecting…"
            begin(owner,waitForLift:stream.waitForLift)
        case .disconnected: owner.endLive("Gesture input ended. Enable it again to reconnect.")
        case .interrupted: owner.endLive("Session interrupted. Enable gestures again when ready.")
        case .timeout: owner.endLive("Trackpad did not respond. Enable gestures again to retry.")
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
        guard token == id,let owner,owner.live else { return }
        let now = time
        guard check(owner,now:now) else { return }
        if line == "READY", stream.handshake(at:now) { owner.liveNote = "Ready in other apps"; return }
        guard let frame = stream.parse(line) else { owner.endLive("Incomplete trackpad data. Enable gestures again to retry."); return }
        if frame.approaching {
            if contacting { invalidate() }
            return
        }
        if contacting && frame.count == 0 && router.preview != nil {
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
                motion.release(); soundBase = nil; baseline = nil; lastHUD = nil; source = nil
            }
        }
        guard stream.accepts(frame,now:now),
              owner.acceptsBackgroundGestures,
              let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
              app != Bundle.main.bundleIdentifier, app != "com.apple.loginwindow",
              !wasDown || source == app else { invalidate(); return }
        if !wasDown && contacting { source = app }
        if !wasDown && !contacting { return }
        let effect = router.receive(frame,config:owner.config,app:app,pinned:owner.pinned,
                                    current:Self.modifiers,button:NSEvent.pressedMouseButtons != 0,soundEnabled:owner.sound.enabled)
        if !wasDown && contacting {
            if router.action == .brightness { baseline = DisplayLight.read() }
            if owner.sound.enabled && (router.action == .volume || router.action == .mute || router.zone == .bottom) {
                soundBase = owner.sound.snapshot()
            }
        }
        let volume = router.action == .volume
        let base = volume ? soundBase?.value : baseline?.value
        if let change = router.preview, let base, !volume || (owner.sound.enabled && soundBase?.muted == false) {
            if owner.stabilize { motion.renew(now) }
            let level = LiveRoute.level(base:base,change:change,precise:router.precise,minimum:volume ? 0:0.05)
            let preview = LevelPreview(level:level)
            if preview != lastHUD {
                if preview.shouldTick(from:lastHUD?.level ?? base) { Feedback.tick(owner.config) }
                if owner.config.hud, preview.percent != lastHUD?.percent {
                    let label = volume ? "Volume" : "Brightness"
                    owner.feedback.show("\(label) \(preview.percent)% on lift",icon:volume ? "speaker.wave.2.fill":"sun.max.fill",still:owner.reduce,style:owner.config.hudStyle,untilLift:true)
                }
                lastHUD = preview
            }
        } else {
            motion.release()
            if lastHUD != nil && effect == nil { owner.feedback.closePreview(); lastHUD = nil }
        }
        guard let effect, let trigger = router.matched, !contacting,
              NSWorkspace.shared.frontmostApplication?.bundleIdentifier == app else { return }
        owner.perform(effect,from:app,trigger:trigger,baseline:baseline,soundBase:soundBase,precise:router.precise)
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

@MainActor final class Feedback {
    static func tick(_ config: Config) {
        guard config.haptics else { return }
        let style = config.hapticStyle
        NSHapticFeedbackManager.defaultPerformer.perform(style == "light" ? .alignment : style == "strong" ? .generic : .levelChange,performanceTime:.now)
    }
    private var panel: NSPanel?
    private var hide: Task<Void,Never>?
    var timeline = FeedbackTimeline()
    func closePreview() { if timeline.holding { close() } }
    func close() {
        timeline.close()
        hide?.cancel()
        panel?.orderOut(nil)
    }
    func show(_ message: String, icon: String, still: Bool, style: String? = nil,
              untilLift: Bool = false, action: UUID? = nil) {
        guard let screen = NSScreen.main else { close(); return }
        timeline.present(action:action,untilLift:untilLift)
        let box = panel ?? NSPanel(contentRect:NSRect(x:0,y:0,width:330,height:52),
            styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        panel = box
        box.level = .floating; box.hidesOnDeactivate = false; box.ignoresMouseEvents = true
        box.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        box.backgroundColor = .clear; box.isOpaque = false; box.hasShadow = true
        let light = style == "light" || (style != "dark" && NSApp.effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .aqua)
        let colors = light ? [Color.white,Color(rgb:0xd3efff)] : [Color(rgb:0x14223b),Color(rgb:0x104e78)]
        box.contentView = NSHostingView(rootView:Label(message,systemImage:icon).font(.headline)
            .foregroundStyle(light ? Color(rgb:0x132b42) : .white).padding(.horizontal,20).frame(width:330,height:52)
            .background(LinearGradient(colors:colors,startPoint:.leading,endPoint:.trailing),in:Capsule()))
        let position = LevelPosition(rawValue:UserDefaults.standard.string(forKey:LevelPosition.key) ?? "") ?? .top
        guard let origin = PanelPlacement.level(size:box.frame.size,position:position,visible:screen.visibleFrame)
        else { close(); return }
        box.setFrameOrigin(origin)
        hide?.cancel()
        box.alphaValue = 1; box.orderFrontRegardless()
        guard !untilLift else { return }
        hide = Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.milliseconds(1100)) } catch { return }
            if !still && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                for i in (0..<10).reversed() {
                    guard !Task.isCancelled else { return }
                    box.alphaValue = Double(i)/10
                    do { try await Task.sleep(for:.milliseconds(16)) } catch { return }
                }
            }
            guard !Task.isCancelled else { return }
            self?.timeline.close()
            box.orderOut(nil)
        }
    }
}
