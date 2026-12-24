import AppKit
import FlowCore

/// In-memory feedback only. No frames are saved, and no action driver is
/// available to a lesson. The helper stops on success or loss of focus.
struct LessonFeedback: Equatable {
    enum Phase { case idle, connecting, ready, moving, retry, success, stopped }
    var phase: Phase = .idle
    var text = ""
    var point: CGPoint?
    var running: Bool { [.connecting,.ready,.moving,.retry].contains(phase) }
}

struct GuidedLesson {
    let route: LiveRoute
    let config: Config
    let app: String
    let pin: String?
    private var router = LiveRouter()
    private var guide: EdgeGuidance?
    private var down = false
    private var correctStart = false
    private var tapAt: Double?

    init(edge: Trigger, config: Config, app: String, pin: String?) {
        route = LiveRoute(edge,config:config,app:app,pinned:pin,soundEnabled:true)
        self.config = config
        self.app = app
        self.pin = pin
    }

    var turnReady: Bool {
        correctStart && !route.trigger.doubleTap && router.turnReady && router.activeSupported
    }

    var start: String {
        let location: String
        switch route.trigger {
        case .corner: location = "top-right corner"
        case .media: location = "bottom center"
        default: location = "middle of the " + route.trigger.rawValue.lowercased()
        }
        let key = route.tuning.key.map { "Hold \($0.rawValue), then immediately " } ?? ""
        let verb = key.isEmpty ? "Touch" : "touch"
        return key + verb + " the \(location)."
    }

    @discardableResult mutating func sample(_ keys: Press, time: Double, button: Bool) -> Bool {
        router.sample(keys,at:time,button:button)
        if let tapAt, !down, time-tapAt > 0.45 {
            interrupt()
            return true
        }
        return false
    }

    mutating func interrupt() {
        router = LiveRouter()
        down = false
        correctStart = false
        guide = nil
        tapAt = nil
    }

    mutating func receive(_ frame: Frame, keys: Press, button: Bool) -> LessonFeedback? {
        guard !frame.approaching else { return nil }
        let touching = frame.count > 0
        if !down && !touching { return nil }
        let selected = route.trigger
        if !down {
            let zone = Recognizer().zone(frame,config)
            correctStart = zone == (selected == .media ? .bottom : selected)
            guide = EdgeGuidance(frame,config:config,app:app,pin:pin,sound:true)
        }
        down = touching
        let effect = router.receive(frame,config:config,app:app,pinned:pin,current:keys,button:button,soundEnabled:true)
        let point = frame.count == 1 ? CGPoint(x:min(1,max(0,frame.x)),y:1-min(1,max(0,frame.y))) : nil
        if !touching, correctStart, effect != nil, router.matched == selected {
            return LessonFeedback(phase:.success,text:"\(selected.rawValue) recognized.")
        }
        if frame.count > 1 || button || router.turnMiss == .extraTouch || router.turnMiss == .click {
            return LessonFeedback(phase:.retry,text:"Lift your hand. Use one finger without clicking.",point:point)
        }
        guard correctStart else {
            return LessonFeedback(phase:.retry,text:"Start closer to the edge. " + start,point:point)
        }
        if let reason = router.turnMiss, [.keyMissing,.key,.keyEarly,.keyChanged].contains(reason) {
            let message = route.tuning.key.map { "Lift and release the keys. Hold \($0.rawValue) just before touching." }
            return LessonFeedback(phase:.retry,text:message ?? "Release all keys. " + start,point:point)
        }
        if selected.doubleTap {
            if !touching {
                let tapPending = router.matched == nil && !router.cancelled && router.turnMiss == nil &&
                    router.pendingTap == selected
                tapAt = tapPending ? frame.time : nil
                return LessonFeedback(phase:tapPending ? .ready:.retry,text:tapPending ?
                    (route.tuning.key == nil ? "Tap again in the same spot." : "Tap again in the same spot. Keep the key held.") : "Use two quick taps in the same spot.")
            }
            return LessonFeedback(phase:.moving,text:tapAt != nil ? "Lift to finish the second tap." : "Tap twice lightly in the same spot.",point:point)
        }
        if touching && !router.cancelled && route.tuning.reachedSlide(router.travel) {
            return LessonFeedback(phase:.moving,text:"Lift now to finish.",point:point)
        }
        let hint = guide?.hint(router:router,down:touching,matched:false) ?? route.movementHint
        if !touching && (router.matched != nil || (selected == .bottom && router.turnMiss == nil && router.travel == 0)) {
            return LessonFeedback(phase:.retry,text:"Keep your finger down through the slide. " + route.movementHint)
        }
        return LessonFeedback(phase:touching && !router.cancelled ? .moving:.retry,text:hint,point:point)
    }
}

extension Workspace {
    var lessonFocused: Bool { lessonBlocker == nil }

    private var lessonBlocker: String? {
        let focus = "Click the FLOW window, then choose Try again."
        guard page == .setup else { return "Open Learn FLOW to practice." }
        guard !paused, !needsRecovery else { return "Resume FLOW before practicing." }
        guard !live, !sound.enabled, !stabilize, !sound.pending else {
            return "Stop live controls before practicing."
        }
        guard !menuPresented else { return "Close the menu bar panel and try again." }
        guard acceptsBackgroundGestures, issue == nil else { return "Close the open dialog to practice." }
        #if DEBUG
        if let focused = input.testLessonFocus { return focused ? nil : focus }
        #endif
        guard let window = lessonWindow.window else { return "Reopen Learn FLOW from Controls to practice." }
        guard window.attachedSheet == nil, NSApp.modalWindow == nil else { return "Close the dialog to practice." }
        guard NSApp.isActive && window.isKeyWindow else { return focus }
        return nil
    }

    func startLesson() {
        guard !lesson.running else { return }
        if let reason = lessonBlocker {
            lesson = LessonFeedback(phase:.stopped,text:reason)
            return
        }
        let session = GuidedLesson(edge:lessonEdge,config:config,app:front.isEmpty ? "*" : front,pin:pinned)
        guard session.route.supported else {
            lesson = LessonFeedback(phase:.stopped,text:"This gesture is off in the active profile.")
            return
        }
        lesson = LessonFeedback(phase:.connecting,text:"Connecting to your trackpad…")
        input.begin(self,practice:session)
    }

    func stopLesson(_ reason: String = "") {
        guard lesson.running else { return }
        input.stop()
        lesson = LessonFeedback(phase:reason.isEmpty ? .idle:.stopped,text:reason)
    }
}
