import Foundation

package enum MediaCommand: Int32, Equatable {
    case toggle = 2, next = 4, previous = 5, back = 12, ahead = 13
    package var title: String {
        switch self {
        case .toggle: "Play / pause"
        case .next: "Next track"
        case .previous: "Previous track"
        case .back: "Back 15 seconds"
        case .ahead: "Ahead 15 seconds"
        }
    }
}

package enum LiveEffect: Equatable {
    case volume(Double), mute
    case brightness(Double), dial(Action,Double)
    case microphone, system(Action), keys(KeyStroke), shortcut(String)
    case app(Bool), desktop(Bool), window(WindowMove)
    case media(MediaCommand)
    case tools(Match)
}

package struct LiveRoute {
    package let trigger: Trigger
    package let match: Match
    package let tuning: Tuning
    let soundEnabled: Bool
    package init(_ trigger: Trigger, config: Config, app: String, pinned: String?, soundEnabled: Bool = false) {
        self.soundEnabled = soundEnabled
        self.trigger = trigger
        match = config.resolve(trigger,app:app,pinned:pinned)
        // Bottom swipes and double-taps are evaluated from the same initial contact.
        let edge: Trigger = trigger == .media ? .bottom : trigger
        let mode = config.tuning(for:edge,app:pinned ?? app)
        tuning = trigger == .media ? mode.tapMode : mode
    }
    package var instruction: String {
        if trigger.doubleTap {
            guard let key = tuning.key else { return "Tap twice" }
            return (tuning.fresh ? "Fresh " : "") + key.rawValue + " + Tap twice"
        }
        return tuning.caption
    }
    package var acceptsPrecisionChord: Bool {
        supported && (tuning.key == .shift || tuning.key == .option)
            && match.action.isLevel
    }
    package var supported: Bool {
        switch match.action {
        case .mute,.volume: soundEnabled
        case .keys: match.detail?.forward != nil
        case .shortcut: match.detail?.shortcut != nil
        case .off: false
        default: true
        }
    }
    var startsEarly: Bool { tuning.isEasy && match.action.isLevel }
    package var minimumSlide: Double { startsEarly ? Tuning.earlySlide(trigger) : tuning.minimumSlide(trigger) }
    package func reachedSlide(_ delta: Double) -> Bool { abs(delta) + 1e-12 >= minimumSlide }
    static func scaledChange(_ delta: Double, gain: Double) -> Double { delta * gain / 0.75 }
    func effect(delta: Double, config: Config) -> LiveEffect? {
        guard trigger.doubleTap || reachedSlide(delta) else { return nil }
        switch match.action {
        case .volume where soundEnabled: return .volume(Self.scaledChange(delta,gain:tuning.gain))
        case .mute where soundEnabled: return .mute
        case .brightness: return .brightness(Self.scaledChange(delta,gain:tuning.gain))
        case .tracks: return .media((delta > 0) != config.reverse ? .next : .previous)
        case .play: return .media(.toggle)
        case .next: return .media(.next)
        case .previous: return .media(.previous)
        case .tools: return .tools(match)
        case .keylight, .micLevel, .warmth: return .dial(match.action,Self.scaledChange(delta,gain:tuning.gain))
        case .seek: return .media((delta > 0) != config.reverse ? .ahead : .back)
        case .mic: return .microphone
        case .overview, .windows, .reveal, .screenshot, .lock, .launcher, .fullScreen, .minimize, .copy, .paste, .undo, .redo,
             .newTab, .closeTab, .reopenTab, .spotlight, .awake, .displayOff: return .system(match.action)
        case .zoom: return .keys(delta > 0 ? LiveEffect.zoomIn : LiveEffect.zoomOut)
        case .tabs: return .keys(delta > 0 ? LiveEffect.nextTab : LiveEffect.previousTab)
        case .history: return .system(delta > 0 ? .redo : .undo)
        case .apps: return .app(delta > 0)
        case .desktops: return .desktop(delta > 0)
        case .window:
            // Side edges move up and down. Top and bottom edges move sideways.
            return .window(trigger.vertical ? (delta > 0 ? .fill : .restore) : (delta > 0 ? .right : .left))
        case .keys:
            guard let forward = match.detail?.forward else { return nil }
            return .keys(delta < 0 ? match.detail?.backward ?? forward : forward)
        case .shortcut: return match.detail?.shortcut.map { .shortcut($0) }
        default: return nil
        }
    }
    /// How far a level has moved while the finger is still down. A slide is only
    /// trusted after `minimumSlide`, so applying all of it at once would jump.
    /// Begin with one small step, run a little faster until the level has caught
    /// up with the finger, then follow it exactly.
    package func eased(_ change: Double) -> Double {
        let first = Self.scaledChange(minimumSlide,gain:tuning.gain), size = abs(change)
        let opening = min(0.01,first)
        guard first > 0, size.isFinite else { return change }
        let moved = size <= first ? size*opening/first:min(size,opening+(size-first)*2.2)
        return change < 0 ? -moved:moved
    }
    /// Live slides move in the 1% steps the display shows. An output that rounds
    /// to wider steps keeps 1/16.
    package static func liveLevel(base: Double, change: Double, coarse: Bool, minimum: Double) -> Double {
        guard !coarse else { return level(base:base,change:change,precise:false,minimum:minimum) }
        return max(minimum,(min(1,max(0,base+change))*100).rounded()/100)
    }
    package static func level(base: Double, change: Double, precise: Bool, minimum: Double = 0.05) -> Double {
        let steps = precise ? 64.0 : 16.0
        return max(minimum,min(1,base + (change * steps).rounded()/steps))
    }
}

package enum Press: Equatable {
    case clear, one(Key), precision, mixed
}

/// A live action is proposed exactly once, on lift. Cancellations persist until
/// all contacts end. A profile switch also invalidates an incomplete tap pair.
package struct LiveRouter {
    private var detector = Recognizer()
    private var press: Press = .clear
    private var pressedAt: Double?
    private var sampled = false
    private var active: LiveRoute?
    private var previous: Frame?
    private var blocked = false
    private var displacement: Double?
    private var context: String?
    private var pin: String?
    private var first: Frame?
    private var sizes = [Double]()
    private var wideFrames = 0
    /// Contact area in square millimeters. A fingertip measures about 57 and
    /// a fast swipe can smear it to 119. A resting palm is above 370. A finger
    /// that lands half on the edge starts far smaller, so growth alone says nothing.
    static func isPalm(_ area: Double, normal: Double) -> Bool {
        area > 250 || (area > 140 && area > normal * 2.4)
    }
    private var peakSlide = 0.0
    package private(set) var precise = false
    /// The double tap sharing this contact, and whether a slide is ruled out.
    private var middle: Trigger?
    private var tapOnly = false
    /// Landed where two edges meet, and the finger has not picked one yet.
    private var undecided = false
    /// Both keys held: a live level moves at half the speed of the finger.
    package private(set) var slow = false
    package private(set) var reason = "Start on an edge."
    package private(set) var travel = 0.0
    package private(set) var preview: Double?
    /// Only used after a valid level preview has crossed the activation
    /// threshold. Continue tracking back through the origin on reversal.
    package var continuedLevelChange: Double? {
        guard !cancelled, let active, active.supported, let displacement,
              active.match.action.isLevel else { return nil }
        return LiveRoute.scaledChange(displacement,gain:active.tuning.gain)
    }
    /// The change to show while sliding, for a level that follows the finger.
    package func eased(_ change: Double) -> Double { (active?.eased(change) ?? change) * (slow ? 0.5:1) }
    package var action: Action? { active?.match.action }
    package var pendingTap: Trigger? { detector.pendingTap }
    package var activeSupported: Bool { active?.supported == true }
    package var turnReady: Bool { detector.turnReady && !blocked }
    /// A one-time action that would run if the finger lifted now.
    package var armed: Bool {
        guard !cancelled, let active, active.supported, !active.match.action.isLevel, !active.trigger.doubleTap, let displacement else { return false }
        return active.reachedSlide(displacement)
    }
    package var cancelled: Bool { blocked || detector.cancelled }
    package var zone: Trigger? { active?.trigger }
    package private(set) var turnMiss: TurnMiss?
    private mutating func reject(_ why: String, _ issue:TurnMiss = .interrupted) {
        if turnMiss == nil { turnMiss = issue }
        reason = why
        interrupt()
    }
    package private(set) var matched: Trigger?
    package init() {}

    package mutating func interrupt() {
        detector = Recognizer()
        blocked = first != nil
        active = nil; displacement = nil; preview = nil
        pressedAt = nil; sampled = false
    }
    package mutating func sample(_ current: Press, at time: Double, button: Bool) {
        if first != nil && (button || current != press) { reject(button ? "A click or drag cancelled the gesture." : "The modifier changed during contact.",button ? .click:.keyChanged) }
        if first == nil && button { interrupt() }
        if current != press {
            if first == nil { detector = Recognizer() }
            let chord = current == .precision && (press == .one(.option) || press == .one(.shift))
            pressedAt = sampled && (press == .clear || chord) ? time : nil
            press = current
        }
        sampled = true
    }

    private func slides(_ edge: Trigger, from start: Frame, config: Config, app: String) -> Bool {
        config.tuning(for:edge,app:pin ?? app).isEasy && Recognizer.insideEasy(start,edge:edge)
            && (!edge.vertical || (config.start...config.end).contains(start.y))
    }
    /// Wait until the finger has clearly left the spot, so a double tap there
    /// still works, then hand the whole stroke to the edge it follows.
    private mutating func chooseEdge(_ frame: Frame, from start: Frame, config: Config, app: String, soundEnabled: Bool) {
        // Millimeters on a 122 x 74 mm pad. The axes are not to the same scale.
        let dx = abs(frame.x-start.x), dy = abs(frame.y-start.y), across = dx*122, along = dy*74
        let tapping = active?.trigger.isSpot == true && hypot(dx,dy) < 0.03
        guard !tapping, hypot(across,along) >= 2, let meeting = Recognizer.cornerEdges(start,config) else { return }
        // A diagonal start gets a little longer to show its direction.
        if max(across,along) < 1.4*min(across,along), hypot(across,along) < 5 { return }
        undecided = false
        let edge = along >= across ? meeting.side:meeting.end
        guard edge != active?.trigger, slides(edge,from:start,config:config,app:app) else { return }
        active = LiveRoute(edge,config:config,app:app,pinned:pin,soundEnabled:soundEnabled)
        middle = nil; tapOnly = false; turnMiss = nil; displacement = nil; preview = nil
        detector = Recognizer()
        _ = detector.receive(Frame(previous?.time ?? start.time,start.x,start.y,id:start.id),config:config,held:true,recent:true,
                             allowTap:false,early:active?.startsEarly == true,start:edge)
    }

    package mutating func receive(_ frame: Frame, config: Config, app: String, pinned: String? = nil,
                                  current: Press, button: Bool = false, soundEnabled: Bool = false) -> LiveEffect? {
        matched = nil
        if app != context || pin != pinned {
            if context != nil { reject("The active app or pinned profile changed.") }
            context = app; pin = pinned
        }
        sample(current,at:frame.time,button:button)
        if frame.approaching {
            if first != nil { reject("Contact interrupted before lift.") }
            return nil
        }
        if let route = active, route.soundEnabled, !soundEnabled, route.match.action == .volume || route.match.action == .mute {
            reject("Sound was switched off.")
        }
        defer {
            previous = frame
            if frame.count == 0 {
                first = nil; active = nil; displacement = nil; blocked = false; preview = nil; undecided = false
            }
        }
        if let last = previous, last.count > 0 && !(0...0.10).contains(frame.time-last.time) {
            reject("Input stalled. Lift and retry.")
        }
        if let released = frame.releasedID, let first, released != first.id {
            reject("Finger changed at lift. Try again.")
            return nil
        }
        if first == nil && frame.count > 0 {
            first = frame
            if !blocked { turnMiss = nil }
            sizes.removeAll(keepingCapacity:true); wideFrames = 0
            precise = config.precise; slow = false; travel = 0; peakSlide = 0
            reason = "Move farther along the edge, then lift."
            guard frame.count == 1, !button else { reject(button ? "Click or drag ignored." : "Multiple contacts ignored.",button ? .click:.extraTouch); return nil }
            var zone = detector.zone(frame,config,corners:config.corners(app:app,pinned:pinned,press:current))
            let meeting = current == .clear ? Recognizer.cornerEdges(frame,config):nil
            undecided = [meeting?.side,meeting?.end].contains { $0.map { slides($0,from:frame,config:config,app:app) } == true }
            // Too high or low for the side, but the other edge is right here.
            if zone == nil, undecided, let meeting { zone = meeting.end }
            // A tap in the middle also works where its slide may not begin.
            middle = nil; tapOnly = false
            if zone?.isSpot != true, let edge = Recognizer.middle(frame,config.width)?.tapEdge {
                middle = config.middle(edge,app:app,pinned:pinned,press:current)
            }
            guard let edge = middle?.tapEdge ?? zone else { reject("Contact began outside the active zones.",.offEdge); return nil }
            let route = LiveRoute(edge,config:config,app:app,pinned:pinned,soundEnabled:soundEnabled)
            let mode = route.tuning
            let activation = mode.bottomTapKey != nil && current != .clear ? mode.tapMode : mode
            let wanted = activation.key.map(Press.one) ?? .clear
            let fresh = pressedAt.map { (-0.02...0.5).contains(frame.time-$0) } ?? false
            let chord = config.precisionChord == true && current == .precision && route.acceptsPrecisionChord
            // Precise top and bottom turns hold Option. Keep that habit working in Easy.
            let habit = mode.isEasy && !edge.vertical && current == .one(.option)
            tapOnly = middle != nil && (zone != edge || !(current == wanted || chord || habit))
            guard current == wanted || chord || habit || tapOnly else {
                reject("Expected " + route.instruction + ".",current == .clear && mode.key != nil ? .keyMissing : .key)
                return nil
            }
            let timed = tapOnly ? config.tuning(for:middle!,app:pinned ?? app).fresh:activation.fresh
            guard !timed || fresh else { reject("Press the key within half a second before touching.",.keyEarly); return nil }
            guard !app.isEmpty else { reject("No active app."); return nil }
            precise = config.precise || chord; slow = chord
            active = route
        }
        if undecided, frame.count == 1, !button, !blocked, let start = first, frame.id == start.id {
            chooseEdge(frame,from:start,config:config,app:app,soundEnabled:soundEnabled)
        }
        guard !blocked, !button, frame.count <= 1, let route = active, let start = first,
              frame.count == 0 || frame.id == start.id else {
            if !blocked && (frame.count > 0 || button) { reject(button ? "Click or drag ignored." : "Extra contact or finger change.") }
            return nil
        }
        if frame.count > 0 {
            guard (0...1).contains(frame.x), (0...1).contains(frame.y), frame.area >= 0, frame.area.isFinite else {
                reject("Invalid trackpad sample."); return nil
            }
            if frame.area > 0 {
                if sizes.count < 12 { sizes.append(frame.area) }
                if sizes.count >= 4 {
                    let normal = sizes.sorted()[sizes.count/2]
                    wideFrames = Self.isPalm(frame.area,normal:normal) ? wideFrames + 1 : 0
                    if wideFrames >= 2 { reject("Contact widened. Lift your palm.",.extraTouch); return nil }
                }
            }
            if let delay = route.tuning.holdMS, !tapOnly, frame.time-start.time < Double(delay)/1000 {
                if hypot(frame.x-start.x,frame.y-start.y) > 0.025 { reject("Moved before the hold finished."); return nil }
                _ = detector.receive(frame,config:config,held:true,recent:true,start:route.trigger)
                reason = "Hold still for \(delay) ms before sliding."
                return nil
            }
        }
        let center = route.tuning.centerTurn && current == .clear
        let moved = frame.count > 0 && hypot(frame.x-start.x,frame.y-start.y) >= 0.03
        if tapOnly && moved {
            reject("Release the key before a slide. The key is only for double taps.",.key)
            return nil
        }
        if route.tuning.bottomTapKey != nil && current != .clear && moved && !(route.tuning.isEasy && current == .one(.option)) {
            reject("Release the key before a \(route.tuning.isEasy ? "slide" : "center turn"). The key is only for double taps.",.key)
            return nil
        }
        // Double taps keep the whole edge, so only a movement is held to the strip.
        if route.tuning.isEasy && moved && !Recognizer.insideEasy(start,edge:route.trigger) {
            reject("Start closer to the edge.",.offEdge)
            return nil
        }
        // The bottom strip shares its initial contact with a separate tap binding.
        // A fine adjustment must never arm or complete that binding.
        // Held-key taps can see incidental palm contacts while the user is
        // pointing. Reject brief contact chatter on either tap, and keep
        // bottom taps in the same central area as the illustrated turn.
        var allowTap = current != .precision
        if route.tuning.isEasy && route.tuning.bottomTapKey != nil && current == .clear { allowTap = false }
        if middle != nil { allowTap = allowTap && (frame.count > 0 || frame.time - start.time >= 0.02 - 1e-12) }
        else if !route.trigger.isSpot && route.trigger != .bottom { allowTap = false }
        else if frame.count == 0 {
            let tap = route.tuning.tapMode
            if tap.key != nil && !tap.fresh {
                allowTap = allowTap && frame.time - start.time >= 0.02 - 1e-12
                    && (route.trigger != .bottom || Recognizer.insideTap(start))
            }
        }
        let hit = detector.receive(frame,config:config,held:true,recent:true,turn:route.tuning.usesTurn,
                                   centerTurn:center,allowTap:allowTap,early:route.startsEarly,start:route.trigger,middle:middle)
        if frame.count > 0 {
            if let issue = detector.turnMiss { turnMiss = issue }
            if let hit, hit.trigger == route.trigger {
                if center {
                    if peakSlide != 0 && (peakSlide * hit.delta <= 0 || abs(peakSlide) - abs(hit.delta) > 0.075) {
                        reject("Direction changed. Lift and start again.",.drift)
                        return nil
                    }
                    if abs(hit.delta) > abs(peakSlide) { peakSlide = hit.delta }
                }
                displacement = hit.delta; travel = hit.delta
                switch route.effect(delta:hit.delta,config:config) {
                case .brightness(let change), .volume(let change), .dial(_,let change): preview = change
                default: preview = nil
                }
                reason = !route.reachedSlide(hit.delta) ? "Slide at least \(Int((route.minimumSlide*100).rounded()))% of the trackpad." : route.match.reason
            } else if displacement != nil {
                // The path left its corridor after detection.
                reject("Path left the edge corridor.")
            } else { reason = detector.message }
            return nil
        }
        if let hit, hit.trigger.doubleTap {
            matched = hit.trigger; reason = config.resolve(hit.trigger,app:app,pinned:pinned).reason
            return LiveRoute(hit.trigger,config:config,app:app,pinned:pinned,soundEnabled:soundEnabled).effect(delta:0,config:config)
        }
        guard let amount = displacement else {
            if current == .precision { reason = "Shift + Option is for level slides only." }
            else if route.trigger == .bottom || route.trigger.isSpot || middle != nil { reason = detector.message }
            return nil
        }
        guard route.reachedSlide(amount) else { return nil }
        matched = route.trigger
        return route.effect(delta:amount,config:config)
    }
}
