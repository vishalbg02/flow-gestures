import Foundation
import FlowCore

/// Protocol and timing checks for the packaged ContactSource. Each helper
/// starts a new numbered stream. Never splice an incomplete stroke across runs.
struct LiveStream {
    enum Health: Equatable {
        case reading, finishing, rotate, disconnected, interrupted, timeout
    }

    let start: Double
    private var lastCheck: Date
    private var lastSample: Double?
    private var sequence: UInt32 = 0
    private var ended: Double?
    private var cutoff: Double
    private(set) var ready = false
    private(set) var waitForLift: Bool

    init(start: Double, wall: Date, waitForLift: Bool = false) {
        self.start = start
        self.lastCheck = wall
        self.waitForLift = waitForLift
        cutoff = start
    }

    mutating func handshake() -> Bool {
        guard !ready && ended == nil else { return false }
        ready = true
        return true
    }

    mutating func invalidate(at now: Double, touching: Bool) {
        cutoff = now
        if touching { waitForLift = true }
    }

    mutating func finish(at now: Double) { ended = now }

    /// Check both in the timer and before consuming events. Uptime excludes
    /// sleep. A missed system notification must not resurrect buffered input.
    mutating func health(now: Double, wall: Date, exitStatus: Int32?) -> Health {
        let gap = wall.timeIntervalSince(lastCheck)
        lastCheck = wall
        guard (0...3).contains(gap) else { return .interrupted }
        let elapsed = now - start
        guard elapsed >= 0, elapsed <= 620, ready || elapsed <= 3 else { return .timeout }
        if let ended {
            // The pipe may close just before Foundation publishes the exit code.
            guard ready, ended - start >= 614 else { return .disconnected }
            guard let status = exitStatus else { return now - ended < 0.5 ? .finishing : .disconnected }
            return status == 0 ? .rotate : .disconnected
        }
        // A late read from a dead helper must never confirm a gesture.
        if let status = exitStatus {
            return status == 0 && ready && elapsed >= 614 ? .finishing : .disconnected
        }
        return .reading
    }

    mutating func parse(_ line: String) -> Frame? {
        guard ready, ended == nil,
              let serial = line.split(separator:" ",maxSplits:2).dropFirst().first,
              let next = UInt32(serial), next == sequence &+ 1,
              let frame = Frame(line:line), frame.count <= 32,
              frame.time >= (lastSample ?? start - 0.002) else { return nil }
        lastSample = frame.time
        sequence = next
        return frame
    }

    /// Discard a queued contact that began before focus, pin or rule changes.
    /// A release following any rejected segment cannot commit its old preview.
    mutating func accepts(_ frame: Frame, now: Double) -> Bool {
        guard !frame.approaching else { return false }
        defer { if frame.count == 0 { waitForLift = false } }
        guard !waitForLift, now - start > 0.45, frame.time > cutoff,
              (-0.002...0.10).contains(now - frame.time) else {
            if frame.count > 0 { waitForLift = true }
            return false
        }
        return true
    }
}
