import Foundation

extension Config {
    /// Eligibility is a property of the saved rules. Sound can still be off for this session.
    package func precisionEdges(in app: String) -> [Trigger] {
        Studio.edges.filter {
            LiveRoute($0,config:self,app:app,pinned:nil,soundEnabled:true).acceptsPrecisionChord
        }
    }

    package var precisionGuidance: String {
        let steps = precise ? "All level slides use 1/64 steps." :
            applyOnLift == true ? "Levels set on lift use 1/16 steps." : "Levels move in 1/64 steps as you slide. Levels set on lift use 1/16."
        let count = profiles.filter { !precisionEdges(in:$0.id).isEmpty }.count
        guard count > 0 else {
            return steps + " To use Shift + Option, assign Option or Shift to a volume or brightness edge in Gestures."
        }
        let scope = count == 1 ? "1 profile supports" : "\(count) profiles support"
        let hint = precisionChord == true
            ? "Hold both keys from before contact until lift for half-speed changes. Use the usual key for taps."
            : "Turn it on to use both keys on Option or Shift level slides."
        return "\(steps) \(scope) Shift + Option. \(hint)"
    }
}

extension LiveRoute {
    package func activationGuidance(config: Config) -> String {
        guard supported else {
            return match.action.needsDetail ? "Choose what this gesture runs first." : "This edge is disabled."
        }
        guard let key = tuning.key else {
            if tuning.isEasy {
                let taps = tuning.bottomTapKey.map { " Hold \($0.rawValue) for double taps." } ?? ""
                return "Touch right at the edge without a key and slide along it. Pointing that starts there can also trigger the action." + taps
            }
            if let key = tuning.bottomTapKey {
                let taps = tuning.tapMode.fresh ? "Double taps require a fresh \(key.rawValue) press." : "Hold \(key.rawValue) through both taps."
                return "Start at the bottom center without a key. " + taps
            }
            if tuning.usesTurn { return "Start on the edge, move inward, then turn along the edge. Leave all modifier keys up." }
            if let delay = tuning.holdMS { return "Wait \(delay) ms before sliding. Pausing while pointing can also start this gesture." }
            return "An ordinary pointer movement along this edge can trigger the action. Choose a key to reduce accidental slides."
        }
        let risk: String
        switch key {
        case .command: risk = "Command-click can change a selection or open a link in a new tab."
        case .shift: risk = "Shift-click can extend a selection."
        case .control: risk = "Control-click can open a shortcut menu."
        case .option: risk = "Option-drag can copy a file in Finder."
        case .fn: risk = "The Globe or Fn key can also trigger your macOS keyboard shortcuts."
        }
        let start = tuning.fresh ? "Press \(key.rawValue) within half a second before touching the pad." : "Hold \(key.rawValue) as long as you like before touching the pad."
        let fine = acceptsPrecisionChord && config.precisionChord == true ? "\n\nShift + Option also works and moves the level at half speed. Use the usual key for taps." : ""
        return "\(start) Keep it down until you lift.\n\n\(risk) Clicking cancels the FLOW gesture.\(fine)"
    }
}
