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
    @State private var selected = Trigger.right
    @State private var forward = true
    @State private var replay = 0
    @State private var result:String?
    private var edge:Trigger { plan.examples.contains(selected) ? selected : plan.examples.first ?? .right }

    var body:some View {
        let route = LiveRoute(edge,config:plan.preview,app:"*",pinned:nil,soundEnabled:true)
        Card {
            HStack {
                Label(plan.proposal == nil ? "Your current turns" : "Recommended turns",systemImage:"arrow.turn.up.left").font(.headline)
                Spacer()
                Label("Preview only",systemImage:"lock.shield").foregroundStyle(.secondary)
            }
            Picker("Edge",selection:Binding(get:{ edge },set:{ selected = $0; result = nil; forward = true })) {
                ForEach(plan.examples) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            HStack(spacing:20) {
                GlassPad(edge:edge,action:route.match.action,value:0.5,label:"",showMeter:false)
                    .overlay { TurnGuide(edge:edge,up:forward).id(replay) }
                    .frame(width:198,height:124)
                VStack(alignment:.leading,spacing:7) {
                    Text(route.match.action.rawValue).font(.headline)
                    Text(instruction(route)).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Button(edge.vertical ? "Show up" : "Show right") { play(true) }
                        Button(edge.vertical ? "Show down" : "Show left") { play(false) }
                    }
                }
            }
            if let result {
                Label(result,systemImage:"checkmark.circle.fill").font(.callout).fixedSize(horizontal:false,vertical:true)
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

    private func instruction(_ route:LiveRoute) -> String {
        let start = edge.vertical ? "Start inside the highlighted side." : "Start in the middle of this edge."
        return start + " " + route.movementHint
    }

    private func play(_ direction:Bool) {
        guard let example = plan.simulate(edge,forward:direction) else { return }
        forward = direction
        replay += 1
        tried = example.previewResult != nil
        result = example.previewResult.map { $0 + " in the preview. Nothing changed on your Mac." } ?? example.explanation
    }
}
