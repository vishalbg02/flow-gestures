import AppKit
import FlowCore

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
    func brightness(_ target: Double, display: CGDirectDisplayID) {
        guard !paused, !runtime.running else { return }
        guard DisplayLight.write(target,on:display) else {
            light = DisplayLight.read()
            controlNote = "Unable to set built-in brightness."
            return
        }
        light = ScreenLevel(display:display,value:min(1,max(0.05,target)))
        controlNote = "Brightness set to \(Int(((light?.value ?? 0)*100).rounded()))%"
    }
    @discardableResult func media(_ command: MediaCommand) -> Bool {
        guard !paused, !runtime.running else { return false }
        let ok = Playback.request(command)
        controlNote = ok ? "\(command.title) sent to macOS" : "Playback unavailable. Open a media app."
        Task { @MainActor [weak self] in
            try? await Task.sleep(for:.milliseconds(380))
            self?.refreshDevices()
        }
        return ok
    }
    func enableLive() {
        guard !paused, !live, !needsRecovery, !runtime.running, !runtime.capturing, !page.isPracticePage,
              draft == nil, picker == nil, !volumeStrip.visible, !sound.pending, config.error == nil else { return }
        lastAction = ""
        live = true; liveNote = "Connecting…"
        input.begin(self)
    }
    func endLive(_ reason: String = "Off") {
        input.stop(); feedback.close(); volumeStrip.close()
        sound.enabled = false; stabilize = false; screenEdge.stop()
        live = false; liveNote = reason
    }
    func perform(_ effect: LiveEffect, from app: String, trigger: Trigger, baseline: ScreenLevel?, soundBase: SoundSnapshot? = nil, precise: Bool? = nil) {
        guard live, acceptsBackgroundGestures,
              app == NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
              app != Bundle.main.bundleIdentifier else { return }
        let origin = NSRunningApplication.runningApplications(withBundleIdentifier:app).first?.localizedName ?? "App"
        let label: String
        let symbol: String
        switch effect {
        case .volume(let change):
            guard sound.enabled, let base = soundBase else { return }
            label = sound.apply(LiveRoute.level(base:base.value,change:change,precise:precise ?? config.precise,minimum:0),from:base)
            symbol = "speaker.wave.2.fill"
        case .mute:
            guard sound.enabled, let base = soundBase else { return }
            label = sound.toggleMute(from:base); symbol = "speaker.slash"
        case .brightness(let delta):
            guard let base = baseline, let current = DisplayLight.read(), base.display == current.display,
                  abs(base.value-current.value) < 0.015 else {
                lastAction = "Display changed or unavailable"
                if config.hud { feedback.show(lastAction,icon:"sun.max",still:reduce,style:config.hudStyle) }
                return
            }
            brightness(LiveRoute.level(base:base.value,change:delta,precise:precise ?? config.precise),display:base.display)
            label = controlNote; symbol = "sun.max.fill"
        case .media(let command):
            media(command)
            label = controlNote; symbol = "music.note"
        case .tools(let rule):
            presentTools(rule,context:origin)
            label = "Quick Tools"; symbol = "square.grid.2x2.fill"
        }
        lastAction = "\(origin) • \(trigger.rawValue) • \(label)"
        if config.hud { feedback.show(label,icon:symbol,still:reduce,style:config.hudStyle) }
    }
}
