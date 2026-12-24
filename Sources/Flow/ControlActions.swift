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
}

extension Workspace {
    func refreshDevices() {
        sound.refresh()
        light = DisplayLight.read()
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
        let result = driver.apply(target,from:source)
        light = result.level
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
    func enableLive() {
        guard !showingEveryday, !paused, !live, !needsRecovery, !runtime.running, !runtime.capturing, !page.isPracticePage,
              draft == nil, picker == nil, !volumeStrip.visible, !sound.pending, config.error == nil else { return }
        lastAction = ""
        gestureHint = nil
        live = true; liveNote = "Connecting…"
        input.begin(self)
    }
    func endLive(_ reason: String = "Off") {
        if lesson.running {
            lesson = LessonFeedback(phase:.stopped,text:reason == "Off" ? "Practice stopped." : reason)
        }
        input.stop(); feedback.close(); feedback.cancelTicks(); volumeStrip.close()
        sound.enabled = false; stabilize = false; screenEdge.stop()
        live = false; liveNote = reason; gestureHint = nil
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
        let id = UUID()
        let settled: (OutputSound) -> Void = { [weak self] sound in
            guard let self, self.live else { return }
            let update = self.feedback.timeline.update(for:id)
            guard update != .ignore else { return }
            let result = effect == .mute ? sound.muteFeedback : sound.status
            self.lastAction = prefix + result
            guard update == .historyAndHUD, self.config.hud, self.liveTarget == target else { return }
            self.feedback.show(result,icon:sound.feedbackSymbol,still:self.reduce,style:self.config.hudStyle,action:id)
        }
        switch effect {
        case .volume(let change):
            guard sound.enabled, let base = soundBase else {
                lastAction = prefix + (sound.enabled ? "Sound is busy. Try again." : sound.status)
                return
            }
            let level = stroke?.requested ?? LiveRoute.level(base:base.value,change:change,precise:precise ?? config.precise,minimum:0)
            stroke?.sound = nil
            label = sound.apply(level,from:base,verified:{ [weak stroke] actual in
                stroke?.sound = actual
            },onDeferredResult:settled)
            symbol = sound.feedbackSymbol
        case .mute:
            guard sound.enabled, let base = soundBase else {
                lastAction = prefix + (sound.enabled ? "Sound is busy. Try again." : sound.status)
                return
            }
            sound.toggleMute(from:base,onDeferredResult:settled)
            label = sound.muteFeedback
            symbol = sound.feedbackSymbol
        case .brightness(let delta):
            guard let base = baseline else {
                label = "Display changed or unavailable"
                symbol = "exclamationmark.triangle"
                break
            }
            let level = stroke?.requested ?? LiveRoute.level(base:base.value,change:delta,precise:precise ?? config.precise)
            let verified = brightness(level,from:base,driver:display)
            stroke?.screen = verified
            label = controlNote; symbol = "sun.max.fill"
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
        if config.hud { feedback.show(label,icon:symbol,still:reduce,style:config.hudStyle,action:id) }
    }
}
