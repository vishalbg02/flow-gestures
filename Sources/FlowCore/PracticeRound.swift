import Foundation

/// A small within-contact comparison. Both rules observe the same attempt.
package struct PracticeRound {
    package struct Score: Codable, Equatable {
        package let intent: String
        package let direction: String
        package let normal: Bool
        package let recent: Bool
        package let keyFresh: Bool
        package let detected: String?
        package let isSlide: Bool
    }
    package static let tasks = ["Slide","Point with key held","Point with fresh key","Slide","Point with fresh key","Point with key held"]
    package static let confirmationTasks = ["Slide", "Point with fresh key", "Point with key held", "Slide",
                                            "Point with fresh key", "Slide", "Slide", "Point with key held"]
    private let plan: [String]
    package private(set) var scores = [Score]()
    package private(set) var retries = 0
    package private(set) var retryActivations = 0
    package private(set) var reached = false
    package private(set) var failure: String?
    package var complete: Bool { scores.count == plan.count }
    package var needsFresh: Bool { !complete && plan[scores.count] != "Point with key held" }
    package var up: Bool { scores.count.isMultiple(of:2) }
    private var first: Frame?
    private var fresh = false
    private var detection: Detection?
    package init(confirmation: Bool = false) { plan = confirmation ? Self.confirmationTasks : Self.tasks }
    package mutating func invalidate(_ reason: String) {
        if first != nil && failure == nil { failure = reason }
    }
    package mutating func observe(_ f: Frame, held: Bool, recent: Bool, button: Bool, detection hit: Detection?) {
        guard !complete, f.count > 0 else { return }
        if first == nil {
            first = f; fresh = recent; failure = nil
            if recent != needsFresh { invalidate(needsFresh ? "Touch within half a second of pressing Option." : "Hold Option until the cue changes.") }
            if !held { invalidate("Press Option before contact.") }
            if f.x < 0.88 || !(0.25...0.75).contains(f.y) { invalidate("Begin in the middle half of the right edge.") }
        }
        guard let first else { return }
        if f.count != 1 || button || f.id != first.id || !held { invalidate("Keep Option down and use one finger without clicking.") }
        if (f.y-first.y)*(up ? 1 : -1) >= 0.16 { reached = true }
        if let hit, hit.first, hit.trigger == .right { detection = hit }
    }
    @discardableResult package mutating func finish() -> Bool {
        guard !complete, first != nil else { return false }
        defer { first = nil; detection = nil; reached = false }
        if !reached { invalidate("Travel at least a fifth of the trackpad in the indicated direction.") }
        guard failure == nil else {
            retries += 1
            if detection != nil { retryActivations += 1 }
            return false
        }
        let task = plan[scores.count]
        let actual = detection.map { $0.delta > 0 ? "up" : "down" }
        let expected = up ? "up" : "down"
        let recognized = task == "Slide" ? actual == expected : actual != nil
        scores.append(Score(intent:task,direction:expected,normal:recognized,recent:recognized && detection?.fresh == true,
                            keyFresh:fresh,detected:actual,isSlide:task == "Slide"))
        return true
    }
}
