import AppKit
import FlowCore

@MainActor final class Session: ObservableObject {
    @Published var running = false
    @Published var status = "Ready to practice"
    @Published var point: CGPoint?
    @Published var level = 0.5
    @Published var result = ""
    @Published var explanation = ""
    @Published var held = false
    @Published var fresh = false
    @Published var count = 0
    @Published var trigger: Trigger?
    @Published var guided = false
    @Published var scores: [Score] = []
    @Published var prompt = ""
    @Published var report = ""
    @Published var seconds = 0
    @Published private(set) var checking = false
    @Published private(set) var settled = false
    @Published private(set) var checks = [String]()
    @Published private(set) var checkContext = ""
    enum TurnCue { case waiting, touch, inward, vertical, lift, retry }
    @Published private(set) var quickTurn = false
    @Published private(set) var turnCue = TurnCue.waiting
    @Published private(set) var turnTip = ""
    @Published private(set) var turnAttempts = [0,0]
    enum TrialActivation:String,Codable {
        case sideTurn, centerTurn, keyTurn

        init?(mode:Tuning,edge:Trigger) {
            guard mode.usesTurn else { return nil }
            self = mode.centerTurn ? .centerTurn : (mode.key == nil ? .sideTurn : .keyTurn)
            guard supports(edge) else { return nil }
        }

        func supports(_ edge:Trigger) -> Bool {
            switch self {
            case .sideTurn: return edge == .left || edge == .right
            case .centerTurn: return edge == .bottom
            case .keyTurn: return edge == .top || edge == .bottom
            }
        }

        var label:String {
            switch self {
            case .sideTurn: return "Inward turn · No key"
            case .centerTurn: return "Center turn · No key"
            case .keyTurn: return "Fresh key + turn"
            }
        }
    }

    /// Aggregate counts only. Persistence requires an explicit click after all selected edges.
    struct DraftCounts: Codable, Equatable {
        let edge:Trigger
        let attempts:[Int]
        let retries:[[String:Int]]
        // Reports saved through 0.5.3 did not identify the method.
        let activation:TrialActivation?
    }
    @Published private(set) var trialResults:[Trigger:DraftCounts] = [:]
    func remainingTrialEdge(_ edges:[Trigger]) -> Trigger? {
        edges.first { trialResults[$0] == nil }
    }
    func saveTrialCounts(_ edges:[Trigger],to directory:URL) throws {
        guard draftPractice, !running, !edges.isEmpty, Set(edges).count == edges.count,
              edges.allSatisfy({ trialResults[$0]?.activation != nil }) else { throw CocoaError(.fileWriteUnknown) }
        struct Report:Encodable {
            let version:String
            let completed:Date
            let results:[DraftCounts]
        }
        let result = Report(version:Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "local",
                            completed:Date(),results:edges.compactMap { trialResults[$0] })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(result)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        try data.write(to:directory.appendingPathComponent("draft-counts-latest.json"),options:.atomic)
    }
    private var draftPractice = false
    private var reachedBend = false
    private var interruptedTurn = false
    private var turnRetries = [[String:Int](),[String:Int]()]
    @Published private(set) var lastTurns: TurnSummary?
    func loadTurns() {
        guard !running, lastTurns == nil,
              let data = try? Data(contentsOf:Self.folder.appendingPathComponent("turns-latest.json")) else { return }
        lastTurns = TurnSummary.read(data)
    }
    private var matchedControls = 0
    private var missed = 0
    private var observedDrag = false
    private var observedMulti = false
    private var proposed: Trigger?
    private var observedStart: Trigger?
    var checkCue: String {
        if settled { return checks.last ?? "" }
        let tune = config.tuning(for:selectedEdge,app:app)
        let start = selectedEdge.rawValue.lowercased()
        let key = tune.key?.rawValue ?? "Option"
        let first = selectedEdge.vertical ? "up" : "right"
        let second = selectedEdge.vertical ? "down" : "left"
        switch checks.count {
        case 0,1:
            let direction = checks.isEmpty ? first:second
            if tune.centerTurn { return "No key. Start at the very bottom center. Move up slightly, then slide \(direction) by a fifth of the pad. Lift." }
            let activation = tune.usesTurn ? (selectedEdge.vertical ? "Move about 1–2 cm toward the center. Keep your finger down." : "Press and hold \(key) before touching the middle of the edge. Move about 1–2 cm toward the center.") :
                tune.holdMS.map { "Hold still for \($0) ms." } ??
                (tune.key == nil ? "No key." : "Press \(key) just before contact. Keep it held.")
            return "Start on the \(start). \(activation) Slide \(direction) by a fifth of the pad. Lift."
        case 2: return "Without a key, move the pointer along the \(start), then lift."
        case 3: return "Hold \(key) for a full second, then point along the \(start) and lift."
        case 4: return "Scroll with two fingers on the trackpad, then lift both."
        case 5: return "Rest one finger near the \(start), add the side of your palm and lift both."
        default: return "Point inside the illustration. Click and drag a short distance, release, then lift."
        }
    }
    func nextCheck() {
        guard running, checking, !quickTurn, settled else { return }
        if checks.count >= 7 {
            stop("Finished • \(2-missed)/2 intended matches • \(missed) missed • \(matchedControls)/5 unintended matches")
            saveMovementSummary()
            return
        }
        settled = false; result = ""; explanation = ""
        rehearsal = LiveRouter()
        connect()
    }
    private func settleCheck() {
        guard checking, running, !settled else { return }
        let expected = checks.count < 2
        let correctDirection = (rehearsal.travel > 0) == (checks.isEmpty != (selectedEdge.vertical && config.flip))
        let matched = proposed != nil
        let ok = proposed == selectedEdge && correctDirection
        if expected && !ok { missed += 1 }
        if !expected && matched { matchedControls += 1 }
        let outcome = expected ? (ok ? "Matched":"Missed") : (matched ? "Unintended match":"No match")
        let evidence = observedDrag ? "Drag" : observedMulti ? "Multiple contacts" : observedStart?.rawValue ?? "Outside an edge"
        let name = Rehearsal.Attempt.allCases[checks.count].rawValue
        let detail = proposed.map { config.resolve($0,app:app).action.rawValue } ?? rehearsal.reason
        checks.append("\(name) • \(outcome) • \(evidence) • \(detail)")
        settled = true
        disconnect()
        status = "Input paused. Read the result, then continue."
    }
    private var contact: Process?
    private var input: Pipe?
    private var tick: Timer?
    private var worker: Task<Void,Never>?
    private var token = UUID()
    private var gate = Activation()
    private var detector = Recognizer()
    private var config = Config()
    private var app = "*"
    private var rehearsal = LiveRouter()
    private var modifier: Press = .clear
    private var startLevel = 0.5
    private var selectedEdge = Trigger.right
    private var direct = false
    private var inward = false
    private var ready = false
    private var stream = LiveStream(start:0,wall:Date())
    private var began = 0.0
    private var next = 0.0
    private var clearSince: Double?
    private var allowed = false
    private var occupied = false
    private var clock: Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }

    typealias Score = ConfirmationRecord
    private var round = PracticeRound(confirmation:true)
    private var decision: PreviewDecision?
    @Published private(set) var intro: GuideIntro?
    @Published private(set) var pausedForReading = false
    private var examplesOnly = false
    var capturing: Bool { contact != nil }
    @Published var pendingDirection: String?
    @Published var retryCount = 0
    static let tasks = PracticeRound.confirmationTasks
    var summary: String {
        let yes = scores.filter { $0.contact.isSlide }
        let no = scores.filter { !$0.contact.isSlide }
        let wrong = scores.filter(\.unintended).count
        return "Correct confirmations   \(yes.filter(\.matched).count)/\(yes.count) slides\nUnwanted previews   \(no.filter(\.opened).count)/\(no.count) pointing steps\nUnintended confirmations   \(wrong)   ·   Retries   \(retryCount)"
    }
    static let folder = URL.applicationSupportDirectory.appending(path:"local.flow.studio/Practice")
    func start(config: Config, app: String, guided: Bool, edge: Trigger = .right, examplesOnly: Bool = false, check: Bool = false, quick: Bool = false, draftPractice: Bool = false) {
        guard !running else { return }
        self.config = config; self.app = app; self.guided = guided
        checking = check && !guided && Studio.edges.contains(edge)
        checks = []; matchedControls = 0; missed = 0; settled = false
        selectedEdge = guided ? .right : edge
        let tune = LiveRoute(edge,config:config,app:app,pinned:nil).tuning
        checkContext = "\(config.profiles.first { $0.id == app }?.name ?? "Default") • \(edge.rawValue) • \(tune.caption)"
        if !draftPractice { trialResults = [:] }
        else { trialResults[edge] = nil }
        self.draftPractice = draftPractice
        quickTurn = quick && checking && (edge.vertical || draftPractice) && tune.usesTurn
        turnCue = .waiting; turnTip = ""; turnAttempts = [0,0]; reachedBend = false
        interruptedTurn = false; turnRetries = [[:],[:]]
        direct = !guided && tune.key == nil
        inward = !guided && !edge.doubleTap && tune.usesTurn
        rehearsal = LiveRouter()
        if guided {
            self.config = Config()
            self.app = "*"
        }
        self.examplesOnly = examplesOnly
        count = 0; level = 0.5; result = ""; explanation = ""; prompt = ""; trigger = nil
        allowed = false; clearSince = nil; round = PracticeRound(confirmation:true); occupied = false; scores = []; report = ""
        decision = nil; pendingDirection = nil; retryCount = 0
        pausedForReading = false
        running = true
        if guided {
            showExample(.slide)
        } else { connect() }
    }

    private func showExample(_ sample: GuideIntro) {
        intro = sample
        prompt = sample.prompt
        status = "Example only • Trackpad disconnected"
        pendingDirection = sample == .slide ? "up" : "down"
    }

    func resumeReading() {
        guard pausedForReading, running, guided || checking, NSApp.isActive else { return }
        connect()
    }

    private func connect() {
        guard running, contact == nil, decision == nil, intro == nil else { return }
        token = UUID(); let id = token
        gate = Activation(); detector = Recognizer()
        allowed = false; clearSince = nil; occupied = false; pausedForReading = false
        prompt = "Connecting…"
        #if DEBUG
        if fixtureMode { ready = true; allowed = true; next = 0; turnCue = .touch; return }
        #endif
        let child = Process(), output = Pipe(), control = Pipe()
        child.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource")
        child.arguments = ["--speed"]; child.standardInput = control; child.standardOutput = output
        child.standardError = FileHandle.nullDevice
        stream = LiveStream(start:clock,wall:Date())
        do { try child.run() } catch { stop("Contact helper unavailable. Open the bundled app."); return }
        contact = child; input = control
        ready = false; held = false; fresh = false
        began = clock; next = began + 0.55; seconds = guided ? 0 : 120
        status = "Connecting to the trackpad…"
        let reader = output.fileHandleForReading
        worker = Task.detached(priority:.userInitiated) { [weak self] in
            do {
                for try await line in reader.bytes.lines {
                    if Task.isCancelled { break }
                    await self?.consume(line,id:id)
                }
            } catch {}
            await self?.ended(id)
        }
        let timer = Timer(timeInterval:0.016,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer,forMode:.common); tick = timer
    }
    private func ended(_ id: UUID) {
        if id == token { stop("Contact stream ended. Start again to reconnect.") }
    }
    func stop(_ reason: String = "Preview stopped.") {
        guard running else { return }
        decision = nil; pendingDirection = nil; intro = nil; pausedForReading = false
        running = false; checking = false; settled = false
        disconnect()
        status = reason; prompt = ""
    }
    /// Discard only the temporary trial. The saved practice summary stays intact.
    func dismissDraftPractice() {
        guard draftPractice else { return }
        stop()
        draftPractice = false
        trialResults = [:]
        quickTurn = false
        checks = []; checkContext = ""; turnTip = ""; turnAttempts = [0,0]
        turnCue = .waiting; trigger = nil; result = ""; explanation = ""; count = 0
        status = "Ready to practice"
    }

    private func disconnect() {
        token = UUID(); tick?.invalidate(); tick = nil
        worker?.cancel(); worker = nil
        try? input?.fileHandleForWriting.close()
        input = nil; contact = nil; point = nil; held = false; fresh = false
        ready = false; occupied = false
    }
    private func sample(_ t: Double) {
        let flags = NSEvent.modifierFlags.intersection([.option,.shift,.control,.command,.function])
        let expected = guided ? config.key : (LiveRoute(selectedEdge,config:config,app:app,pinned:nil).tuning.key ?? config.key)
        let needed: NSEvent.ModifierFlags = switch expected {
        case .option: .option
        case .shift: .shift
        case .control: .control
        case .command: .command
        case .fn: .function
        }
        if !guided {
            modifier = LiveInput.modifiers
            rehearsal.sample(modifier,at:t,button:NSEvent.pressedMouseButtons != 0)
        }
        let was = gate.held
        gate.sample(clear:flags.isEmpty,selected:direct ? flags.isEmpty : flags == needed,time:t)
        if was && !gate.held {
            detector.cancel("Key released. Lift to reset.")
            if occupied { round.invalidate("Release Option after lifting your finger.") }
            if !occupied { detector = Recognizer() }
        }
        if held != gate.held { held = gate.held }
        if fresh != gate.recent(t) { fresh = gate.recent(t) }
        if flags.isEmpty && !occupied {
            if clearSince == nil { clearSince = t }
        } else { clearSince = nil }
    }
    private func poll() {
        let t = clock
        guard NSApp.isActive else { stop("Focus changed. Start again in FLOW."); return }
        if !guided && !checking {
            let remaining = Int(ceil(120 - (t-began)))
            if remaining != seconds { seconds = remaining }
            if remaining <= 0 { stop("Time is up. Start again to continue."); return }
        } else if t-began >= 180 && !occupied && decision == nil {
            disconnect()
            pausedForReading = true
            prompt = "Your progress is safe. Resume when ready."
            status = "Trackpad paused"
            return
        }
        if !ready && t-began>3 { stop("The trackpad did not respond."); return }
        sample(t)
        if quickTurn && ready && t >= next && !occupied && turnCue == .waiting { turnCue = .touch }
        if checking && ready && t >= next && !occupied && status != "Ready for your next movement" { status = "Ready for your next movement" }
        guard guided, ready, scores.count < Self.tasks.count else { return }
        if decision != nil { review(t); return }
        if !allowed, t >= next, let since = clearSince, t-since > 0.25 { allowed = true }
        let task = Self.tasks[scores.count]
        let dir = scores.count.isMultiple(of:2) ? "UP ↑" : "DOWN ↓"
        let hold = task == "Point with key held"
        let move = task == "Slide" ? "Slide" : "Point"
        let text: String
        if !allowed { text = "Lift your finger and release all keys." }
        else if occupied, let failure = round.failure { text = "Lift and retry. " + failure }
        else if occupied { text = round.reached ? "Lift your finger, then release Option." : "\(move) \(dir) along the right edge." }
        else if hold && (!held || fresh) { text = "Point \(dir) next. Hold Option and wait for the cue." }
        else if !hold && held && !fresh { text = "Release Option and try again. Touch down within half a second." }
        else if hold { text = "Keep Option down. Point \(dir) from the middle of the right edge." }
        else { text = "\(move) \(dir) on the right edge. When ready, hold Option and immediately touch the edge." }
        if prompt != text { prompt = text }
    }
    private func consume(_ line: String, id: UUID) {
        guard id == token, running else { return }
        if line == "READY", stream.handshake() {
            ready = true
            status = inward ? "Start on the \(selectedEdge.rawValue.lowercased()). Move inward, then slide \(selectedEdge.vertical ? "up or down":"left or right")." : "Contact helper connected"
            return
        }
        guard ready, let f = stream.parse(line) else { stop("Unexpected contact data."); return }
        let t = clock
        guard (-0.002...0.1).contains(t-f.time), NSApp.isActive else { stop("Input interrupted. Start a fresh preview."); return }
        sample(t)
        process(f,at:t,button:NSEvent.pressedMouseButtons != 0)
    }
    private func process(_ f:Frame, at t:Double, button:Bool) {
        if f.approaching {
            if occupied {
                rehearsal.interrupt(); detector.cancel("Interrupted contact.")
                if quickTurn { interruptedTurn = true; turnCue = .retry }
                if guided { round.invalidate("Lift before trying again.") }
            }
            return
        }
        let wasDown = occupied
        if !wasDown && f.count == 0 { return }
        occupied = f.count > 0
        if decision != nil {
            if f.count > 1 { review(t,interrupted:true) }
            return
        }
        if t < next || (guided && !allowed) {
            if occupied { next = t+0.35; clearSince = nil; if checking { status = "Lift, wait a moment, then try again." } }
            else if !guided { detector = Recognizer() }
            return
        }
        if !guided {
            if !wasDown && occupied {
                startLevel = level; observedMulti = false; observedDrag = false; proposed = nil
                observedStart = f.count == 1 ? Recognizer().zone(f,config,corners:selectedEdge.isSpot ? [selectedEdge]:[]) : nil
                if f.count == 1, selectedEdge.needsKey, let edge = selectedEdge.tapEdge, Recognizer.middle(f,config.width) == selectedEdge { observedStart = edge }
            }
            observedMulti = observedMulti || f.count > 1
            observedDrag = observedDrag || button
            preview(f,button:button)
            if quickTurn {
                followTurn(f)
            } else if checking && !occupied && wasDown { settleCheck() }
            return
        }
        let hit = detector.receive(f,config:config,held:held,recent:fresh,button:button,turn:inward,start:observedStart)
        if guided && occupied {
            round.observe(f,held:held,recent:fresh,button:button,detection:hit)
        }
        if f.count == 1 {
            point = CGPoint(x:f.x,y:1-f.y)
            if guided { level = max(0,min(1,f.y)) }
        } else if point != nil { point = nil }
        if guided && wasDown && !occupied { score(t) }
    }
    private func score(_ time: Double) {
        allowed = false
        next = time+0.65
        clearSince = nil
        detector = Recognizer()
        began = time
        guard round.finish(), let contact = round.scores.last else {
            retryCount = round.retries
            status = "Retry • " + (round.failure ?? "Lift and try again.")
            return
        }
        var candidate = PreviewDecision()
        candidate.propose(detected:contact.detected,fresh:contact.keyFresh,time:time)
        decision = candidate
        prompt = "Lift your finger and release Option."
        review(time)
    }

    func answerExample(_ choice: PreviewDecision.Outcome) {
        guard running, guided, let intro else { return }
        guard choice == intro.expected else {
            prompt = intro == .slide ? "This slide was intentional. Choose Confirm." : "This was just pointing. Choose Skip."
            return
        }
        if intro == .slide { showExample(.point); return }
        self.intro = nil; pendingDirection = nil
        if examplesOnly { stop("Examples complete • No trackpad input collected") }
        else { connect() }
    }

    func respond(_ choice: PreviewDecision.Outcome) {
        guard NSApp.isActive else { return }
        if intro != nil { answerExample(choice); return }
        guard running, guided, decision?.shown == true else { return }
        guard NSEvent.modifierFlags.intersection([.option,.control,.shift,.command,.function]).isEmpty else {
            prompt = "Release all keys, then choose Confirm or Skip."
            return
        }
        review(clock,choice:choice)
    }

    private func review(_ time: Double, choice: PreviewDecision.Outcome? = nil, interrupted: Bool = false) {
        guard var current = decision, let contact = round.scores.last else { return }
        // A second contact before release cancels the pending preview.
        // Once displayed, the helper stays disconnected until the decision.
        var clear = NSEvent.modifierFlags.intersection([.option,.control,.shift,.command,.function]).isEmpty
        #if DEBUG
        if fixtureMode { clear = true }
        #endif
        current.advance(time:time,clear:clear,contact:interrupted,choice:choice)
        decision = current
        if let record = ConfirmationRecord(contact,current) {
            scores.append(record)
            decision = nil
            pendingDirection = nil
            next = time+0.65
            clearSince = nil
            prompt = "Lift your finger and release all keys."
            let outcome = record.outcome == .noPreview ? "No preview" : record.outcome.rawValue.capitalized
            status = "Step \(scores.count) of \(Self.tasks.count) • \(outcome)"
            if scores.count == Self.tasks.count { saveReport() }
            else if !capturing { connect() }
        } else if current.shown {
            if pendingDirection == nil {
                // No stream or timer runs while the user reads and moves to a button.
                disconnect()
                pendingDirection = contact.detected
                status = "Preview only • Trackpad capture paused"
                if contact.isSlide {
                    prompt = "You wanted \(contact.direction). If it matches, press Return or click Confirm. Otherwise choose Skip."
                } else {
                    prompt = "You were pointing. Choose Skip to ignore this preview."
                }
            }
        }
    }

    // Use the real router for direction and release. The guide never dispatches its proposals.
    private func followTurn(_ frame: Frame) {
        let index = checks.count
        guard index < 2 else { return }
        let up = index == 0
        let correct = (rehearsal.travel > 0) == (up != (selectedEdge.vertical && config.flip))
        if frame.count > 0 {
            turnTip = ""
            reachedBend = reachedBend || rehearsal.turnReady
            if observedStart != selectedEdge || rehearsal.cancelled || observedDrag || observedMulti {
                turnCue = .retry
            } else if proposed == nil && config.tuning(for:selectedEdge,app:app).reachedSlide(rehearsal.travel,selectedEdge) && correct {
                turnCue = .lift
            } else {
                turnCue = rehearsal.turnReady ? .vertical : .inward
            }
            return
        }
        let success = proposed == selectedEdge && correct
        turnAttempts[index] += 1
        if success {
            checks.append(selectedEdge.vertical ? (up ? "Up" : "Down") : (up ? "Right" : "Left"))
            turnTip = ""
        } else {
            let reason: TurnMiss
            if observedDrag { reason = .click }
            else if observedMulti { reason = .extraTouch }
            else if observedStart != selectedEdge { reason = .offEdge }
            else if interruptedTurn { reason = .interrupted }
            else if let issue = rehearsal.turnMiss { reason = issue }
            else if !reachedBend { reason = .tooShort }
            else if abs(rehearsal.travel) >= 0.065 && !correct { reason = .wrongDirection }
            else { reason = .shortSlide }
            turnRetries[index][reason.rawValue,default:0] += 1
            let key = config.tuning(for:selectedEdge,app:app).key?.rawValue
            switch (reason,key) {
            case (.offEdge,_) where config.tuning(for:selectedEdge,app:app).centerTurn:
                turnTip = "Start right at the bottom rim, in the middle third."
            case (.keyMissing,let key?): turnTip = "Hold \(key) before touching the edge."
            case (.keyEarly,let key?): turnTip = "Release \(key). Press again just before you touch."
            case (.keyChanged,let key?): turnTip = "Keep \(key) held until your finger is off the pad."
            case (.key,let key?): turnTip = "Release all keys. Use only \(key) this time."
            default: turnTip = reason.tip(edge:selectedEdge,up:up)
            }
        }
        interruptedTurn = false
        rehearsal = LiveRouter()
        // The new stroke needs its own key transition, even after a quick lift.
        if draftPractice && !direct {
            gate = Activation()
            fresh = false
            if modifier == .clear {
                gate.sample(clear:true,selected:false,time:frame.time)
                rehearsal.sample(.clear,at:frame.time,button:false)
            }
        }
        reachedBend = false
        turnCue = .touch
        if checks.count == 2 {
            stop("Both turns recognized.")
            if draftPractice {
                let mode = config.tuning(for:selectedEdge,app:app)
                trialResults[selectedEdge] = DraftCounts(edge:selectedEdge,attempts:turnAttempts,retries:turnRetries,
                    activation:TrialActivation(mode:mode,edge:selectedEdge))
            } else { saveTurns() }
        }
    }

    private func saveTurns() {
        let record = TurnSummary(edge:selectedEdge,up:turnRetries[0],down:turnRetries[1])
        lastTurns = record
        #if DEBUG
        if fixtureMode { return }
        #endif
        let url = Self.folder.appendingPathComponent("turns-latest.json")
        do {
            try FileManager.default.createDirectory(at:Self.folder,withIntermediateDirectories:true)
            try record.encoded().write(to:url,options:.atomic)
            report = url.path
        } catch { status = "Both turns recognized. Couldn’t save the summary." }
    }

    private func saveMovementSummary() {
        #if DEBUG
        if fixtureMode { return }
        #endif
        guard checks.count == 7 else { return }
        // Only the latest completed summary. Never store coordinates, trace data or app IDs.
        let url = Self.folder.appendingPathComponent("movement-latest.json")
        let record = MovementSummary(completed:Date(),edge:selectedEdge,
            tuning:config.tuning(for:selectedEdge,app:app),misses:missed,unexpected:matchedControls,outcomes:checks)
        do {
            try FileManager.default.createDirectory(at:Self.folder,withIntermediateDirectories:true)
            try record.encoded().write(to:url,options:.atomic)
            report = url.path
        } catch { status += " • Couldn’t save the local summary." }
    }

    private func saveReport() {
        guard let data = ConfirmationReport(round:round,records:scores) else {
            stop("Incomplete record. Please repeat the test.")
            return
        }
        stop("Practice complete")
        #if DEBUG
        if fixtureMode { fixtureReport = data; return }
        #endif
        do {
            try FileManager.default.createDirectory(at:Self.folder,withIntermediateDirectories:true)
            let file = Self.folder.appendingPathComponent("self-paced-\(UUID().uuidString).json")
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
            try encoder.encode(data).write(to:file,options:.atomic)
            report = file.path
        } catch { status = "Complete. Could not save this report." }
    }
    #if DEBUG
    private var fixtureMode = false
    private(set) var fixtureReport: ConfirmationReport?
    func startGuideFixture() {
        precondition(!running)
        fixtureMode = true
        start(config:Config(),app:"*",guided:true)
    }
    func fixtureStroke(_ frames: [Frame], fresh: Bool) {
        precondition(fixtureMode && ready && intro == nil && decision == nil)
        held = true
        self.fresh = fresh
        for frame in frames { process(frame,at:frame.time,button:false) }
    }
    func fixtureChoice(_ choice: PreviewDecision.Outcome, at time: Double) {
        precondition(fixtureMode && decision?.shown == true)
        review(time,choice:choice)
    }

    // Exercise the same recognizer and preview path with deterministic test frames.
    func startCheckFixture(_ config:Config, quick:Bool = false, edge:Trigger = .right, draft:Bool = false) {
        fixtureMode = true
        start(config:config,app:"*",guided:false,edge:edge,check:true,quick:quick,draftPractice:draft)
    }
    func checkFixture(_ frames:[Frame],modifier:Press,drag:Bool = false) {
        guard checking, fixtureMode, running, !settled else { return }
        self.modifier = modifier
        rehearsal.sample(.clear,at:0,button:false)
        rehearsal.sample(modifier,at:0.94,button:false)
        for f in frames { process(f,at:f.time,button:drag) }
    }
    func previewFixture(_ frames: [Frame], edge: Trigger, config: Config, app: String, pressedAt: Double?) {
        precondition(!running && !guided)
        self.config = config; self.app = app; selectedEdge = edge
        self.config.haptics = false
        let tuning = config.tuning(for:edge,app:app)
        rehearsal = LiveRouter()
        rehearsal.sample(.clear,at:0,button:false)
        modifier = pressedAt == nil ? .clear : tuning.key.map(Press.one) ?? .clear
        if let pressedAt { rehearsal.sample(modifier,at:pressedAt,button:false) }
        for frame in frames { process(frame,at:frame.time,button:false) }
        if let last = frames.last, last.count > 0 {
            process(Frame(last.time+0.01,0,0,count:0),at:last.time+0.01,button:false)
        }
    }
    #endif

    // The router proposes a value. This path has no reference to a system action driver.
    private func preview(_ f: Frame, button: Bool) {
        point = f.count == 1 ? CGPoint(x:f.x,y:1-f.y) : nil
        let effect = rehearsal.receive(f,config:config,app:app,current:modifier,button:button,soundEnabled:true)
        if effect != nil { proposed = rehearsal.matched }
        if f.count > 0 {
            if let change = rehearsal.preview, rehearsal.zone == selectedEdge {
                level = LiveRoute.level(base:startLevel,change:change,precise:rehearsal.precise,
                                        minimum:rehearsal.action == .brightness ? 0.05:0)
            }
            status = rehearsal.reason
            return
        }
        guard let edge = rehearsal.matched, edge == selectedEdge || (edge.tapEdge != nil && edge.tapEdge == selectedEdge) else {
            level = startLevel
            result = "Blocked • " + (rehearsal.matched == nil ? rehearsal.reason : "Different edge")
            explanation = "Testing \(selectedEdge.rawValue) only. No action sent."
            status = result
            return
        }
        let match = config.resolve(edge,app:app)
        trigger = edge
        status = edge.rawValue
        let origin = config.profiles.first { $0.id == app }?.name ?? "Default"
        let override = app != "*" && config.profiles.first(where: { $0.id == app })?.bindings[edge] != nil
        explanation = "\(origin) • \(match.reason). " + (match.action == .off ? "All actions blocked." :
            override ? "Skipped Default for this edge." : "No higher priority rule applies.")
        guard let effect else { result = "Blocked • " + match.reason; return }
        count += 1
        switch effect {
        case .brightness(let change), .volume(let change), .keylight(let change):
            level = LiveRoute.level(base:startLevel,change:change,precise:rehearsal.precise,minimum:match.action == .brightness ? 0.05:0)
            result = match.action.rawValue + " • " + Studio.readout(match,level:level)
        case .media(let command): result = command.title
        case .tools(let group): result = "Quick Tools • " + group.tools.map(\.title).joined(separator:", ")
        case .mute: result = "Toggle mute"
        default: result = effect.title
        }
    }
}
