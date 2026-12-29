import Foundation

package struct Tuning: Codable, Equatable {
    package var holdMS: Int?
    package var key: Key?
    package var fresh: Bool
    package var gain: Double
    // Missing in pre-turn profiles, which keep their original slide behavior.
    private var inward: Bool?
    package var usesTurn: Bool { inward == true }
    // A protected tap pair remains independent of a deliberate keyless bottom turn.
    package private(set) var bottomTapKey:Key?
    // Older center turns required a timed press for both taps.
    private var bottomTapFresh:Bool?
    package var centerTurn:Bool { bottomTapKey != nil && !isEasy }
    // A plain slide that must begin in a shallow strip. Missing in older profiles.
    private var easy:Bool?
    package var isEasy:Bool { easy == true }
    /// About 7 mm on every edge. Positions are fractions of the pad, which is
    /// much wider than it is tall, so the top and bottom need a larger share.
    package static func easyStrip(_ edge:Trigger) -> Double { edge.vertical ? 0.06 : 0.10 }
    /// Bottom taps keep the key they already use, so a slide needs no key
    /// and an ordinary double tap still does nothing.
    package static func easySlide(from existing:Tuning, edge:Trigger) -> Self {
        var mode = Tuning(key:nil,fresh:false,gain:existing.gain)
        mode.easy = true
        let tap = existing.tapMode
        if edge == .bottom, let key = tap.key {
            mode.bottomTapKey = key
            mode.bottomTapFresh = tap.fresh
        }
        return mode
    }
    package static func bottomCenter(from existing:Tuning) -> Self {
        var mode = Tuning(key:nil,fresh:false,gain:existing.gain,inward:true)
        mode.bottomTapKey = existing.bottomTapKey ?? existing.key ?? .option
        if existing.bottomTapKey != nil {
            mode.bottomTapFresh = existing.bottomTapFresh
        } else if existing.usesTurn && existing.key != nil && !existing.fresh {
            mode.bottomTapFresh = false
        }
        return mode
    }
    /// Older profiles could require a new Option press for each horizontal
    /// gesture. Resolve inherited and app-specific rules without rewriting the file.
    package func resolved(for edge:Trigger) -> Self {
        if edge.needsKey {
            var mode = Tuning(key:key ?? .option,fresh:false,gain:1)
            mode.fresh = fresh && key != .option
            return mode
        }
        // Keep explicitly timed straight slides protected against ordinary pointing.
        guard usesTurn, edge == .top || edge == .bottom else { return self }
        var mode = self
        if key == .option { mode.fresh = false }
        if edge == .bottom && bottomTapKey == .option { mode.bottomTapFresh = false }
        return mode
    }
    package var tapMode:Self {
        if let bottomTapKey { return Tuning(key:bottomTapKey,fresh:bottomTapFresh ?? true,gain:1) }
        return self
    }
    /// About 9 mm at the sides and 12.5 mm along the longer top and bottom.
    package func minimumSlide(_ edge:Trigger) -> Double { centerTurn ? 0.18 : edge.vertical ? 0.12 : 0.10 }
    /// An easy level slide can be corrected before the finger lifts, so it may
    /// begin after about 2.7 mm. Anything that acts once still needs the full slide.
    package static func earlySlide(_ edge:Trigger) -> Double { edge.vertical ? 0.035 : 0.022 }
    package func reachedSlide(_ delta:Double,_ edge:Trigger) -> Bool {
        // Normalized distances are differences of two positions. Ignore rounding at the boundary.
        abs(delta) + 1e-12 >= minimumSlide(edge)
    }
    package init(key: Key?, fresh: Bool, gain: Double, inward: Bool = false) {
        self.inward = inward ? true : nil
        self.key = key; self.fresh = fresh; self.gain = gain
    }
    package var caption: String {
        if centerTurn { return "Center turn · No key" }
        if isEasy { return "Easy slide" }
        if let holdMS { return "Hold \(holdMS) ms + Slide" }
        if usesTurn { return key.map { (fresh ? "Fresh " : "Hold ") + $0.rawValue + " + Turn" } ?? "Inward turn" }
        guard let key else { return "Slide only" }
        return (fresh ? "Fresh " : "") + key.rawValue + " + Slide"
    }
}

extension Config {
    /// New installations and explicit factory resets use the recommended turns.
    /// Keep Config() as the original straight-slide fixture. A missing tuning
    /// field in an existing profile must still inherit that user's base mode.
    package static let factory: Config = {
        var config = Config()
        for edge in Studio.edges {
            let turn = Tuning(key:edge.vertical ? nil:config.key,
                              fresh:false,gain:config.sensitivity,inward:true)
            config.update(edge,app:"*",tuning:turn)
        }
        return config
    }()

    /// Start with one consistent set of gestures. Presets are opt-in.
    package static let personal: Config = {
        var config = Config.factory
        config.profiles = Array(config.profiles.prefix(1))
        config.fresh = false
        config.haptics = true
        config.hapticStyle = Config.defaultHapticStyle
        return config
    }()

    package func tuning(for edge: Trigger, app: String) -> Tuning {
        let mode = profiles.first { $0.id == app }?.tuning?[edge] ?? profiles[0].tuning?[edge]
            ?? Tuning(key:key, fresh:fresh, gain:sensitivity)
        return mode.resolved(for:edge)
    }

    /// Corners that answer to the keys held right now. With any other keys the
    /// nearest edge keeps that corner, so a slide may begin at the very end.
    package func corners(app: String, pinned: String? = nil, press: Press) -> Set<Trigger> {
        Set(Trigger.spots.filter { corner in
            resolve(corner,app:app,pinned:pinned).action != .off &&
                (tuning(for:corner,app:pinned ?? app).key.map(Press.one) ?? .clear) == press
        })
    }

    /// The double tap in the middle of an edge, when these keys belong to it.
    package func middle(_ edge: Trigger, app: String, pinned: String? = nil, press: Press) -> Trigger? {
        guard let tap = edge.middleTap, tap.needsKey, resolve(tap,app:app,pinned:pinned).action != .off,
              tuning(for:tap,app:pinned ?? app).key.map(Press.one) == press else { return nil }
        return tap
    }

    /// A useful action for every double tap that is still off. Never replaces one.
    package func suggestingTaps() -> Config {
        var next = self
        let ideas: [(Trigger,Action)] = [(.corner,.mute),(.media,.play),(.topLeft,.overview),(.topMiddle,.newTab),(.leftMiddle,.copy),
            (.center,.spotlight),(.rightMiddle,.paste),(.bottomLeft,.screenshot),(.bottomRight,.reveal)]
        for (tap,action) in ideas where (profiles[0].bindings[tap] ?? .off) == .off { next.update(tap,app:"*",action:action) }
        return next
    }

    /// Trade the two sides in every profile, with their movements and details.
    package func swappingSides() -> Config {
        var next = self
        func trade<Value>(_ items: inout [Trigger:Value]) {
            let left = items[.left]
            items[.left] = items[.right]; items[.right] = left
        }
        for index in next.profiles.indices {
            trade(&next.profiles[index].bindings)
            if next.profiles[index].tuning != nil { trade(&next.profiles[index].tuning!) }
            if next.profiles[index].details != nil { trade(&next.profiles[index].details!) }
        }
        next.easy = easy?.swappingSides()
        return next
    }

    /// One speed for every edge. Movements and keys stay as they are.
    package func settingSpeed(_ gain: Double) -> Config {
        var next = self
        next.sensitivity = gain
        for index in next.profiles.indices {
            for edge in Studio.edges { next.profiles[index].tuning?[edge]?.gain = gain }
        }
        return next
    }
    package func speed(app: String) -> Double? {
        let gains = Set(Studio.edges.map { tuning(for:$0,app:app).gain })
        return gains.count == 1 ? gains.first : nil
    }

    package mutating func update(_ edge: Trigger, app: String, action: Action? = nil, detail: ActionDetail? = nil,
                                 tuning: Tuning? = nil, inherit: Bool = false) {
        guard let index = profiles.firstIndex(where: { $0.id == app }) else { return }
        if inherit, index > 0 {
            profiles[index].bindings[edge] = nil
            profiles[index].tuning?[edge] = nil
            setDetail(nil,for:edge,app:app)
            return
        }
        if let action { assign(action,to:edge,app:app) }
        if let detail, let action = profiles[index].bindings[edge], let used = detail.used(by:action) {
            setDetail(used,for:edge,app:app)
        }
        if let tuning {
            let mode = tuning.resolved(for:edge)
            // Re-selecting an existing rule must not open an empty review
            // just because its stored timing flag predates held Option.
            guard profiles[index].tuning?[edge]?.resolved(for:edge) != mode else { return }
            if profiles[index].tuning == nil { profiles[index].tuning = [:] }
            profiles[index].tuning?[edge] = mode
        }
    }
}

package enum Studio {
    package static let edges: [Trigger] = [.right,.left,.bottom,.top]
    /// Every tap that can be chosen, corners first.
    package static let allTaps: [Trigger] = Trigger.corners + [.media] + Trigger.middles + [.center]
    /// The original two taps always show. Other corners show once they do something.
    package static func taps(_ config: Config, app: String, pinned: String? = nil) -> [Trigger] {
        allTaps.filter { !Trigger.optional.contains($0) || config.resolve($0,app:app,pinned:pinned).action != .off }
    }
    package static func replay(_ elapsed: Double, base: Double) -> Double {
        let points = [base, base > 0.58 ? 0.25 : 0.90, base > 0.58 ? 0.88 : 0.27, base]
        let time = elapsed/1.05
        guard time >= 0, time < 3 else { return base }
        let i = Int(time)
        let k = (1-cos((time-Double(i))*Double.pi))/2
        return points[i]+(points[i+1]-points[i])*k
    }
    package static func select(x: Double, y: Double, current: Trigger) -> Trigger {
        let areas: [(Trigger,Double)] = [(.right,1-x),(.left,x),(.top,y),(.bottom,1-y)]
        guard let hit = areas.min(by: { $0.1 < $1.1 }), hit.1 <= 0.1 else { return current }
        return hit.0
    }
    /// The on-screen pad previews level changes without requiring a physical activation.
    package static func preview(_ base: Double, delta: Double, gain: Double, action: Action, precise: Bool) -> Double {
        guard action.isLevel else { return projected(base,delta:delta,gain:gain) }
        return LiveRoute.level(base:base,change:LiveRoute.scaledChange(delta,gain:gain),
                               precise:precise,minimum:action == .brightness ? 0.05 : 0)
    }
    package static func projected(_ base: Double, delta: Double, gain: Double) -> Double {
        min(1,max(0,base+delta*gain/0.84))
    }
    package static func readout(_ match: Match, level: Double, reverse: Bool = false) -> String {
        switch match.action {
        case .tools:
            guard !match.tools.isEmpty else { return "No tools" }
            return match.tools[max(0,min(match.tools.count-1,Int(level*Double(match.tools.count))))].title
        case .tracks:
            if (0.38...0.62).contains(level) { return "Now playing" }
            return (level < 0.38) != reverse ? "Previous" : "Next"
        case .seek: return (level < 0.5) != reverse ? "Back 15 seconds" : "Ahead 15 seconds"
        case .zoom: return level < 0.5 ? "Zoom out" : "Zoom in"
        case .tabs: return level < 0.5 ? "Previous tab" : "Next tab"
        case .history: return level < 0.5 ? "Undo" : "Redo"
        case .apps: return level < 0.5 ? "Previous app" : "Next app"
        case .desktops: return level < 0.5 ? "Desktop to the left" : "Desktop to the right"
        case .window: return level < 0.5 ? "Left half or restore" : "Right half or fill"
        case .keys:
            guard let forward = match.detail?.forward else { return "Not set up" }
            return (level < 0.5 ? match.detail?.backward ?? forward : forward).caption
        case .shortcut: return match.detail?.caption ?? "Not set up"
        case .mute: return "Toggle mute"
        case .mic: return "Toggle microphone"
        case .overview, .windows, .reveal, .screenshot, .lock, .launcher, .fullScreen, .minimize, .copy, .paste, .undo, .redo,
             .newTab, .closeTab, .reopenTab, .spotlight, .awake, .displayOff, .next, .previous: return match.action.rawValue
        case .play: return "Play / pause"
        case .off: return "Off"
        default: return "\(Int((level*100).rounded()))%"
        }
    }
}
