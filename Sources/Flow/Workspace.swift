import SwiftUI
import FlowCore
import UniformTypeIdentifiers

enum Page: String, CaseIterable, Identifiable {
    case overview = "Overview", gestures = "Gestures", profiles = "Profiles", test = "Test Gesture"
    case controls = "Controls", compare = "Compare gestures", audit = "Gesture check"
    case setup = "Setup", tools = "Quick Tools", settings = "Settings", diagnostics = "Diagnostics"
    static let sidebar:[Page] = [.controls,.gestures,.profiles,.tools,.settings]
    var id: Self { self }
    var icon: String {
        switch self {
        case .overview: "rectangle.grid.2x2"
        case .controls: "slider.horizontal.3"
        case .gestures: "hand.draw"
        case .profiles: "square.stack.3d.up"
        case .test: "play.circle"
        case .compare: "arrow.turn.up.left"
        case .audit: "checkmark.shield"
        case .setup: "checkmark.circle"
        case .tools: "bolt"
        case .settings: "gearshape"
        case .diagnostics: "waveform.path.ecg"
        }
    }
}

@MainActor final class Workspace: ObservableObject {
    let initialConfig: Config
    @Published var config: Config
    @Published var preferencesPane: PreferencePane = .general
    var editorTab = 0
    @Published var draft: Config? { didSet { if draft == nil { editorTab = 0 } else { input.invalidate() } } }
    @Published var selected = "*"
    let everyday:EverydaySession
    @Published var showingEveryday = false {
        didSet {
            guard oldValue != showingEveryday else { return }
            if showingEveryday { releaseKey() }
            else {
                everyday.stop(.closed)
                if started { registerKey() }
            }
        }
    }
    #if DEBUG
    static let opensEveryday = CommandLine.arguments.contains("--everyday")
    static let opensAudit = opensEveryday || CommandLine.arguments.contains("--gesture-check") || CommandLine.arguments.contains("--try-draft")
    var pendingTrial = CommandLine.arguments.contains("--try-draft")
    #else
    static let opensEveryday = false
    static let opensAudit = false
    var pendingTrial = false
    #endif
    func consumeTrialLaunch(available:Bool) -> Bool {
        guard pendingTrial else { return false }
        pendingTrial = false
        return available && page == .audit && !showingEveryday && pinned == nil && !paused && !live &&
            !runtime.running && picker == nil && draft == nil && !needsRecovery
    }
    #if DEBUG
    @Published var page: Page = Workspace.opensAudit ? .audit :
        CommandLine.arguments.contains("--compare") ? .compare :
        (CommandLine.arguments.contains("--guided-test") ? .test : .controls)
    #else
    @Published var page: Page = .controls
    #endif
    var isFirstLesson = false
    @Published var lessonEdge = Trigger.right
    @Published var lessonKeyHeld = false
    @Published var lesson = LessonFeedback() {
        didSet {
            if !lesson.running && lessonKeyHeld { lessonKeyHeld = false }
        }
    }
    @Published var reviewAfterLesson = false
    @Published var tour: AppTour?
    var tourSeen = false {
        didSet { preferences?.set(tourSeen,forKey:AppTour.seenKey) }
    }
    let lessonWindow = WindowMode()
    @Published var edge = Trigger.right
    @Published var guided = true
    let preferences: UserDefaults?
    @Published var dark: Bool { didSet { preferences?.set(dark,forKey:"dark") } }
    @Published var reduce: Bool { didSet { preferences?.set(reduce,forKey:"reduce") } }
    @Published var pinned: String? { didSet { input.invalidate(); picker = nil; if started { registerKey() } } }
    @Published var live = false { didSet { input.stayResponsive(live) } }
    var pendingResume: LiveResume?
    var resuming: LiveResume?
    var resumeTask: Task<Void,Never>?
    var settleTask: Task<Void,Never>?
    var sessionAvailable: () -> Bool = LiveResume.sessionAvailable
    @Published var liveNote = "Off"
    @Published var gestureHint: String?
    let controlsWindow = WindowMode()
    @Published var light: ScreenLevel?
    @Published var player = "System player"
    @Published var isPlaying: Bool?
    @Published var controlNote = ""
    @Published var lastAction = ""
    let input = LiveInput()
    var commands = CommandDriver()
    @Published var approvedShortcuts: [String] = []
    let sound: OutputSound
    let volumeStrip = VolumeStrip()
    let windowPairs = WindowPairs()
    let screenEdge = ScreenEdgeController()
    let sourceUpdates = SourceUpdates()
    @Published var stabilize = false
    /// True until launch has asked macOS, so previews show no request.
    @Published var accessAllowed = true
    @Published var accessLater = false
    @Published var askingAccess = false
    private var soundUpdates: Any?
    let feedback = Feedback()
    var reading = UUID()
    @Published var paused = false
    @Published private(set) var needsRecovery = false
    @Published private(set) var recoveryNote = ""
    private let journal: StartupJournal?
    private var usingDefaults = false
    @Published var issue: String?
    @Published var notice = ""
    @Published var canUndo = false
    private var pickerOrigin:String?
    private var pickerConfig:Config?
    // Identical matches can reopen in the same SwiftUI update. Invalidate the
    // previous pad selection and any delayed input even when the tools match.
    private(set) var pickerID: UUID?
    private(set) var pickerPoint: CGPoint?
    @Published var picker: Match? {
        didSet {
            pickerID = picker == nil ? nil : UUID()
            pickerPoint = picker == nil || showPicker == nil ? nil : NSEvent.mouseLocation
            toolReview = nil
            pickerOrigin = picker == nil ? nil : front
            pickerConfig = picker == nil ? nil : config
        }
    }
    @Published var toolReview: ToolReview?
    var openDestination: (URL) -> Bool = { NSWorkspace.shared.open($0) }
    @Published var context = ""
    @Published private(set) var shortcutChord: QuickToolsChord
    @Published var editingShortcut = false { didSet { if editingShortcut != oldValue { input.invalidate() } } }
    @Published private(set) var shortcutState: QuickToolsShortcutState = .off
    var shortcutStatus: String { shortcutState.rawValue }
    @Published var runtime = Session()
    var subscription: Any?
    private var observed: NSObjectProtocol?
    private var pauseObservers: [NSObjectProtocol] = []
    private let quickToolsKey: QuickToolsShortcut
    @Published private(set) var voiceOverEnabled: Bool
    private(set) var lastApp = ""
    private var started = false
    private var previous: Config?
    var showPicker: (() -> Void)?
    let store: Storage

    init(file: URL? = nil, appearance: Bool? = nil, startup: StartupJournal? = nil,
         quickToolsKey: QuickToolsShortcut? = nil, initialConfig: Config = .factory,
         sound: OutputSound? = nil, preferences stored: UserDefaults? = nil) {
        self.sound = sound ?? OutputSound()
        self.initialConfig = initialConfig
        self.config = initialConfig
        let key = quickToolsKey ?? SystemQuickToolsShortcut()
        self.quickToolsKey = key
        self.voiceOverEnabled = key.voiceOverEnabled
        let preferences: UserDefaults? = stored ?? (file == nil ? .standard : nil)
        self.preferences = preferences
        self.approvedShortcuts = preferences?.stringArray(forKey:Self.approvedKey) ?? []
        self.tourSeen = preferences?.bool(forKey:AppTour.seenKey) ?? false
        self.shortcutChord = QuickToolsChord.load(preferences)
        self._dark = Published(initialValue:appearance ?? (preferences?.object(forKey:"dark") as? Bool) ?? true)
        self._reduce = Published(initialValue:preferences?.bool(forKey:"reduce") ?? false)
        store = Storage(file ?? URL.applicationSupportDirectory.appending(path:"local.flow.studio/settings.json"))
        everyday = EverydaySession(folder:store.file.deletingLastPathComponent().appendingPathComponent("Practice"))
        journal = startup ?? (file == nil ? StartupJournal(file:store.file.appendingPathExtension("startup")) : nil)
        if let journal {
            do {
                let state = try journal.begin()
                paused = state != .ready
                needsRecovery = state == .interrupted
            } catch {
                paused = true
                needsRecovery = true
                recoveryNote = "FLOW couldn’t save its startup state. Check local storage."
            }
            if needsRecovery {
                canUndo = FileManager.default.fileExists(atPath:store.backup.path)
                return
            }
        }
        #if DEBUG
        if file == nil { runtime.loadTurns() }
        #endif
        if FileManager.default.fileExists(atPath: store.file.path) {
            do { config = try Storage.load(store.file) }
            catch {
                if journal != nil {
                    paused = true
                    needsRecovery = true
                    recoveryNote = "The saved settings file couldn’t be read."
                } else if let saved = try? Storage.load(store.backup) {
                    config = saved
                    notice = "Previous settings restored. Review before saving."
                } else { notice = "Settings unreadable. Showing defaults." }
                config.shortcut = false
            }
        }
        canUndo = (try? Storage.load(store.backup)).map { needsRecovery || $0 != config } ?? false
    }
    var profile: Profile { config.profiles.first { $0.id == selected } ?? config.profiles[0] }
    #if DEBUG
    var simulatedFront: String?
    #endif
    var front: String {
        #if DEBUG
        if let simulatedFront { return simulatedFront }
        #endif
        let current = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let candidate = current == Bundle.main.bundleIdentifier ? lastApp : (current ?? lastApp)
        return candidate == "com.apple.loginwindow" ? "" : candidate
    }
    var frontName: String {
        #if DEBUG
        if let simulatedFront { return config.profiles.first { $0.id == simulatedFront }?.name ?? "Sample app" }
        #endif
        return NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == front }?.localizedName ?? "Default"
    }
    var canRefreshDevices: Bool { preferences != nil }
    func launch() {
        guard !started else { return }
        started = true
        if preferences === UserDefaults.standard { OneCopy.replaceOlder() }
        KeyStroke.layoutName = { code in MainActor.assumeIsolated { SystemCommands.layoutName(code) } }
        restoreLiveAtLaunch()
        SetupCoordinator.launch(self)
        checkUpdatesAtLaunch()
        if Self.opensEveryday && canTryAuditDraft { showEveryday() }
        soundUpdates = sound.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
            // The new value lands after this message.
            Task { @MainActor [weak self] in self?.rememberSound() }
        }
        if preferences === UserDefaults.standard { LoginItem().repair() }
        // Leave the Dock tile to Launch Services. The in-app PNG fills 96% of its canvas.
        lastApp = NSWorkspace.shared.runningApplications.first { $0.isActive && $0.bundleIdentifier != Bundle.main.bundleIdentifier }?.bundleIdentifier ?? ""
        if !paused { refreshDevices() }
        DisplayLight.watch()
        NotificationCenter.default.addObserver(forName:DisplayLight.changed,object:nil,queue:.main) { [weak self] note in
            MainActor.assumeIsolated { self?.displayChanged(failed:note.userInfo?["failed"] as? String) }
        }
        observed = NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didActivateApplicationNotification,object:nil,queue:.main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated {
                self?.input.invalidate()
                self?.gestureHint = nil
                self?.everyday.interrupt()
                if app.bundleIdentifier == Bundle.main.bundleIdentifier {
                    if self?.paused == false { self?.refreshDevices() }
                    return
                }
                self?.stopLesson("Practice paused when you switched apps. Try again when ready.")
                self?.lastApp = app.bundleIdentifier ?? ""
                self?.registerKey()
                if app.bundleIdentifier == "com.apple.loginwindow" {
                    self?.everyday.stop(.locked)
                    self?.suspendLive("Locked. Gestures resume when you unlock.")
                } else { self?.scheduleResume() }
                self?.picker = nil
                self?.runtime.stop("Focus changed. Start again in FLOW.")
            }
        }
        NotificationCenter.default.addObserver(forName:NSApplication.willTerminateNotification,object:nil,queue:.main) { [weak self] _ in
            MainActor.assumeIsolated { self?.completeStartup(); self?.saveLiveForRelaunch(); self?.endLive(forget:false); self?.stop(); self?.releaseKey() }
        }
        for event in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification] {
            let observer = NSWorkspace.shared.notificationCenter.addObserver(forName:event,object:nil,queue:.main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.suspendLive("Asleep. Gestures resume when you return.")
                    self?.everyday.stop(.sleep)
                    self?.runtime.stop("Session interrupted. Start again to reconnect.")
                    self?.picker = nil
                }
            }
            pauseObservers.append(observer)
        }
        for event in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.screensDidWakeNotification] {
            pauseObservers.append(NSWorkspace.shared.notificationCenter.addObserver(forName:event,object:nil,queue:.main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleResume() }
            })
        }
        // Unlocking can return to the same app without an activation event.
        pauseObservers.append(DistributedNotificationCenter.default().addObserver(
            forName:Notification.Name("com.apple.screenIsUnlocked"),object:nil,queue:.main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleResume() }
            })
        watchWindows()
        watchAccess()
        startShortcutMonitoring()
        Task { @MainActor [weak self] in
            // Keep the marker through the first render and startup callbacks.
            try? await Task.sleep(for:.seconds(2))
            self?.completeStartup()
            self?.scheduleResume(after:.zero)
        }
    }
    func startShortcutMonitoring() {
        quickToolsKey.observeVoiceOver { [weak self] in self?.registerKey() }
        registerKey()
    }

    func releaseKey() {
        quickToolsKey.release()
        shortcutState = paused ? .paused : .off
    }
    /// Keep the successful reservation through the settings write. A conflict
    /// must never leave a new preference that retries on the next app switch.
    func enableSetupShortcut() -> Bool {
        guard page == .setup, !config.shortcut, !quickToolsKey.voiceOverEnabled, !live, canUseTools, picker == nil,
              pinned == nil || config.profiles.contains(where:{ $0.id == pinned && !$0.excluded }),
              config.resolve(.shortcut,app:"*").action == .tools,
              config.resolve(.shortcut,app:front,pinned:pinned).action == .tools else { return false }
        return saveSetupShortcut(reserve:{
            self.registerKey(requested:true)
            return self.shortcutState == .registered
        },cancel:{ self.releaseKey() })
    }

    func saveSetupShortcut(reserve: () -> Bool, cancel: () -> Void) -> Bool {
        guard !config.shortcut else { return false }
        guard reserve() else { cancel(); return false }
        var next = config
        next.shortcut = true
        commit(next,quietly:true)
        guard config.shortcut else { cancel(); return false }
        return true
    }
    func registerKey() { registerKey(requested:config.shortcut) }
    private func registerKey(requested:Bool) {
        releaseKey()
        let voiceOver = quickToolsKey.voiceOverEnabled
        if voiceOverEnabled != voiceOver { voiceOverEnabled = voiceOver }
        guard requested && !paused && !showingEveryday else { return }
        // Control–Option–Space activates the focused item in VoiceOver. Keep
        // the saved choice but leave this combination free while it is running.
        guard !voiceOver else { shortcutState = .voiceOver; return }
        guard config.resolve(.shortcut,app:front,pinned:pinned).action == .tools else {
            shortcutState = .excluded; return
        }
        let registered = reserveShortcut(shortcutChord)
        shortcutState = registered ? .registered : .unavailable
    }

    private func reserveShortcut(_ chord:QuickToolsChord) -> Bool {
        quickToolsKey.reserve(chord) { [weak self] in
            guard let self, !self.quickToolsKey.voiceOverEnabled, !self.editingShortcut,
                  self.shortcutChord == chord,
                  self.config.shortcut, self.shortcutState == .registered else { return }
            self.openTools()
        }
    }

    /// Called only from the explicit shortcut controls. Never overwrite a
    /// working shortcut if macOS refuses a different registration.
    func changeShortcut(to candidate:QuickToolsChord?, reset:Bool = false) -> String? {
        guard page == .settings, preferencesPane == .tools, canConfigureShortcut, picker == nil else {
            return "Finish the current task and return to Quick Tools settings."
        }
        if let candidate {
            if let issue = candidate.problem { return issue }
            guard !quickToolsKey.voiceOverEnabled else { return QuickToolsShortcutState.voiceOverHelp }
            guard config.resolve(.shortcut,app:front,pinned:pinned).action == .tools else {
                return "Quick Tools is off for this app or pin. Choose an enabled profile."
            }
            guard reserveShortcut(candidate) else {
                return "macOS couldn’t register that shortcut. Your previous settings are unchanged."
            }
            if !config.shortcut {
                var next = config
                next.shortcut = true
                commit(next,quietly:true)
                guard config.shortcut else {
                    releaseKey()
                    return "Couldn’t save the shortcut. It stays off."
                }
            }
            shortcutChord = candidate
            candidate.persist(preferences)
            shortcutState = .registered
        } else {
            if config.shortcut {
                var next = config
                next.shortcut = false
                commit(next,quietly:true)
                guard !config.shortcut else { return "Couldn’t save the change. Your shortcut is unchanged." }
            }
            releaseKey()
            if reset {
                shortcutChord = .standard
                shortcutChord.persist(preferences)
            }
        }
        return nil
    }

    /// What was running when the user paused. Resume brings it back.
    private var pausedLive: LiveResume?

    // The floating strip owns its scroll and drag until it closes.
    var menuPresented = false {
        didSet { if menuPresented != oldValue { input.invalidate(); everyday.interrupt() } }
    }
    var canUseTools:Bool { !editingShortcut && canConfigureShortcut }
    var canConfigureShortcut:Bool {
        !showingEveryday && !everyday.running && !paused && !needsRecovery &&
            !runtime.running && !runtime.capturing && draft == nil && !volumeStrip.visible
    }
    var acceptsBackgroundGestures: Bool {
        !menuPresented && canUseTools && picker == nil
    }
    private var currentPicker:Bool {
        canUseTools && picker != nil && pickerConfig == config && pickerOrigin == front
    }

    func openTools() {
        guard canUseTools, picker == nil else { return }
        let id = front
        let rule = config.resolve(.shortcut,app:id,pinned:pinned)
        guard rule.action == .tools else { notice = rule.reason; return }
        presentTools(rule,context:frontName)
    }
    func presentTools(_ rule: Match,context name:String) {
        guard rule.action == .tools, canUseTools, picker == nil else { return }
        context = name
        input.invalidate()
        picker = rule
        showPicker?()
        NSApp.activate(ignoringOtherApps:true)
    }
    func target(_ item: Tool) -> URL? {
        guard item.valid else { return nil }
        if let shortcut = item.shortcutURL { return shortcut }
        if let url = item.url { return url }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier:item.target)
    }
    func open(_ item: Tool, direct: Bool = false) {
        guard currentPicker else { picker = nil; return }
        guard toolReview == nil,
              picker?.tools.contains(item) == true, let url = target(item) else { return }
        if item.url != nil || item.shortcutName != nil {
            toolReview = ToolReview(item:item,destination:url,origin:front,direct:direct)
            return
        }
        picker = nil
        launchTarget(item,url)
    }
    func openShortcutItem(_ item: Tool) {
        let match = config.resolve(.shortcut,app:front,pinned:pinned)
        guard canUseTools, picker == nil,
              match.action == .tools, match.tools.contains(item), let url = target(item) else { return }
        if item.url != nil || item.shortcutName != nil {
            presentTools(match,context:frontName)
            open(item)
        } else { launchTarget(item,url) }
    }
    func confirmTool(_ review: ToolReview) {
        guard toolReview == review else { return }
        let allowed = currentPicker && review.origin == front &&
            picker?.tools.contains(review.item) == true && target(review.item) == review.destination
        picker = nil
        guard allowed else { return }
        if review.direct, let name = review.item.shortcutName {
            approveShortcut(name)
            if !commands.shortcut(name,{ _ in }) { issue = "Unable to run \(name)." }
            return
        }
        launchTarget(review.item,review.destination)
    }
    private func launchTarget(_ item: Tool,_ url: URL) {
        if !openDestination(url) { issue = "Unable to open \(item.title)." }
    }
    func togglePause() {
        if paused {
            if needsRecovery {
                do {
                    let saved = FileManager.default.fileExists(atPath:store.file.path) ? try Storage.load(store.file) : initialConfig
                    config = saved
                    needsRecovery = false
                } catch {
                    recoveryNote = "Saved settings are unreadable. Choose a backup or use defaults."
                    return
                }
            }
            do { try journal?.write(usingDefaults ? .interrupted : .ready) }
            catch { recoveryNote = "Couldn’t save the resume state. FLOW is still paused."; return }
            paused = false
            recoveryNote = ""
            if started { refreshDevices(); registerKey() }
            if let saved = pausedLive {
                pausedLive = nil
                pendingResume = saved
                if !resumeLive() { scheduleResume() }
            }
        } else {
            pausedLive = live ? LiveResume(sound:sound.enabled,stabilize:stabilize) : pendingResume
            enterPause()
            completeStartup()
        }
    }

    private func enterPause() {
        input.invalidate()
        reading = UUID()
        paused = true
        picker = nil
        endLive("Paused • enable gestures to resume")
        stop()
        releaseKey()
    }

    func completeStartup() {
        do { try journal?.write(needsRecovery || usingDefaults ? .interrupted : paused ? .paused : .ready) }
        catch {
            if !paused { enterPause() }
            recoveryNote = "FLOW is paused but couldn’t save this state for the next launch."
        }
    }

    func resumeWithDefaults() {
        guard paused, needsRecovery, draft == nil else { return }
        config = initialConfig
        usingDefaults = true
        needsRecovery = false
        togglePause()
        if !paused { notice = "Using defaults for this session. Saving settings replaces the saved copy." }
    }

    func restoreWhilePaused() {
        guard paused, draft == nil else { return }
        do {
            let saved = try Storage.load(store.backup)
            // Only replace the primary file. A failed write must leave the backup intact.
            let data = try JSONEncoder().encode(saved)
            guard data.count <= 1_000_000 else { throw CocoaError(.fileWriteOutOfSpace) }
            try data.write(to:store.file,options:.atomic)
            config = saved
            previous = nil
            selected = "*"
            pinned = nil
            canUndo = false
            needsRecovery = false
            usingDefaults = false
            recoveryNote = "Previous settings restored. FLOW is still paused."
            completeStartup()
        } catch {
            recoveryNote = "Couldn’t restore the previous copy. No settings changed."
        }
    }
    func stop(_ reason: String = "Preview stopped.") {
        stopLesson()
        everyday.stop(.state)
        runtime.stop(reason)
    }
    func edit(tools: Bool = false) { stop(); picker = nil; editorTab = tools ? 1 : 0; draft = config }
    func commit(_ value: Config, quietly: Bool = false) {
        guard !needsRecovery else { issue = "Choose how to recover your settings before saving changes."; return }
        guard value != config || usingDefaults else { return }
        notice = ""
        if let error = value.error { issue = error; return }
        do {
            try store.save(value,previous:config)
            if usingDefaults { usingDefaults = false; completeStartup() }
            // The helper only reads touches. New rules apply from the next touch,
            // and a stroke that began under the old ones can no longer finish.
            if live { input.invalidate(); feedback.close(); gestureHint = nil }
            previous = config; canUndo = value != config
            feedback.cancelTicks()
            config = value; draft = nil; picker = nil
            if !value.profiles.contains(where:{ $0.id == selected }) { selected = "*" }
            if let pinned, !value.profiles.contains(where:{ $0.id == pinned && !$0.excluded }) { self.pinned = nil }
            stop(); if !quietly { registerKey() }; notice = quietly ? "" : "Settings saved"
        } catch { issue = error.localizedDescription }
    }
    /// Use the same change review as imports. In particular, rolling back a
    /// profile must never silently remove exclusions or add a Shortcut.
    func reviewPreviousSettings() {
        guard !needsRecovery, !paused else { issue = "Use Restore previous settings in recovery."; return }
        guard canUseTools, picker == nil else { return }
        guard let value = previous ?? (try? Storage.load(store.backup)) else {
            issue = "No readable backup found."
            return
        }
        guard value != config else {
            canUndo = false
            notice = "The backup already matches your settings."
            return
        }
        notice = ""
        editorTab = 3
        selected = "*"
        draft = value
    }
    func chooseApp() -> Tool? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath:"/Applications")
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url:url)?.bundleIdentifier else { return nil }
        return Tool(url.deletingPathExtension().lastPathComponent,id)
    }
    func addProfile() {
        guard let app = chooseApp() else { return }
        var new = config
        if !new.profiles.contains(where:{ $0.id == app.target }) {
            new.profiles.append(Profile(app.target,app.title,new.profiles[0].tools))
        }
        selected = app.target; editorTab = 0; draft = new
    }
    func exportFile() {
        let panel = NSSavePanel(); panel.nameFieldStringValue = "FLOW Profiles.json"; panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var copy = config; copy.shortcut = false
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
            try encoder.encode(copy).write(to:url,options:.atomic)
        } catch { issue = error.localizedDescription }
    }
    func importFile() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let imported = try Storage.reviewImport(url)
            selected = "*"; editorTab = 3; draft = imported
        } catch { issue = error.localizedDescription }
    }
}
