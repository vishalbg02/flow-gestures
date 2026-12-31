import AppKit
import FlowCore

/// What the user had on when the system, not the user, stopped gestures.
struct LiveResume: Equatable {
    static let key = "live.resumeAfterQuit"
    static let startKey = "live.startAtLaunch"
    static let launchesKey = "live.unsettledLaunches"
    /// Outlives a deliberate stop, so starting again brings back the same setup.
    static let soundKey = "live.sound"
    static let pointerKey = "pointer.still"
    static let retries = 5
    /// A wireless trackpad can take half a minute to connect after login.
    static let launchAttempts = -10
    let sound: Bool
    let stabilize: Bool
    var attempts = 0

    /// Written once gestures connect and removed when the user turns them off,
    /// so a restart or a power cut does not lose the choice.
    func save(_ preferences: UserDefaults?) {
        preferences?.set(["sound":sound,"stabilize":stabilize],forKey:Self.key)
        preferences?.set(sound,forKey:Self.soundKey)
    }
    static func load(_ preferences: UserDefaults?) -> Self? {
        guard let saved = preferences?.dictionary(forKey:key) as? [String:Bool] else { return nil }
        return Self(sound:saved["sound"] == true,stabilize:saved["stabilize"] == true)
    }
    static func forget(_ preferences: UserDefaults?) { preferences?.removeObject(forKey:key) }

    static func startsAtLaunch(_ preferences: UserDefaults?) -> Bool {
        preferences?.object(forKey:startKey) as? Bool ?? true
    }
    /// False after two launches in a row that never settled. A crash caused by
    /// gestures must not repeat at every login.
    static func countLaunch(_ preferences: UserDefaults?) -> Bool {
        let count = preferences?.integer(forKey:launchesKey) ?? 0
        guard count < 2 else { settle(preferences); return false }
        preferences?.set(count + 1,forKey:launchesKey)
        return true
    }
    static func settle(_ preferences: UserDefaults?) { preferences?.removeObject(forKey:launchesKey) }

    /// Never reconnect behind the lock screen or in a switched-out session.
    static func sessionAvailable() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String:Any],
              session["CGSSessionScreenIsLocked"] as? Bool != true,
              session[kCGSessionOnConsoleKey as String] as? Bool != false else { return false }
        return CGDisplayIsAsleep(CGMainDisplayID()) == 0 &&
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.loginwindow"
    }
}

extension Workspace {
    /// Sleep, lock and user switching. Sleep can send several notifications,
    /// so an already waiting resume must survive the later ones.
    func suspendLive(_ reason: String) {
        let saved = live ? LiveResume(sound:sound.enabled,stabilize:stabilize) : pendingResume
        endLive(saved != nil || lesson.running ? reason : liveNote,forget:false)
        pendingResume = saved
    }

    func cancelResume() {
        pendingResume = nil
        resumeTask?.cancel()
        resumeTask = nil
    }

    func scheduleResume(after delay: Duration = .seconds(1)) {
        guard pendingResume != nil else { return }
        resumeTask?.cancel()
        resumeTask = Task { @MainActor [weak self] in
            var wait = delay
            var unavailable = 0
            while true {
                do { try await Task.sleep(for:wait) } catch { return }
                guard let self, self.pendingResume != nil else { return }
                wait = .seconds(1)
                if !self.sessionAvailable() {
                    // Still locked. The unlock notification schedules this again.
                    unavailable += 1
                    if unavailable >= 10 { return }
                } else if self.resumeLive() { return }
            }
        }
    }

    /// An open editor, picker or menu step delays this instead of losing it.
    @discardableResult func resumeLive() -> Bool {
        guard let saved = pendingResume, sessionAvailable(), canEnableLive else { return false }
        if saved.sound && !sound.enabled { sound.resume() }
        stabilize = saved.stabilize
        resuming = saved
        enableLive()
        return true
    }

    func resumeConnected() {
        resuming = nil
        rememberLive()
        settleTask?.cancel()
        settleTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.seconds(60)) } catch { return }
            guard let self, self.live else { return }
            LiveResume.settle(self.preferences)
        }
    }

    /// Only while connected. A dropped connection also turns sound off.
    func rememberSound() {
        guard live, resuming == nil, let saved = LiveResume.load(preferences), saved.sound != sound.enabled else { return }
        rememberLive()
    }

    /// Gestures connected before, so the first-run explanation was accepted.
    var startedBefore: Bool { preferences?.object(forKey:LiveResume.soundKey) != nil }

    /// Start again with the sound choice from the last session.
    func startAgain() {
        guard canEnableLive else { return }
        if preferences?.bool(forKey:LiveResume.soundKey) == true && !sound.enabled { sound.resume() }
        enableLive()
    }

    /// Holding the cursor makes a slide feel attached to the edge. With permission
    /// FLOW filters only the trackpad’s movement. Without it, PointerPin does it.
    var keepsPointerStill: Bool { preferences?.object(forKey:LiveResume.pointerKey) as? Bool ?? true }

    /// The filter opens with the trackpad helper, so running gestures reconnect.
    func setPointerStill(_ on: Bool) {
        preferences?.set(on,forKey:LiveResume.pointerKey)
        guard live else { stabilize = on && SystemAccess.trusted(); return }
        reconnectLive()
    }

    func rememberLive() {
        guard live else { return }
        LiveResume(sound:sound.enabled,stabilize:stabilize).save(preferences)
    }

    /// The trackpad can need a few seconds after wake. Retry only a resume
    /// that never connected. Failures in a running session still end it.
    func inputFailed(_ reason: String) {
        var retry = resuming
        endLive(reason,forget:false)
        guard retry != nil, retry!.attempts < LiveResume.retries else { return }
        retry!.attempts += 1
        pendingResume = retry
        scheduleResume(after:.seconds(2))
    }

    func saveLiveForRelaunch() {
        (live ? LiveResume(sound:sound.enabled,stabilize:stabilize) : pendingResume)?.save(preferences)
        settleTask?.cancel()
        LiveResume.settle(preferences)
    }

    /// Opening FLOW means using it, even if gestures were off when it closed.
    private var lastSetup: LiveResume? {
        startedBefore ? LiveResume(sound:preferences?.bool(forKey:LiveResume.soundKey) == true,stabilize:false):nil
    }

    /// Pause and interrupted startups always win over an earlier session.
    func restoreLiveAtLaunch() {
        guard !paused, !needsRecovery, !live, LiveResume.startsAtLaunch(preferences),
              var saved = LiveResume.load(preferences) ?? lastSetup else { return }
        guard LiveResume.countLaunch(preferences) else {
            LiveResume.forget(preferences)
            notice = "FLOW closed unexpectedly twice, so gestures stayed off. Turn them on when you’re ready."
            return
        }
        saved.attempts = LiveResume.launchAttempts
        pendingResume = saved
    }
}
