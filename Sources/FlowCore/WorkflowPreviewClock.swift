import Foundation

/// Immutable, resolved rehearsal steps plus a logical clock. There is no path
/// from the timeline to an action dispatcher or to the imported recipe file.
package struct WorkflowPreviewClock: Identifiable {
    package enum Phase { case ready, playing, paused, cancelled, finished }
    package struct Event: Identifiable {
        package let id: Int
        package let round: Int
        package let number: Int
        package let time: Int
        package let result: WorkflowResult
        package var status: String {
            if result.match.action == .off { return "Blocked" }
            if !result.warnings.isEmpty { return "Review" }
            return "Preview"
        }
    }

    package let id = UUID()
    package static let repeatLimit = 3
    private let workflow: Workflow
    package private(set) var rounds = 1
    package private(set) var elapsed = 0
    package private(set) var history = [Event]()
    package private(set) var phase = Phase.ready
    package private(set) var timerID: UUID?
    package var count: Int { workflow.results.count * rounds }
    package var duration: Int { workflow.duration * rounds }
    package var next: Event? {
        let index = history.count
        guard index < count, phase != .cancelled else { return nil }
        let round = index / workflow.results.count
        let offset = index % workflow.results.count
        let result = workflow.results[offset]
        return Event(id:index,round:round+1,number:offset+1,
                     time:round*workflow.duration+result.time,result:result)
    }

    package init?(_ report: Workflow) {
        guard (1...WorkflowRecipe.maxSteps).contains(report.results.count),
              report.results.allSatisfy({ (0...60).contains($0.step.delay) }) else { return nil }
        workflow = report
    }

    package mutating func setRounds(_ value: Int) {
        guard phase == .ready, (1...Self.repeatLimit).contains(value) else { return }
        rounds = value
    }

    package mutating func play() {
        guard phase == .ready || phase == .paused else { return }
        phase = .playing
        timerID = UUID()
        showDueEvents()
    }

    package mutating func pause() {
        guard phase == .playing else { return }
        phase = .paused
        timerID = nil
    }

    /// A cancelled timer cannot advance a later run, even after resume.
    package mutating func tick(_ token: UUID) {
        guard phase == .playing, timerID == token else { return }
        elapsed += 1
        showDueEvents()
    }

    /// Step shows exactly one entry even when several have the same timestamp.
    package mutating func step() {
        guard phase == .ready || phase == .paused, let event = next else { return }
        elapsed = event.time
        history.append(event)
        phase = history.count == count ? .finished : .paused
    }

    package mutating func cancel() {
        guard phase == .playing || phase == .paused else { return }
        timerID = nil
        phase = .cancelled
    }

    package mutating func reset() {
        guard phase == .finished || phase == .cancelled else { return }
        history.removeAll()
        elapsed = 0
        phase = .ready
    }

    private mutating func showDueEvents() {
        while let event = next, event.time <= elapsed { history.append(event) }
        if history.count == count {
            phase = .finished
            timerID = nil
        }
    }
}
