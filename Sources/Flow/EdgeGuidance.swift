import FlowCore

/// Explain the live decision without storing a touch path or running a second detector.
struct EdgeGuidance {
    private let route: LiveRoute
    private let tap: LiveRoute?
    private let applyOnLift: Bool

    init?(_ frame: Frame, config: Config, app: String, pin: String?, sound: Bool, keys: Press = .clear, edge chosen: Trigger? = nil) {
        guard frame.count == 1, let edge = chosen ?? Recognizer().zone(frame,config,corners:config.corners(app:app,pinned:pin,press:keys)) else { return nil }
        route = LiveRoute(edge,config:config,app:app,pinned:pin,soundEnabled:sound)
        applyOnLift = config.applyOnLift == true
        // While its key is held, a middle tap is what the finger is here for.
        let shared = edge == .bottom ? Trigger.media:config.middle(edge,app:app,pinned:pin,press:keys)
        tap = shared.map { LiveRoute($0,config:config,app:app,pinned:pin,soundEnabled:sound) }
    }

    func hint(router: LiveRouter, down: Bool, matched: Bool, adjusting: Bool = false) -> String? {
        if matched { return nil }
        let edge = route.trigger
        let along = edge.vertical ? "up or down" : "left or right"
        let inward = route.inwardMove
        let binding = router.matched?.tapEdge != nil ? tap ?? route : route
        if !binding.supported {
            switch binding.match.action {
            case .volume, .mute: return "Turn on Sound below to use \(binding.trigger.rawValue.lowercased())."
            default: return binding.movementHint
            }
        }
        switch router.turnMiss {
        case .click, .extraTouch: return "Use one finger. Touch lightly without clicking."
        case .keyMissing, .keyEarly, .keyChanged, .key:
            if let key = route.tuning.key {
                if route.tuning.fresh { return "Press \(key.rawValue) just before touching the edge. Hold it until you lift." }
                return "Lift your finger. Hold \(key.rawValue) through the gesture, then release."
            }
            return "Release the keys and start again with one finger."
        case .earlyTurn, .tooShort: return "\(inward) first, then slide \(along) without lifting."
        case .tooFar: return "Turn sooner. \(inward), then slide \(along)."
        case .drift, .wrongDirection: return "After the bend, slide straight \(along) and lift."
        case .offEdge where route.tuning.isEasy: return "Start closer to the edge. " + route.movementHint
        case .offEdge: return "Start closer to the middle of the \(edge.rawValue.lowercased())."
        case .interrupted: return "Lift and start again. " + route.movementHint
        case .shortSlide: return "Slide farther \(along) before lifting."
        case nil: break
        }
        if router.cancelled { return "Lift and start again. " + route.movementHint }
        if !down {
            if edge.doubleTap || (tap?.supported == true && router.pendingTap == tap?.trigger) {
                return router.reason
            }
            if router.travel != 0 { return "Slide farther \(along) before lifting." }
            return route.movementHint
        }
        if edge.doubleTap { return route.movementHint }
        if adjusting || route.reachedSlide(router.travel) {
            switch route.match.action {
            case .tools: return "Lift to open Quick Tools."
            case .tracks: return "Lift to change tracks."
            case .seek: return "Lift to skip 15 seconds."
            case .apps: return "Lift to switch apps."
            case .desktops: return "Lift to switch desktops."
            case .window: return "Lift to arrange the window."
            case .zoom: return "Lift to zoom."
            case .tabs: return "Lift to switch tabs."
            case .history: return "Lift to undo or redo."
            case .keys: return "Lift to press the keys."
            case .shortcut: return "Lift to run the shortcut."
            case .volume, .brightness, .keylight, .micLevel, .warmth:
                let level = route.match.action.rawValue.lowercased()
                return applyOnLift ? "Lift to apply the new \(level)." : "Slide to adjust \(level). Lift to finish."
            default: return route.movementHint
            }
        }
        if router.turnReady { return "Turn now. Slide \(along) about \(route.tuning.centerTurn ? 3 : 2) cm." }
        if route.tuning.usesTurn { return "\(edge.rawValue) detected. \(inward)." }
        return route.movementHint
    }
}
