import Foundation
import FlowCore

/// Store fixed categories only. System error messages and app names stay out of reports.
enum EverydayStop:String,Codable,CaseIterable {
    case user, closed, locked, sleep, state, unavailable, stream, malformed
    var message:String {
        switch self {
        case .user: "Stopped by you."
        case .closed: "The test window closed."
        case .locked: "Your Mac was locked."
        case .sleep: "The display, session or timer was interrupted."
        case .state: "FLOW state changed."
        case .unavailable: "Couldn’t start the trackpad helper. Open the installed FLOW app."
        case .stream: "The trackpad stream was interrupted."
        case .malformed: "The helper sent incomplete trackpad data."
        }
    }
}

/// Only the aggregate report crosses the file boundary.
struct EverydayReport:Codable,Equatable {
    let version:String
    let finished:Date
    let complete:Bool
    let seconds:Int
    let rotations:Int
    let interrupted:Int
    let counts:EverydayCounts
    let methods:[String:String]
    var stopped:EverydayStop?

    var summary:String {
        if !complete { return (stopped?.message ?? "Stopped early.") + " These are partial counts." }
        if counts.matches > 0 { return "Possible accidental gestures detected. Review the edges below." }
        if counts.episodes < 100 || counts.multi < 10 || counts.activeMinutes < 6 ||
            counts.starts.values.reduce(0,+) == 0 {
            return "Limited activity. No matches seen, but coverage was low."
        }
        if counts.previews > 0 { return "No completed matches. Some movements reached a level preview." }
        return "No matches during this session. Check which edges saw activity below."
    }

    func save(to directory:URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        try encoder.encode(self).write(to:Self.file(in:directory,complete:complete),options:.atomic)
    }
}

/// A separate, output-free path using the same packet and timing checks as live input.
struct EverydayRun {
    static let duration = 30*60
    let config:Config
    private(set) var stream:LiveStream
    private var monitor:EverydayMonitor
    private var began:Double?
    private var down = false
    private var lastTouch:Double?
    private var source:String?
    private(set) var rotations = 0
    private(set) var interrupted = 0
    var counts:EverydayCounts { monitor.counts }

    init(config:Config,now:Double,wall:Date) {
        self.config = config
        stream = LiveStream(start:now,wall:wall)
        monitor = EverydayMonitor(config:config)
    }

    mutating func ready(at now:Double) -> Bool {
        guard stream.handshake(at:now) else { return false }
        if began == nil { began = now }
        return true
    }

    func elapsed(_ now:Double) -> Int {
        guard let began else { return 0 }
        return Int(min(Double(Self.duration),max(0,now-began)))
    }

    mutating func interrupt(at now:Double) {
        if down { interrupted += 1 }
        stream.invalidate(at:now,touching:down)
        monitor.interrupt()
        source = nil
        down = false
        lastTouch = nil
    }

    mutating func rotate(now:Double,wall:Date) {
        interrupt(at:now)
        stream = LiveStream(start:now,wall:wall,waitForLift:stream.waitForLift)
        rotations += 1
    }

    mutating func eof(at now:Double) {
        interrupt(at:now)
        stream.finish(at:now)
    }

    mutating func health(now:Double,wall:Date,status:Int32?) -> LiveStream.Health {
        let result = stream.health(now:now,wall:wall,exitStatus:status)
        if result != .reading { interrupt(at:now) }
        return result
    }

    mutating func sample(_ key:Press,at now:Double,button:Bool) {
        if let lastTouch, down && now-lastTouch > 0.12 { interrupt(at:now) }
        if stream.ready { monitor.sample(key,at:now,button:button) }
    }

    /// Nil means the foreground is FLOW or no eligible app is active.
    mutating func consume(_ line:String,now:Double,app:String?,key:Press,button:Bool) -> Bool {
        guard let began, let frame = stream.parse(line) else { return false }
        if frame.approaching {
            if down { interrupt(at:now) }
            return true
        }
        let accepted = stream.accepts(frame,now:now)
        guard accepted, let app, !app.isEmpty, app != "com.apple.loginwindow",
              source == nil || app == source, now-began < Double(Self.duration) else {
            // A rejected release must clear the wait-for-lift latch.
            if frame.count == 0 { down = false }
            else if accepted { down = true }
            interrupt(at:now)
            return true
        }
        if frame.count == 0 && !down { return true }
        down = frame.count > 0
        lastTouch = down ? now:nil
        source = down ? app:nil
        monitor.receive(frame,app:app,key:key,button:button,elapsed:frame.time-began)
        return true
    }

    func report(now:Double,finished:Date,complete:Bool) -> EverydayReport {
        let seconds = elapsed(now)
        var methods = [String:String]()
        for edge in Studio.edges { methods[edge.rawValue] = config.tuning(for:edge,app:"*").caption }
        return EverydayReport(version:Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "local",
                              finished:finished,complete:complete && seconds == Self.duration,seconds:seconds,
                              rotations:rotations,interrupted:interrupted,counts:counts,methods:methods)
    }
}
