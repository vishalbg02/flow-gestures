import SwiftUI
import FlowCore

/// A setup suggestion uses the same cross-profile simulations as Gesture check.
/// Skip the shortcut to review if even one custom rule still needs attention.
struct SetupTurns {
    let source:Config
    let proposal:GestureAudit.Proposal?
    let ordinary:Int
    let before:Int
    let intended:Int
    var preview:Config { proposal?.draft ?? source }

    static func check(_ source:Config) -> Self? {
        guard source.error == nil else { return nil }
        var reports = [GestureAudit]()
        for profile in source.profiles {
            guard !Task.isCancelled else { return nil }
            reports.append(GestureAudit(profile,config:source))
        }
        let before = reports.reduce(0) { $0 + $1.collisions }
        let intended = reports.reduce(0) { $0 + $1.intended }
        let proposal = GestureAudit.compareDefaults(source,reports:reports)
        let draft = proposal?.draft ?? source
        guard intended > 0, (proposal?.conflicts ?? before) == 0,
              (proposal?.matches ?? reports.reduce(0) { $0 + $1.matched }) == intended else { return nil }
        var sequence = SequenceAudit()
        for profile in draft.profiles {
            guard !Task.isCancelled else { return nil }
            sequence.check(profile,config:draft)
        }
        guard sequence.issues.isEmpty, sequence.interruptions == sequence.blocked,
              sequence.matched == sequence.expected, sequence.expected > 0 else { return nil }
        return Self(source:source,proposal:proposal,ordinary:reports.reduce(0) { $0 + $1.ordinary },
                    before:before,intended:intended)
    }

    var examples:[Trigger] {
        Studio.edges.filter {
            let route = LiveRoute($0,config:preview,app:"*",pinned:nil,soundEnabled:true)
            return route.supported && route.tuning.usesTurn
        }
    }

    func simulate(_ edge:Trigger,forward:Bool) -> Rehearsal? {
        guard examples.contains(edge) else { return nil }
        return Rehearsal(forward ? .forward:.backward,edge:edge,config:preview,app:"*")
    }
}

struct SetupTurnPreview:View {
    let plan:SetupTurns
    @Binding var tried:Bool
    @EnvironmentObject private var m:Workspace
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @Environment(\.colorScheme) private var scheme
    private var still:Bool { systemReduce || m.reduce }
    private var accent:Color { Color(rgb:scheme == .dark ? 0x74cfff : 0x1756c4) }
    @State private var selected = Trigger.right
    @State private var forward = true
    @State private var replay = 0
    @State private var result:String?
    private var edge:Trigger { plan.examples.contains(selected) ? selected : plan.examples.first ?? .right }

    var body:some View {
        let route = LiveRoute(edge,config:plan.preview,app:"*",pinned:nil,soundEnabled:true)
        Card {
            HStack {
                Text(plan.proposal == nil ? "One-finger turns" : "Recommended turns")
                    .font(.system(size:16,weight:.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Label("Preview only",systemImage:"lock.shield").foregroundStyle(.secondary)
            }
            Picker("Edge",selection:Binding(get:{ edge },set:{ selected = $0; result = nil; forward = true })) {
                ForEach(plan.examples) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            HStack(spacing:20) {
                GlassPad(edge:edge,action:route.match.action,value:0.5,label:"",showMeter:false)
                    .overlay { TurnGuide(edge:edge,up:forward).id(replay) }
                    .frame(width:193,height:122)
                    .accessibilityHidden(true)
                VStack(alignment:.leading,spacing:10) {
                    Label(route.match.action.rawValue,systemImage:route.match.action.icon)
                        .font(.headline).foregroundStyle(accent)
                    Text(instruction(route)).fixedSize(horizontal:false,vertical:true)
                    HStack(spacing:8) {
                        directionButton(true)
                        directionButton(false)
                    }
                }
            }.padding(.vertical,4)
            if let result {
                Label(result,systemImage:tried ? "checkmark.circle.fill" : "info.circle")
                    .font(.callout.weight(.medium)).foregroundStyle(accent)
                    .fixedSize(horizontal:false,vertical:true)
                    .transition(still ? .identity:.opacity)
            }
            Divider()
            DisclosureGroup("How these turns were checked") {
                let summary = plan.before == 0 ? "No unintended matches in \(plan.ordinary) ordinary movements." :
                    "Unintended matches dropped from \(plan.before) to 0 in \(plan.ordinary) ordinary movements."
                Text("All \(plan.intended) simulated gestures matched. " + summary)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                if plan.proposal != nil {
                    Text("Only the Default profile changes. Your custom rules stay in place.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }
        }
    }

    private func directionButton(_ positive:Bool) -> some View {
        let direction = edge.vertical ? (positive ? "up":"down") : (positive ? "right":"left")
        let chosen = result != nil && forward == positive
        return Button {
            play(positive)
        } label: {
            Label(direction.capitalized,systemImage:"arrow."+direction)
                .font(.callout.weight(.semibold))
                .frame(minWidth:70,minHeight:32).padding(.horizontal,6)
                .foregroundStyle(accent)
                .background(accent.opacity(chosen ? 0.18:0.09),in:RoundedRectangle(cornerRadius:9))
                .overlay(RoundedRectangle(cornerRadius:9).stroke(accent.opacity(chosen ? 0.58:0.13)))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("Show \(direction)")
            .accessibilityHint("Preview a turn on the \(edge.rawValue.lowercased()).")
    }

    private func instruction(_ route:LiveRoute) -> String {
        if route.tuning.centerTurn { return route.movementHint }
        let start = edge.vertical ? "Start at the \(edge.rawValue.lowercased())." : "Start at the center of the \(edge.rawValue.lowercased())."
        return start + " " + route.movementHint
    }

    private func play(_ direction:Bool) {
        guard let example = plan.simulate(edge,forward:direction) else { return }
        forward = direction
        replay += 1
        tried = example.previewResult != nil
        withAnimation(still ? nil:.smooth(duration:0.18)) {
            result = example.previewResult.map { $0 + " in the preview. Your Mac is unchanged." } ?? example.explanation
        }
    }
}
