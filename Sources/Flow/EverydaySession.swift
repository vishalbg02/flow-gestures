import AppKit
import FlowCore

@MainActor final class EverydaySession:ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var connected = false
    @Published private(set) var seconds = 0
    @Published private(set) var counts = EverydayCounts()
    @Published private(set) var report:EverydayReport?
    @Published private(set) var message = ""
    private var run:EverydayRun?
    private var timer:Timer?
    private var activity:NSObjectProtocol?
    private var helper:Process?
    private var control:Pipe?
    private var reader:Task<Void,Never>?
    private var generation = UUID()
    private weak var owner:Workspace?
    private let folder:URL
    private var now:Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW))/1e9 }
    var remaining:String {
        let left = EverydayRun.duration-seconds
        return String(format:"%02d:%02d",left/60,left%60)
    }

    init(folder:URL? = nil) { self.folder = folder ?? Session.folder }

    func reset() {
        guard !running else { return }
        seconds = 0; counts = EverydayCounts(); report = nil; message = ""
    }

    /// Only the Start button calls this method. The helper feeds an EverydayRun,
    /// with no output driver, pointer filter, shortcut or live dispatch path.
    func start(_ m:Workspace) {
        guard !running, m.everyday === self, m.canStartEveryday else { return }
        reset()
        owner = m
        m.endLive("Off")
        m.releaseKey()
        run = EverydayRun(config:m.config,now:now,wall:Date())
        running = true
        activity = ProcessInfo.processInfo.beginActivity(options:.userInitiatedAllowingIdleSystemSleep,
            reason:"User-started 30-minute everyday trackpad test")
        connect()
        guard running else { return }
        let watch = Timer(timeInterval:0.016,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer = watch
        RunLoop.main.add(watch,forMode:.common)
    }

    func interrupt() { run?.interrupt(at:now) }

    private func connect() {
        let child = Process(), output = Pipe(), input = Pipe()
        child.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource")
        child.arguments = ["--speed"]
        child.standardInput = input
        child.standardOutput = output
        child.standardError = FileHandle.nullDevice
        do { try child.run() }
        catch { stop("Couldn’t start the trackpad helper. Open the installed FLOW app."); return }
        helper = child; control = input
        let token = generation
        let handle = output.fileHandleForReading
        reader = Task.detached(priority:.userInitiated) { [weak self] in
            do {
                for try await line in handle.bytes.lines {
                    guard !Task.isCancelled else { return }
                    await self?.receive(line,token:token)
                }
                await self?.ended(token:token,clean:true)
            } catch { await self?.ended(token:token,clean:false) }
        }
    }

    private func disconnect() {
        generation = UUID()
        reader?.cancel(); reader = nil
        try? control?.fileHandleForWriting.close()
        control = nil; helper = nil
        connected = false
    }

    private func ended(token:UUID,clean:Bool) {
        guard running, token == generation else { return }
        guard clean else { stop("The trackpad stream was interrupted."); return }
        run?.eof(at:now)
        tick()
    }

    private func check(_ time:Double) -> Bool {
        guard running, let helper, let owner, let run else { return false }
        guard owner.canContinueEveryday, owner.config == run.config else {
            stop("FLOW state changed. Start again when ready."); return false
        }
        let exit = helper.isRunning ? nil : helper.terminationStatus
        let wall = Date()
        switch self.run?.health(now:time,wall:wall,status:exit) {
        case .reading:
            if run.elapsed(time) >= EverydayRun.duration { finish("",complete:true); return false }
            return true
        case .finishing: break
        case .rotate:
            disconnect()
            self.run?.rotate(now:time,wall:wall)
            connect()
        case .interrupted: stop("Your session was interrupted.")
        default: stop("The trackpad stopped responding. Start again when ready.")
        }
        return false
    }

    private func tick() {
        let time = now
        guard check(time) else { return }
        run?.sample(LiveInput.modifiers,at:time,button:NSEvent.pressedMouseButtons != 0)
        if let elapsed = run?.elapsed(time), elapsed != seconds {
            seconds = elapsed
            counts = run?.counts ?? counts
        }
    }

    private func receive(_ line:String,token:UUID) {
        let time = now
        guard generation == token, check(time) else { return }
        if line == "READY", run?.ready(at:time) == true { connected = true; return }
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if app == "com.apple.loginwindow" { stop("Your Mac was locked."); return }
        let external = app == Bundle.main.bundleIdentifier || owner?.menuPresented == true ? nil:app
        if run?.consume(line,now:time,app:external,key:LiveInput.modifiers,button:NSEvent.pressedMouseButtons != 0) != true {
            stop("Incomplete trackpad data. Start again when ready.")
        }
    }

    func stop(_ reason:String = "Stopped by you.") { finish(reason,complete:false) }

    private func finish(_ reason:String,complete:Bool) {
        guard running, let run else { return }
        running = false
        timer?.invalidate(); timer = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity); self.activity = nil }
        disconnect()
        let result = run.report(now:now,finished:Date(),complete:complete)
        self.run = nil; owner = nil
        report = result; counts = result.counts; seconds = result.seconds
        do {
            try result.save(to:folder)
            message = [reason,"Counts saved on this Mac."].filter { !$0.isEmpty }.joined(separator:" ")
        } catch { message = reason + " Couldn’t save counts. Review them here." }
    }
}

extension Workspace {
    var canContinueEveryday:Bool {
        showingEveryday && page == .audit && !paused && !needsRecovery && !live && !runtime.running &&
            !runtime.capturing && draft == nil && picker == nil && pinned == nil && !volumeStrip.visible &&
            !sound.enabled && !sound.pending && !stabilize
    }

    var canStartEveryday:Bool {
        canContinueEveryday && !everyday.running && config.error == nil
    }

    func showEveryday() {
        guard canTryAuditDraft, !everyday.running, !sound.pending, !volumeStrip.visible else { return }
        endLive("Off")
        showingEveryday = true
    }
}
