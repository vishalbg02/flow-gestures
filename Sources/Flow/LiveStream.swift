import Foundation
import FlowCore

/// Protocol and timing checks for the packaged ContactSource. Each helper
/// starts a new numbered stream. Never splice an incomplete stroke across runs.
struct LiveStream {
    enum Health: Equatable {
        case reading, finishing, rotate, congested, deviceStopped, noTrackpad, disconnected, interrupted, timeout
    }

    enum Purpose { case live, everyday }
    private let purpose:Purpose
    let start: Double
    private var lastCheck: Date
    private var lastNow: Double
    // Time the app itself was frozen. It says nothing about the helper.
    private var stalled = 0.0
    private var lastSample: Double?
    private var sequence: UInt32 = 0
    private var discardedAt: Double?
    private var latePacket: UInt32?
    private var exitCode: Int32?
    private(set) var recovering = false
    private var ended: Double?
    private var exited: Double?
    private var readyAt: Double?
    private var cutoff: Double
    var ready: Bool { readyAt != nil }
    private(set) var waitForLift: Bool

    init(start: Double, wall: Date, waitForLift: Bool = false, purpose:Purpose = .live) {
        self.purpose = purpose
        self.start = start
        self.lastCheck = wall
        lastNow = start
        self.waitForLift = waitForLift
        cutoff = start
    }

    mutating func handshake(at now: Double? = nil) -> Bool {
        let instant = now ?? start
        guard !ready, ended == nil, exited == nil, (0...3).contains(instant - start - stalled) else { return false }
        readyAt = instant
        return true
    }

    mutating func invalidate(at now: Double, touching: Bool) {
        cutoff = now
        if touching { waitForLift = true }
    }

    mutating func finish(at now: Double) {
        if ended == nil { ended = now }
    }

    /// A clock that never follows date changes and keeps counting in sleep.
    /// Compared with uptime, it reveals a sleep whose notification was missed.
    static func elapsedClock() -> Date {
        Date(timeIntervalSinceReferenceDate:Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW))/1e9)
    }

    /// Check both in the timer and before consuming events. Uptime excludes
    /// sleep. A missed system notification must not resurrect buffered input.
    /// A frozen app only loses its current stroke: accepts() rejects late samples.
    mutating func health(now: Double, wall: Date, exitStatus: Int32?) -> Health {
        let gap = wall.timeIntervalSince(lastCheck)
        let awake = now - lastNow
        lastCheck = wall
        lastNow = now
        if purpose == .everyday {
            guard (0...3).contains(gap) else { return .interrupted }
        } else {
            guard gap - max(0,awake) <= 1 else { return .interrupted }
            let freeze = min(gap,awake)
            if freeze > 0.5 { stalled += freeze }
        }
        let elapsed = now - start
        let maximum:Double = purpose == .everyday ? 1810 : 620
        guard elapsed >= 0, elapsed - stalled <= maximum, ready || elapsed - stalled <= 3 else { return .timeout }
        // Passive observation has its own bounded helper. An exit before
        // the UI deadline is always partial, even if the process exited cleanly.
        if purpose == .everyday {
            return ended == nil && exitStatus == nil ? .reading : .disconnected
        }
        // The helper found nothing to connect to, so no contact was ever read.
        if exitStatus == 4 && !ready { return .noTrackpad }
        // Exit and EOF can arrive in either order. Stop routing immediately on
        // the first signal and allow at most half a second for its counterpart.
        if let status = exitStatus {
            // The helper reports a full output pipe (8) or a stopped
            // device (9) only after teardown. Always wait for EOF as well.
            guard status == 0 || status == 8 || status == 9,
                  exitCode == nil || exitCode == status else { return .disconnected }
            if exited == nil { exited = now; exitCode = status }
        }
        guard ended != nil || exited != nil else { return .reading }
        let first = min(ended ?? now,exited ?? now)
        guard ready, (0..<0.5).contains(now - first) else { return .disconnected }
        guard ended != nil && exited != nil else { return .finishing }
        if exitCode == 8 { return .congested }
        if exitCode == 9 { return .deviceStopped }
        return first - start >= 614 ? .rotate : .disconnected
    }

    mutating func parse(_ line: String, now: Double = .infinity) -> Frame? {
        guard ready, ended == nil, exited == nil,
              let frame = validated(line,number:sequence &+ 1,now:now) else { return nil }
        lastSample = frame.time
        sequence &+= 1
        latePacket = nil
        return frame
    }

    // Check the timestamp before advancing the watermark. A single packet
    // dated in the future must not poison all subsequent sequence checks.
    private func validated(_ line:String,number:UInt32,now:Double) -> Frame? {
        let prefix = line.split(separator:" ",maxSplits:6)
        guard prefix.count == 7, let next = UInt32(prefix[1]), next == number,
              let contacts = Int(prefix[3]), let frame = Frame(line:line), frame.count <= 32,
              frame.time >= (lastSample ?? start - 0.002), frame.time <= now + 0.002 else { return nil }
        // Match ContactSource --speed before treating a packet as a lift.
        // Frame normalizes single-finger approach and release to count zero.
        if contacts != 1 {
            guard frame.id == 0, prefix[5] == "0", frame.x == 0, frame.y == 0, frame.area == 0 else { return nil }
        } else if frame.count == 1 {
            guard (-0.05...1.05).contains(frame.x), (-0.05...1.05).contains(frame.y),
                  (0...100_000_000).contains(frame.area) else { return nil }
        } else {
            guard (0...1).contains(frame.x), (0...1).contains(frame.y), frame.area == 0 else { return nil }
        }
        return frame
    }

    /// Discard a queued contact that began before focus, pin or rule changes.
    /// A release following any rejected segment cannot commit its old preview.
    mutating func accepts(_ frame: Frame, now: Double) -> Bool {
        guard let readyAt, ended == nil, exited == nil, !frame.approaching else { return false }
        if recovering || waitForLift {
            // Do not let a stale release re-arm after a reconnect or change of focus.
            if frame.count == 0, frame.time > cutoff, (-0.002...0.10).contains(now-frame.time) {
                recovering = false
                waitForLift = false
            }
            return false
        }
        // A queued touch sampled during warmup cannot become a new stroke
        // merely because the reader delivered it after the guard expired.
        guard frame.time > readyAt + 0.45, now > readyAt + 0.45, frame.time > cutoff,
              (-0.002...0.10).contains(now - frame.time) else {
            if frame.count > 0 { waitForLift = true }
            return false
        }
        return true
    }

    /// A single broken numbered packet can cancel the entire current contact
    /// without ending the session. Never parse its payload as a lift. Keep
    /// handshake, helper failure, repeat corruption and observation checks strict.
    mutating func discardInterruptedPacket(_ line: String, now: Double) -> Bool {
        guard purpose == .live, ready, ended == nil, exited == nil else { return false }
        if recovering {
            // The one missing neighbour of an adjacent swap may arrive
            // immediately afterwards. Neither half can end a contact.
            guard let latePacket, let discardedAt, (0...0.1).contains(now-discardedAt),
                  validated(line,number:latePacket,now:now) != nil else { return false }
            self.latePacket = nil
            invalidate(at:now,touching:true)
            return true
        }
        guard discardedAt.map({ now - $0 >= 10 }) ?? true else { return false }
        let header = line.split(separator:" ",maxSplits:2)
        guard header.count == 3, header[0] == "F", let number = UInt32(header[1]),
              number > 0, number >= sequence, number - sequence <= 2 else { return false }
        latePacket = number - sequence == 2 && validated(line,number:number,now:now) != nil ? sequence + 1 : nil
        sequence = number
        discardedAt = now
        recovering = true
        invalidate(at:now,touching:true)
        return true
    }
}
