import FlowCore
import SwiftUI

/// The preview samples the selected profile. Only the external app uses the live pin.
/// This value has no reference to a session, action driver or settings writer.
struct PracticeReason {
    struct Rule {
        let title: String
        let result: WorkflowResult
        let details: [String]
    }

    let preview: Rule
    let external: Rule?
    let conditions: String
    let hasHelper: Bool
    let conflict: String?

    init(config: Config, edge: Trigger, selected: String, front: String, frontName: String,
         pinned: String?, paused: Bool, capabilities: WorkflowCapabilities) {
        hasHelper = capabilities.trackpad
        func rule(_ app: String, pin: String?, testing: Bool) -> Rule {
            let profile = config.profiles.first { $0.id == app }
            let name = testing ? profile?.name ?? "Default" :
                (frontName.isEmpty || frontName == "Default" ? profile?.name ?? app : frontName)
            let title = (testing ? "Practice · " : "Other app · ") + name
            let owner = config.profiles.first { $0.id == (pin ?? app) } ?? config.profiles[0]
            let result = Workflow(steps:[WorkflowStep(app:app,trigger:edge)],config:config,
                                  capabilities:capabilities,paused:paused,pinned:pin).results[0]
            var notes = [String]()
            if paused {
                notes.append("Resume FLOW to test this rule.")
            } else if profile?.excluded == true {
                if let pin, let pinned = config.profiles.first(where:{ $0.id == pin }) {
                    notes.append("The exclusion also blocks the \(pinned.name) pin.")
                }
                notes.append("Review the exclusion for \(name) in Profiles.")
            } else if owner.excluded {
                notes.append("Unpin \(owner.name) in Profiles to restore automatic selection.")
            } else {
                if let pin {
                    if owner.id != pin {
                        notes.append("The pinned profile is missing. FLOW falls back to Default.")
                    } else if pin != app {
                        let automatic = config.resolve(edge,app:app)
                        notes.append("Unpin \(owner.name) in Profiles to use \(automatic.action.rawValue) for \(name).")
                    } else {
                        notes.append("\(owner.name) is also pinned for other apps.")
                    }
                }
                if result.match.action == .off {
                    notes.append("Select \(owner.name) and assign an action in Gestures.")
                } else {
                    let activationEdge: Trigger = edge == .media ? .bottom : edge
                    if owner.id != "*" {
                        let source = owner.tuning?[activationEdge] == nil ? "Default" : owner.name
                        notes.append("Activation comes from \(source).")
                    }
                    if result.match.action == .tools {
                        notes.append("Choose a tool from \(owner.name) · " + result.match.tools.map(\.title).joined(separator:", "))
                    }
                }
            }
            return Rule(title:title,result:result,details:notes)
        }

        preview = rule(selected,pin:nil,testing:true)
        external = front.isEmpty ? nil : rule(front,pin:pinned,testing:false)
        let tuning = LiveRoute(edge,config:config,app:selected,pinned:nil).tuning
        let zones = PhysicalZones(config,app:selected)
        let band = zones.twoWayLimits(edge)
        if edge.vertical && preview.result.match.action != .off && band == nil {
            conflict = "This zone leaves too little room to practice both directions from one spot. Extend the side zone in Gestures."
        } else { conflict = nil }
        if edge.doubleTap {
            conditions = (edge == .media ? "The bottom edge sets the tap key. " : "") +
                "Use one finger. Tap twice in the same spot within 450 ms."
        } else {
            let minimum = Int((tuning.minimumSlide(edge) * 100).rounded())
            let axis = edge.vertical ? "height" : "width"
            let start: String
            if let band {
                let midpoint = (band.lowerBound + band.upperBound) * 50
                let target = band.upperBound - band.lowerBound < 0.02 ? String(format:"%.1f",midpoint) : String(Int(midpoint.rounded()))
                start = "Touch the \(edge == .right ? "right":"left") edge about \(target)% up from the bottom."
            } else if tuning.centerTurn {
                start = "Start at the very bottom center."
            } else {
                start = "Start inside the active strip, away from corners."
            }
            conditions = start + " Slide at least \(minimum)% of the pad’s \(axis) and lift without clicking."
        }
    }
}

struct PracticeReasonCard: View {
    let reason: PracticeReason
    @State var expanded = false

    var body: some View {
        Card {
            DisclosureGroup(isExpanded:$expanded) {
                VStack(alignment:.leading,spacing:12) {
                    Text("The profile above controls this preview. Pins apply only outside practice. No actions run here.")
                    if reason.preview.result.instruction != nil { Text(reason.conditions) }
                    row(reason.preview)
                    PaperLine()
                    if let other = reason.external {
                        row(other,hiding:reason.preview.result.warnings)
                        Text("While FLOW is in front, this comparison uses the last active app.")
                    } else {
                        Text("No other app detected. Before starting, visit another app and return to compare its rules.")
                    }
                    Text("Practice uses your trackpad and needs no Accessibility permission.")
                }.font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(.top,10)
            } label: {
                let match = reason.preview.result.match
                Label("Why this rule?  ·  \(reason.preview.title)  ·  \(match.title)",systemImage:match.action.icon)
                    .font(.headline).fixedSize(horizontal:false,vertical:true)
            }
            if let conflict = reason.conflict {
                Label(conflict,systemImage:"exclamationmark.triangle")
                    .font(.callout).fixedSize(horizontal:false,vertical:true)
            }
            if !reason.hasHelper && (!expanded || reason.preview.result.instruction == nil) {
                Label("Trackpad helper missing. Open the complete FLOW app to practice.",systemImage:"exclamationmark.triangle")
                    .font(.callout).fixedSize(horizontal:false,vertical:true)
            }
        }.disclosureGroupStyle(PaperDisclosure())
    }

    private func row(_ rule: PracticeReason.Rule, hiding sharedWarnings: [String] = []) -> some View {
        let result = rule.result
        return VStack(alignment:.leading,spacing:5) {
            Label(rule.title + "  ·  " + result.match.title,systemImage:result.match.action.icon)
                .font(.headline).foregroundStyle(.primary)
            Text([result.step.trigger.rawValue,result.instruction,result.match.reason].compactMap { $0 }.joined(separator:"  ·  "))
            if let skipped = result.skipped { Text(skipped) }
            ForEach(rule.details,id:\.self) { Text($0) }
            ForEach(result.warnings.filter { !sharedWarnings.contains($0) },id:\.self) { warning in
                Label(warning,systemImage:"info.circle")
            }
        }
    }
}

struct PracticeReasonPanel: View {
    @EnvironmentObject private var m: Workspace

    var body: some View {
        let reason = PracticeReason(config:m.config,edge:m.edge,selected:m.selected,front:m.front,
                                    frontName:m.frontName,pinned:m.pinned,paused:m.paused,capabilities:capabilities)
        PracticeReasonCard(reason:reason)
    }

    private var capabilities: WorkflowCapabilities {
        var state = WorkflowCapabilities()
        state.trackpad = FileManager.default.isExecutableFile(atPath:Bundle.main.bundlePath+"/Contents/Helpers/ContactSource")
        state.brightness = m.light != nil
        state.media = Playback.available
        state.volume = m.sound.enabled && m.sound.current != nil
        state.mute = state.volume && m.sound.current?.canMute == true
        return state
    }
}
