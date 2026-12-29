import AppKit
import FlowCore

extension OutputSound {
    /// Derive feedback from the readback, never from the requested mute state.
    var feedbackSymbol: String {
        if pending { return "hourglass" }
        guard let current, current.summary == status else { return "exclamationmark.triangle" }
        return current.muted ? "speaker.slash" : "speaker.wave.2.fill"
    }
    var muteFeedback: String {
        guard let current, !current.muted, current.summary == status else { return status }
        return "Unmuted • \(current.levelText)"
    }
    /// The last level read back. While a change settles this is still the old
    /// one, so the display waits for the output instead of guessing.
    var reading: LevelReading? {
        guard let current, pending || current.summary == status else { return nil }
        return LevelReading(kind:.volume,value:current.value,muted:current.muted)
    }
}

extension Workspace {
    func refreshDevices() {
        sound.refresh()
        light = DisplayLight.read() ?? (DisplayLight.loading ? light:nil)
        let id = UUID()
        reading = id
        Playback.snapshot { [weak self] pid,playing in
            guard let self, self.reading == id else { return }
            let name = pid.flatMap { NSRunningApplication(processIdentifier:$0)?.localizedName }
            self.player = name ?? (Playback.available ? "System player" : "Unavailable")
            self.isPlaying = name == nil ? nil : playing
        }
    }
    @discardableResult
    func brightness(_ target: Double, from source: ScreenLevel, driver: BrightnessDriver = DisplayLight.driver) -> ScreenLevel? {
        guard !showingEveryday, !paused, !needsRecovery, !runtime.running, !runtime.capturing else { return nil }
        let result = driver.apply(target,from:source,drift:BrightnessDriver.ambientDrift)
        // Another screen or the keyboard must not replace the slider in Controls.
        if driver.name == "Brightness", light == nil || (light?.display == source.display && (result.level.map { $0.display == source.display } ?? true)) { light = result.level }
        controlNote = result.note
        return result.verified ? result.level : nil
    }
    @discardableResult func media(_ command: MediaCommand) -> Bool {
        guard !showingEveryday, !paused, !needsRecovery, !runtime.running, !runtime.capturing else { return false }
        let ok = Playback.request(command)
        controlNote = ok ? "\(command.title) sent to macOS" : "Playback unavailable. Open a media app."
        Task { @MainActor [weak self] in
            try? await Task.sleep(for:.milliseconds(380))
            self?.refreshDevices()
        }
        return ok
    }
    var canEnableLive: Bool {
        !showingEveryday && !paused && !live && !needsRecovery && !runtime.running && !runtime.capturing &&
            !page.isPracticePage && draft == nil && picker == nil && !volumeStrip.visible && !sound.pending &&
            config.error == nil
    }
    func enableLive() {
        guard canEnableLive else { return }
        cancelResume()
        if preferences != nil { stabilize = keepsPointerStill && SystemAccess.trusted() }
        lastAction = ""
        gestureHint = nil
        live = true; liveNote = "Connecting…"
        input.begin(self)
    }
    /// Any deliberate stop also forgets a waiting resume. See suspendLive.
    /// A deliberate stop also stays off at the next launch.
    func endLive(_ reason: String = "Off", forget: Bool = true) {
        if forget { LiveResume.forget(preferences) }
        settleTask?.cancel()
        cancelResume()
        resuming = nil
        if lesson.running {
            lesson = LessonFeedback(phase:.stopped,text:reason == "Off" ? "Practice stopped." : reason)
        }
        input.stop(); feedback.close(); feedback.cancelTicks(); volumeStrip.close()
        sound.enabled = false; stabilize = false; screenEdge.stop()
        live = false; liveNote = reason; gestureHint = nil
    }
    /// Only a state read back from the device may show as on or muted.
    static func microphoneSymbol(_ note: String) -> String {
        if note == "Microphone muted" || note.hasSuffix("• Muted") { return "mic.slash.fill" }
        return note == "Microphone on" || note.hasSuffix("• On") ? "mic.fill" : "exclamationmark.triangle"
    }
    private func runCommand(_ effect: LiveEffect, in target: LiveTarget) -> (String,String) {
        switch effect {
        case .app(let forward):
            guard let name = commands.app(forward) else { return ("No other app on this desktop","rectangle.on.rectangle") }
            return (name,"rectangle.on.rectangle")
        case .desktop(let right):
            return (commands.desktop(right) ?? effect.title,"rectangle.split.3x1")
        case .system(let action):
            // FLOW's own window would receive these, including Close.
            if action.pressesKeys && target.inControls { return ("Use this gesture in another app","info.circle") }
            let problem = commands.system(action)
            if action == .awake && problem == nil {
                let on = StayAwake.shared.on
                return (on ? "Keeping your Mac awake":"Your Mac can sleep again",on ? action.icon:"moon.zzz.fill")
            }
            return (problem ?? effect.title,problem == nil ? action.icon:"exclamationmark.triangle")
        case .keys, .window:
            // FLOW's own window would receive the keys, including Quit.
            guard !target.inControls else { return ("Use this gesture in another app","info.circle") }
            guard commands.trusted() else { return (CommandDriver.accessNote,"exclamationmark.triangle") }
            if case .window(let move) = effect { return (commands.window(move),"rectangle.lefthalf.filled") }
            guard case .keys(let stroke) = effect, commands.press(stroke) else { return ("Couldn’t press those keys","exclamationmark.triangle") }
            return (effect.title,"command")
        default: return ("","")
        }
    }

    // Approval belongs to this Mac. It never enters an exported profile.
    static let approvedKey = "shortcuts.approved"
    func approveShortcut(_ name: String) {
        guard Tool.shortcut(name) != nil, !approvedShortcuts.contains(name) else { return }
        approvedShortcuts.append(name)
        preferences?.set(approvedShortcuts,forKey:Self.approvedKey)
    }
    func revokeShortcut(_ name: String) {
        approvedShortcuts.removeAll { $0 == name }
        preferences?.set(approvedShortcuts,forKey:Self.approvedKey)
    }
    func reviewShortcut(_ name: String, context: String) {
        guard let match = Match.review(name), let item = match.tools.first else { return }
        presentTools(match,context:context)
        open(item,direct:true)
    }

    func perform(_ effect: LiveEffect, from target: LiveTarget, trigger: Trigger, baseline: ScreenLevel?,
                 soundBase: SoundSnapshot? = nil, precise: Bool? = nil, stroke: LevelStroke? = nil,
                 display: BrightnessDriver = DisplayLight.driver) {
        guard live, liveTarget == target else { return }
        let app = target.foreground
        let origin = NSRunningApplication.runningApplications(withBundleIdentifier:app).first?.localizedName ?? "App"
        let prefix = "\(origin) • \(trigger.rawValue) • "
        let label: String
        let symbol: String
        var reading: LevelReading?
        let id = UUID()
        let settled: (OutputSound) -> Void = { [weak self] sound in
            guard let self, self.live else { return }
            let update = self.feedback.timeline.update(for:id)
            guard update != .ignore else { return }
            let result = effect == .mute ? sound.muteFeedback : sound.status
            self.lastAction = prefix + result
            guard update == .historyAndHUD, self.config.hud, self.liveTarget == target else { return }
            self.feedback.show(result,icon:sound.feedbackSymbol,level:sound.reading,still:self.reduce,style:self.config.hudStyle,action:id)
        }
        switch effect {
        case .volume(let change):
            guard sound.enabled, let base = soundBase else {
                lastAction = prefix + (sound.pending ? "Sound is busy. Try again." : sound.status)
                return
            }
            let level = stroke?.requested ?? LiveRoute.level(base:base.value,change:change,precise:precise ?? config.precise,minimum:0)
            stroke?.sound = nil
            label = sound.apply(level,from:base,verified:{ [weak stroke] actual in
                stroke?.sound = actual
            },onDeferredResult:settled)
            symbol = sound.feedbackSymbol; reading = sound.reading
        case .mute:
            guard sound.enabled, let base = soundBase else {
                lastAction = prefix + (sound.pending ? "Sound is busy. Try again." : sound.status)
                return
            }
            sound.toggleMute(from:base,onDeferredResult:settled)
            label = sound.muteFeedback
            symbol = sound.feedbackSymbol; reading = sound.reading
        case .brightness(let delta):
            guard let base = baseline else {
                label = "Display changed or unavailable"
                symbol = "exclamationmark.triangle"
                break
            }
            let level = stroke?.requested ?? LiveRoute.level(base:base.value,change:delta,precise:precise ?? config.precise)
            let verified = brightness(level,from:base,driver:display)
            stroke?.screen = verified
            reading = verified.map { LevelReading(kind:.brightness,value:$0.value) }
            label = controlNote; symbol = verified == nil ? "exclamationmark.triangle":"sun.max.fill"
        case .dial(let dial,let delta):
            guard let base = baseline else {
                label = MenuSession.issue(dial,sound:true,display:true,playback:true) ?? dial.rawValue + " unavailable"
                symbol = "exclamationmark.triangle"
                break
            }
            let level = stroke?.requested ?? LiveRoute.level(base:base.value,change:delta,precise:precise ?? config.precise,minimum:0)
            let verified = brightness(level,from:base,driver:display)
            stroke?.screen = verified
            reading = verified.map { LevelReading(kind:.init(dial),value:$0.value) }
            label = controlNote; symbol = verified == nil ? "exclamationmark.triangle":dial.icon
        case .microphone:
            label = commands.microphone()
            symbol = Self.microphoneSymbol(label)
        case .keys, .window, .desktop, .app, .system:
            (label,symbol) = runCommand(effect,in:target)
        case .shortcut(let name):
            symbol = "sparkles.rectangle.stack"
            guard approvedShortcuts.contains(name) else {
                label = "Review “\(name)” first"
                reviewShortcut(name,context:origin)
                break
            }
            label = commands.shortcut(name) { [weak self] ok in
                guard let self, self.live, self.feedback.timeline.latestAction == id else { return }
                self.lastAction = prefix + (ok ? "“\(name)” finished" : "“\(name)” didn’t finish")
                if self.config.hud, !ok { self.feedback.show("“\(name)” didn’t finish",icon:"exclamationmark.triangle",still:self.reduce,style:self.config.hudStyle,action:id) }
            } ? "Running “\(name)”" : "“\(name)” is already running"
        case .media(let command):
            media(command)
            label = controlNote; symbol = "music.note"
        case .tools(let rule):
            presentTools(rule,context:origin)
            label = "Quick Tools"; symbol = "square.grid.2x2.fill"
        }
        feedback.timeline.latestAction = id
        // If the user disables sound during verification the callback is
        // cancelled. Keep history accurate even when there is no readback.
        switch effect {
        case .mute where sound.pending: lastAction = prefix + "Mute toggle requested"
        case .volume where sound.pending: lastAction = prefix + "Volume change requested"
        default: lastAction = prefix + label
        }
        if config.hud { feedback.show(label,icon:symbol,level:reading,still:reduce,style:config.hudStyle,action:id) }
    }
}
