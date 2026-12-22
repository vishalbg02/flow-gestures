import SwiftUI
import FlowCore

/// A read-only rehearsal. The example is deliberately isolated from local profiles.
struct SafariGuidePlan {
    static let safari = "com.apple.Safari"
    static let xcode = "com.apple.dt.Xcode"
    static let finder = "com.apple.finder"
    struct Row:Identifiable {
        let id:String
        let title:String
        let before, after:Match
    }

    let source:Config
    let proposed:Config
    let rows:[Row]
    let issue:String?
    let canTurn:Bool
    let rehearsal:ActivationReview?
    let demo:Bool

    init(config:Config,pin:String?,demo:Bool,turn:Bool) {
        self.demo = demo
        let base = demo ? Self.sample : config
        let effectivePin = demo ? nil : pin
        let safari = base.profiles.first { $0.id == Self.safari }
        let block:String?
        if base.error != nil { block = "Repair the current settings before trying this rule." }
        else if safari?.excluded == true { block = "Safari is excluded. Its gestures stay off." }
        else if effectivePin != nil { block = "A profile is pinned. Choose Automatic under Quick Tools before editing Safari." }
        else if safari == nil && base.profiles.count >= 100 { block = "The profile list is full. Free a space to add Safari." }
        else { block = nil }
        issue = block
        source = base
        var draft = base
        if block == nil {
            if safari == nil {
                // New profiles have their own tool list. Copy the active default
                // list so inherited top-edge and keyboard pickers stay identical.
                draft.profiles.append(Profile(Self.safari,"Safari",base.profiles[0].tools))
            }
            if safari?.bindings[.right] != .tools {
                draft.update(.right,app:Self.safari,action:.tools)
            }
        }
        let alternative = block == nil ? GestureAudit.turnDraft(draft,app:Self.safari,edge:.right) : nil
        canTurn = alternative != nil
        if turn, let alternative { draft = alternative }
        proposed = draft
        rehearsal = block == nil ? ActivationReview.evaluate(draft,edge:.right,app:Self.safari) : nil
        var contexts = [(Self.safari,"Safari"),(Self.xcode,"Xcode"),(Self.finder,"Finder")]
        if let game = base.profiles.first(where:{ $0.excluded && ![Self.safari,Self.xcode,Self.finder].contains($0.id) }) {
            contexts.append((game.id,game.name))
        }
        rows = contexts.map { id,title in
            Row(id:id,title:title,before:base.resolve(.right,app:id,pinned:effectivePin),
                after:draft.resolve(.right,app:id,pinned:effectivePin))
        }
    }

    private static var sample:Config {
        var config = Config()
        config.update(.right,app:safari,inherit:true)
        if let index = config.profiles.firstIndex(where:{ $0.id == xcode }) {
            config.profiles[index].tools = [Tool("Terminal","com.apple.Terminal"),Tool("Simulator","com.apple.iphonesimulator")]
        }
        var game = Profile("example.game","Excluded game",config.profiles[0].tools)
        game.excluded = true
        config.profiles.append(game)
        return config
    }

    @MainActor @discardableResult func review(in model:Workspace) -> Bool {
        guard !demo, issue == nil, source == model.config, !model.paused, !model.needsRecovery,
              model.acceptsBackgroundGestures, model.pinned == nil, !model.live,
              proposed.error == nil, proposed != source else { return false }
        model.selected = Self.safari
        model.editorTab = 3
        model.draft = proposed
        return true
    }
}

struct SafariGuide:View {
    @EnvironmentObject private var m:Workspace
    @State var expanded = false
    @State var demo = true
    @State private var turn = false

    var body:some View {
        Card {
            DisclosureGroup(isExpanded:$expanded) {
                contents.padding(.top,10)
            } label: {
                Label("Set up Quick Tools for Safari",systemImage:"safari").font(.headline)
            }
        }
    }

    private var contents:some View {
        let plan = SafariGuidePlan(config:m.config,pin:m.pinned,demo:demo,turn:turn)
        return VStack(alignment:.leading,spacing:14) {
            Picker("Preview",selection:$demo) {
                Text("Example").tag(true)
                Text("My settings").tag(false)
            }.labelsHidden().pickerStyle(.segmented)
                .onChange(of:demo) { _,_ in turn = false }
            Text(demo ? "A right-edge gesture opens a picker in Safari. The same gesture keeps its usual action in other apps. This example uses sample rules." :
                "Compare your right edge. Safari keeps its own tools, or copies Default’s tools if it has no profile yet.")
                .fixedSize(horizontal:false,vertical:true)
            HStack {
                Text("App").frame(width:100,alignment:.leading)
                Text("Before").frame(maxWidth:.infinity,alignment:.leading)
                Text("After").frame(maxWidth:.infinity,alignment:.leading)
            }.font(.callout.bold()).foregroundStyle(.secondary)
            ForEach(plan.rows) { row in
                HStack(alignment:.top) {
                    Text(row.title).font(.headline).frame(width:100,alignment:.leading).lineLimit(2)
                    outcome(row.before)
                    outcome(row.after)
                }
                Divider()
            }
            if let issue = plan.issue {
                Label(issue,systemImage:"info.circle").fixedSize(horizontal:false,vertical:true)
            } else if let result = plan.rehearsal {
                Label("Safari simulation  ·  \(result.intended)/2 intended  ·  \(result.conflicts.count)/6 unintended",
                      systemImage:result.conflicts.isEmpty ? "checkmark.shield":"exclamationmark.triangle")
                    .font(.headline).fixedSize(horizontal:false,vertical:true)
                if !result.conflicts.isEmpty {
                    Text("Also triggered by " + result.conflicts.joined(separator:", ") + ".")
                        .fixedSize(horizontal:false,vertical:true)
                }
                if plan.canTurn {
                    Toggle("Try an inward turn in Safari only",isOn:$turn).toggleStyle(.checkbox)
                }
                Text("Right edge  ·  " + result.tuning.caption + "  ·  No actions run in this preview.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if demo {
                Button("Check my settings") { demo = false }.buttonStyle(PrimaryButton())
            } else if plan.issue == nil {
                if m.live || !m.acceptsBackgroundGestures {
                    Text("Stop live gestures or finish your current activity before editing.")
                } else if plan.proposed == plan.source {
                    Text("Safari already uses Quick Tools on the right edge.")
                    Button("Edit Safari tools…") {
                        guard m.pinned == nil, m.config == plan.source, m.acceptsBackgroundGestures, !m.live else { return }
                        m.selected = SafariGuidePlan.safari
                        m.edit(tools:true)
                    }.controlSize(.large)
                } else {
                    Text("Review the change before saving. In Settings, choose Review previous settings to undo the last edit.")
                        .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal:false,vertical:true)
                    Button("Review Safari rule") { plan.review(in:m) }.buttonStyle(PrimaryButton())
                }
            }
        }
    }

    private func outcome(_ match:Match) -> some View {
        VStack(alignment:.leading,spacing:3) {
            Text(match.action == .tools ? match.tools.map(\.title).joined(separator:" + ") : match.action.rawValue)
                .lineLimit(3).fixedSize(horizontal:false,vertical:true)
            Text(match.reason).font(.callout).foregroundStyle(.secondary)
                .lineLimit(2).fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
