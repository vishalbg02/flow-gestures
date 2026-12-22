import Foundation

/// Read-only CLI for the same simulation shown in Gesture check. No framework
/// for dispatch, app names, raw samples or user targets in the output.
@main enum CheckSavedRules {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            print("Pass a local FLOW settings file.")
            exit(2)
        }
        let file = URL(fileURLWithPath:CommandLine.arguments[1])
        let original = try Data(contentsOf:file)
        let config = try Storage.load(file)
        let reports = config.profiles.map { GestureAudit($0,config:config) }
        print("Profiles \(reports.count) • automatic selection • simulated hardware available")
        print("Saved rules: \(reports.map(\.matched).reduce(0,+))/\(reports.map(\.intended).reduce(0,+)) intended, \(reports.map(\.collisions).reduce(0,+))/\(reports.map(\.ordinary).reduce(0,+)) unintended.")
        var sequence = SequenceAudit()
        for profile in config.profiles { sequence.check(profile,config:config) }
        print("Repeated slides: \(sequence.matched)/\(sequence.expected) recovered, \(sequence.blocked)/\(sequence.interruptions) interruptions blocked.")
        if let proposal = GestureAudit.compareDefaults(config,reports:reports) {
            for edge in proposal.changed {
                print("Default \(edge.rawValue) • \(config.tuning(for:edge,app:"*").caption) → \(proposal.draft.tuning(for:edge,app:"*").caption)")
            }
            print("Unsaved draft: \(proposal.matches) intended, \(proposal.conflicts) unintended.")
            for profile in config.profiles {
                for trigger in Trigger.allCases {
                    precondition(config.resolve(trigger,app:profile.id) == proposal.draft.resolve(trigger,app:profile.id))
                }
            }
            print("Actions and tool assignments unchanged.")
        }
        let current = try Data(contentsOf:file)
        guard current == original else { throw CocoaError(.fileReadUnknown) }
        print("Saved settings unchanged.")
        guard sequence.blocked == sequence.interruptions else {
            print("FAIL An interrupted slide proposed an action.")
            exit(1)
        }
    }
}
