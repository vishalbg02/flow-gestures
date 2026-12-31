import AppKit
import FlowCore

/// In-memory feedback only. No frames are saved, and no action driver is
/// available to a lesson. The helper stops on success or loss of focus.
struct LessonFeedback: Equatable {
    enum Phase { case idle, connecting, ready, moving, retry, success, stopped }
    var phase: Phase = .idle
    var text = ""
    var point: CGPoint?
    // Set only once enough practice slides are measured.
    var calibration: Calibration?
    var applied = false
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
    private(set) var calibration: Calibration?

    init(edge: Trigger, config: Config, app: String, pin: String?, calibrating: Bool = false) {
        calibration = calibrating ? Calibration(edge,config:config,app:app,pinned:pin) : nil
        route = LiveRoute(edge,config:config,app:app,pinned:pin,soundEnabled:true)
        self.config = config
        self.app = app
        self.pin = pin
    }

    var turnReady: Bool {
        correctStart && !route.trigger.doubleTap && router.turnReady && router.activeSupported
    }

    // Use displacement only. Practice never reads or writes a system level.
    var levelStep: Int? {
        guard correctStart, !route.trigger.doubleTap, let change = router.preview else { return nil }
        return Int((change * (router.precise ? 64 : 16)).rounded())
    }

    private var progress: String? {
        calibration.map { "Slide \($0.count + 1) of \($0.needed). " }
    }

    var start: String { (progress ?? "") + instruction }

    private var instruction: String {
        if calibration != nil {
            let along = route.trigger.vertical ? "up or down" : "left or right"
            let hold = route.tuning.key.map { "Hold \($0.rawValue). " } ?? ""
            let begin = route.tuning.usesTurn ? route.inwardMove + ", then slide" : "Slide"
            return hold + "\(begin) \(along) as far as feels comfortable, then lift."
        }
        if route.tuning.isEasy { return "Touch right at the \(route.trigger.rawValue.lowercased()) and slide along it." }
        let location: String
        switch route.trigger {
        case .corner, .topLeft, .bottomLeft, .bottomRight, .topMiddle, .leftMiddle, .rightMiddle, .center: location = route.trigger.spot
        case .media: location = "bottom center"
        default: location = "middle of the " + route.trigger.rawValue.lowercased()
        }
        guard let key = route.tuning.key else { return "Touch the \(location)." }
        if route.tuning.fresh { return "Hold \(key.rawValue), then immediately touch the \(location)." }
        return "Hold \(key.rawValue). Touch the \(location) when ready."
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
            let zone = Recognizer().zone(frame,config,corners:config.corners(app:app,pinned:pin,press:keys))
            correctStart = selected.needsKey && selected.tapEdge != nil ? Recognizer.middle(frame,config.width) == selected:zone == (selected == .media ? .bottom : selected)
            if route.tuning.isEasy, !route.trigger.doubleTap, keys == .clear, let meeting = Recognizer.cornerEdges(frame,config) {
                correctStart = [meeting.side,meeting.end].contains(selected)
            }
            if route.tuning.isEasy, !route.trigger.doubleTap, !Recognizer.insideEasy(frame,edge:selected) { correctStart = false }
            if selected == .media, route.tuning.key != nil, !route.tuning.fresh, !(0.25...0.75).contains(frame.x) {
                correctStart = false
            }
            guide = EdgeGuidance(frame,config:config,app:app,pin:pin,sound:true)
        }
        down = touching
        let effect = router.receive(frame,config:config,app:app,pinned:pin,current:keys,button:button,soundEnabled:true)
        let point = frame.count == 1 ? CGPoint(x:min(1,max(0,frame.x)),y:1-min(1,max(0,frame.y))) : nil
        if !touching, correctStart, effect != nil, router.matched == selected {
            if var measured = calibration {
                guard measured.add(router.travel) else {
                    return LessonFeedback(phase:.retry,text:"Slide a little farther. " + start)
                }
                calibration = measured
                guard measured.complete else {
                    return LessonFeedback(phase:.ready,text:"Measured. " + start)
                }
                return LessonFeedback(phase:.success,text:Self.summary(measured),calibration:measured)
            }
            return LessonFeedback(phase:.success,text:"\(selected.rawValue) recognized.")
        }
        if frame.count > 1 || button || router.turnMiss == .extraTouch || router.turnMiss == .click {
            return LessonFeedback(phase:.retry,text:"Lift your hand. Use one finger without clicking.",point:point)
        }
        guard correctStart else {
            return LessonFeedback(phase:.retry,text:(selected == .media || selected.needsKey ? "Lift and try again. " : "Start closer to the edge. ") + start,point:point)
        }
        if let reason = router.turnMiss, [.keyMissing,.key,.keyEarly,.keyChanged].contains(reason) {
            let message = route.tuning.key.map { key in
                if route.tuning.fresh { return "Lift and release the keys. Hold \(key.rawValue) just before touching." }
                if reason == .keyChanged {
                    return selected.doubleTap ? "Keep \(key.rawValue) held through both taps." : "Keep \(key.rawValue) held until you lift your finger."
                }
                return "Lift your finger. Hold only \(key.rawValue) and try again."
            }
            return LessonFeedback(phase:.retry,text:message ?? "Release all keys. " + start,point:point)
        }
        // This bottom edge slides without a key, so the router accepts a bare tap.
        if selected == .media, let key = route.tuning.key, keys == .clear {
            return LessonFeedback(phase:.retry,text:"Lift your finger. Hold only \(key.rawValue) and try again.",point:point)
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
        if touching && !router.cancelled && route.reachedSlide(router.travel) {
            // Do not cut a measured slide short.
            return LessonFeedback(phase:.moving,text:calibration == nil ? "Lift now to finish." : "Lift when this feels like a full slide.",point:point)
        }
        let hint = guide?.hint(router:router,down:touching,matched:false) ?? route.movementHint
        if !touching && (router.matched != nil || (selected == .bottom && router.turnMiss == nil && router.travel == 0)) {
            return LessonFeedback(phase:.retry,text:"Keep your finger down through the slide. " + route.movementHint)
        }
        return LessonFeedback(phase:touching && !router.cancelled ? .moving:.retry,text:hint,point:point)
    }

    static func percent(_ value: Double) -> String { "\(Int((value*100).rounded()))%" }

    private static func summary(_ result: Calibration) -> String {
        let level = result.action.rawValue.lowercased()
        let now = "Your slide moves \(level) by about \(percent(result.reach(result.gain)))."
        guard let suggestion = result.suggestion, result.changes else { return now + " Your sensitivity already fits." }
        return now + " At \(percent(suggestion)) sensitivity it moves by about \(percent(result.reach(suggestion)))."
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

    func startLesson(calibrating: Bool = false) {
        guard !lesson.running else { return }
        if let reason = lessonBlocker {
            lesson = LessonFeedback(phase:.stopped,text:reason)
            return
        }
        let session = GuidedLesson(edge:lessonEdge,config:config,app:front.isEmpty ? "*" : front,pin:pinned,calibrating:calibrating)
        guard session.route.supported else {
            lesson = LessonFeedback(phase:.stopped,text:"This gesture is off in the active profile.")
            return
        }
        guard !calibrating || session.calibration != nil else {
            lesson = LessonFeedback(phase:.stopped,text:"Choose an edge that changes a level to calibrate.")
            return
        }
        lesson = LessonFeedback(phase:.connecting,text:"Connecting to your trackpad…")
        input.begin(self,practice:session)
    }

    /// Saves only after the person accepts the suggestion.
    func applyCalibration() {
        guard lesson.phase == .success, let result = lesson.calibration, let gain = result.suggestion else { return }
        guard let next = result.applied(to:config) else {
            lesson = LessonFeedback(phase:.stopped,text:"This gesture changed. Calibrate again.")
            return
        }
        commit(next,quietly:true)
        // A failed save has already reported its issue. Keep the suggestion to retry.
        guard config == next else { return }
        lesson = LessonFeedback(text:"Sensitivity set to \(GuidedLesson.percent(gain)).",calibration:result,applied:true)
    }

    func undoCalibration() {
        guard lesson.applied, let result = lesson.calibration else { return }
        guard let next = result.undone(in:config) else {
            lesson = LessonFeedback(text:"This gesture changed again. Adjust its sensitivity in Gestures.")
            return
        }
        commit(next,quietly:true)
        guard config == next else { return }
        lesson = LessonFeedback(text:"Sensitivity is back to \(GuidedLesson.percent(result.gain)).")
    }

    func setEasy(_ on: Bool) {
        guard !lesson.running, on != config.usesEasy else { return }
        commit(config.settingEasy(on),quietly:true)
        lesson = LessonFeedback()
    }

    func stopLesson(_ reason: String = "") {
        guard lesson.running else { return }
        input.stop()
        lesson = LessonFeedback(phase:reason.isEmpty ? .idle:.stopped,text:reason)
    }
}
