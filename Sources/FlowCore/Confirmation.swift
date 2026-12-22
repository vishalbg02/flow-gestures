import Foundation

/// Rehearse both decisions before connecting the physical input provider.
package enum GuideIntro {
    case slide, point
    package var prompt: String {
        switch self {
        case .slide: "Imagine you slid up. Press Return or click Confirm to accept the preview."
        case .point: "Now imagine you were only pointing. Click Skip to leave the level alone."
        }
    }
    package var expected: PreviewDecision.Outcome { self == .slide ? .confirmed : .dismissed }
}

/// This gate never sees the task label. Decisions apply to one preview only.
/// No system action is attached, even after confirmation.
package struct PreviewDecision {
    package enum Outcome: String, Codable {
        case noPreview, confirmed, dismissed, interrupted
    }
    private var releasedAt: Double?
    private var liftedAt = 0.0
    private var enabled = false
    package private(set) var result: Outcome?
    package private(set) var elapsedMS: Int?
    package private(set) var shown = false
    package init() {}
    package mutating func propose(detected: String?, fresh: Bool, time: Double) {
        self = Self()
        liftedAt = time
        enabled = detected != nil && fresh
        if !enabled { result = .noPreview }
    }
    @discardableResult
    package mutating func advance(time: Double, clear: Bool, contact: Bool,
                                  choice: Outcome? = nil) -> Bool {
        guard enabled, result == nil else { return false }
        guard time >= liftedAt, !contact else { result = .interrupted; return false }
        guard let start = releasedAt else {
            if clear { releasedAt = time; shown = true }
            return false
        }
        let elapsed = time-start
        elapsedMS = max(0,Int(elapsed*1000))
        if !clear || elapsed < 0 { result = .interrupted }
        else if choice == .confirmed || choice == .dismissed {
            result = choice
            return true
        }
        return false
    }
}

package struct ConfirmationRecord: Codable {
    package let contact: PracticeRound.Score
    package let opened: Bool
    package let outcome: PreviewDecision.Outcome
    package let responseMS: Int?
    package init?(_ contact: PracticeRound.Score, _ decision: PreviewDecision) {
        guard let outcome = decision.result else { return nil }
        self.contact = contact
        self.outcome = outcome
        opened = decision.shown
        responseMS = decision.elapsedMS
    }
    package var matched: Bool {
        contact.isSlide && outcome == .confirmed && contact.detected == contact.direction
    }
    package var unintended: Bool {
        outcome == .confirmed && !matched
    }
}

package struct ConfirmationReport: Codable {
    package let version: Int
    package let protocolName: String
    package let completed: Date
    package let thresholdMS: Int
    package let timeoutMS: Int
    package let key: String
    package let retries: Int
    package let retryActivations: Int
    package let volumeWrites: Int
    package let filteredPointerMoves: Int
    package let scores: [ConfirmationRecord]
    package init?(round: PracticeRound, records: [ConfirmationRecord]) {
        guard round.complete, records.map(\.contact) == round.scores,
              records.map(\.contact.intent) == PracticeRound.confirmationTasks else { return nil }
        version = 3
        protocolName = "Self-paced preview and confirmation"
        completed = Date()
        thresholdMS = 500
        timeoutMS = 0 // Unlimited in this foreground simulation.
        key = "Option"
        retries = round.retries
        retryActivations = round.retryActivations
        volumeWrites = 0
        filteredPointerMoves = 0
        scores = records
    }
}
