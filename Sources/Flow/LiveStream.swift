import Foundation
import FlowCore

/// Protocol and timing checks for the packaged ContactSource. Each helper
/// starts a new numbered stream. Never splice an incomplete stroke across runs.
struct LiveStream {
    enum Health: Equatable {
        case reading, finishing, rotate, disconnected, interrupted, timeout
    }

    enum Purpose { case live, everyday }
    private let purpose:Purpose
    let start: Double
    private var lastCheck: Date
    private var lastSample: Double?
    private var sequence: UInt32 = 0
    private var discardedAt: Double?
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
        self.waitForLift = waitForLift
        cutoff = start
    }

    mutating func handshake(at now: Double? = nil) -> Bool {
        let instant = now ?? start
        guard !ready, ended == nil, exited == nil, (0...3).contains(instant - start) else { return false }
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

    /// Check both in the timer and before consuming events. Uptime excludes
    /// sleep. A missed system notification must not resurrect buffered input.
    mutating func health(now: Double, wall: Date, exitStatus: Int32?) -> Health {
        let gap = wall.timeIntervalSince(lastCheck)
        lastCheck = wall
        guard (0...3).contains(gap) else { return .interrupted }
        let elapsed = now - start
        let maximum:Double = purpose == .everyday ? 1810 : 620
        guard elapsed >= 0, elapsed <= maximum, ready || elapsed <= 3 else { return .timeout }
        // Passive observation has its own bounded helper. An exit before
        // the UI deadline is always partial, even if the process exited cleanly.
        if purpose == .everyday {
            return ended == nil && exitStatus == nil ? .reading : .disconnected
        }
        // Exit and EOF can arrive in either order. Stop routing immediately on
        // the first signal and allow at most half a second for its counterpart.
        if let status = exitStatus {
            guard status == 0 else { return .disconnected }
            if exited == nil { exited = now }
        }
        guard ended != nil || exited != nil else { return .reading }
        let first = min(ended ?? now,exited ?? now)
        guard ready, first - start >= 614, (0..<0.5).contains(now - first) else { return .disconnected }
        return ended != nil && exited != nil ? .rotate : .finishing
    }

    mutating func parse(_ line: String) -> Frame? {
        guard ready, ended == nil, exited == nil else { return nil }
        let prefix = line.split(separator:" ",maxSplits:6)
        guard prefix.count == 7, let next = UInt32(prefix[1]), next == sequence &+ 1,
              let contacts = Int(prefix[3]), let frame = Frame(line:line), frame.count <= 32,
              frame.time >= (lastSample ?? start - 0.002) else { return nil }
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
        lastSample = frame.time
        sequence = next
        return frame
    }

    /// Discard a queued contact that began before focus, pin or rule changes.
    /// A release following any rejected segment cannot commit its old preview.
    mutating func accepts(_ frame: Frame, now: Double) -> Bool {
        guard let readyAt, ended == nil, exited == nil, !frame.approaching else { return false }
        if recovering {
            // Even a syntactically valid buffered release must not re-arm us.
            if frame.count == 0, frame.time > cutoff, (-0.002...0.10).contains(now - frame.time) {
                recovering = false
                waitForLift = false
            }
            return false
        }
        defer { if frame.count == 0 { waitForLift = false } }
        // A queued touch sampled during warmup cannot become a new stroke
        // merely because the reader delivered it after the guard expired.
        guard !waitForLift, frame.time > readyAt + 0.45, now > readyAt + 0.45, frame.time > cutoff,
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
        guard purpose == .live, ready, ended == nil, exited == nil, !recovering,
              discardedAt.map({ now - $0 >= 10 }) ?? true else { return false }
        let header = line.split(separator:" ",maxSplits:2)
        guard header.count == 3, header[0] == "F", let number = UInt32(header[1]),
              number > 0, number >= sequence, number - sequence <= 2 else { return false }
        sequence = number
        discardedAt = now
        recovering = true
        invalidate(at:now,touching:true)
        return true
    }
}
