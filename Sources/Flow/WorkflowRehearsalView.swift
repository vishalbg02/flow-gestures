import SwiftUI
import FlowCore
import UniformTypeIdentifiers

/// Editing and timing stay isolated from the separate manual approvals sheet.
struct WorkflowRehearsalView: View {
    @EnvironmentObject private var m: Workspace
    @State private var steps: [WorkflowStep] = []
    @State private var ignorePin = false
    @State private var beforeImport: [WorkflowStep]?
    @State private var recipeError: String?
    @State private var preview: WorkflowPreviewClock?
    @State private var imported = false
    @State private var shareActions = false
    @State private var manual: WorkflowRun?

    init(steps: [WorkflowStep] = []) {
        _steps = State(initialValue:steps)
    }

    var body: some View {
        let report = Workflow(steps:steps,config:m.config,capabilities:localCapabilities(),
                              paused:m.paused,pinned:ignorePin ? nil : m.pinned)
        Card {
            HStack {
                Label("Rehearse a workflow",systemImage:"list.number").font(.headline)
                Spacer()
                Text("\(report.duration) s total delay").monospacedDigit().foregroundStyle(.secondary)
            }
            Text("Choose the app in front and the gesture for each step. Delays add to the timeline. This preview never runs actions or saves changes.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            recipeControls(report)
            if let comparison = report.comparison {
                Label(comparison,systemImage:"checklist").font(.headline)
                Text("These checks compare action names only. Changing an app or gesture removes its check. Tool destinations and device availability may still differ.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if let pin = m.config.profiles.first(where:{ $0.id == m.pinned }) {
                Toggle("Ignore the \(pin.name) pin in this preview",isOn:$ignorePin)
            }
            if m.live {
                Label("Turn off live gestures in Controls to preview the timing.",systemImage:"info.circle").foregroundStyle(.orange)
            }
            ForEach(report.results) { result in
                if let index = steps.firstIndex(where:{ $0.id == result.id }) {
                    Divider()
                    stepView(result,index:index)
                }
            }
            HStack {
                Button("Add step",systemImage:"plus") {
                    let prior = steps.last
                    steps.append(WorkflowStep(app:prior?.app ?? m.profile.id,trigger:prior?.trigger ?? .right))
                }
                .disabled(steps.count >= WorkflowRecipe.maxSteps)
                Spacer()
                Button("Reset example") { example() }
                Button("Preview timing",systemImage:"play.circle") {
                    guard beforeImport == nil, !m.paused, !m.live else { return }
                    preview = WorkflowPreviewClock(report)
                }.buttonStyle(.borderedProminent)
                    .disabled(steps.isEmpty || beforeImport != nil || m.live || m.paused)
            }
            if report.results.contains(where:{ $0.match.action == .tools }) {
                Divider()
                if imported || beforeImport != nil || steps.contains(where:\.imported) {
                    Text("Imported recipes stay in preview. Reset the example to create a local run.").font(.callout)
                } else {
                    HStack {
                        Text(ignorePin ? "Restore the live pin to run these steps." :
                             "Open tools one at a time. Review each destination first.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        Spacer()
                        Button("Manual run…",systemImage:"hand.tap") {
                            guard !m.live, m.acceptsBackgroundGestures, !m.needsRecovery, preview == nil else { return }
                            manual = WorkflowRun(steps:steps,config:m.config,pinned:m.pinned,
                                                 imported:imported || beforeImport != nil,ignoringPin:ignorePin)
                        }.disabled(ignorePin || m.live || !m.acceptsBackgroundGestures || m.needsRecovery)
                    }
                }
            }
        }
        .onAppear { if steps.isEmpty { example() } }
        .sheet(item:$manual) { run in
            WorkflowRunPanel(run).environmentObject(m)
        }
        .sheet(item:$preview) { clock in
            WorkflowPreviewPanel(clock:clock,profiles:m.config.profiles)
        }
        .onChange(of:m.pinned) { _,_ in ignorePin = false; preview = nil; manual = nil }
        .onChange(of:m.paused) { _,_ in preview = nil; manual = nil }
        .onChange(of:m.live) { _,_ in preview = nil; manual = nil }
        .onChange(of:m.config) { _,_ in preview = nil; manual = nil }
    }

    @ViewBuilder private func recipeControls(_ report:Workflow) -> some View {
        if let original = beforeImport {
            HStack {
                Label("Imported preview",systemImage:"doc.text.magnifyingglass").font(.headline)
                Spacer()
                Button("Cancel") { steps = original; beforeImport = nil }
                Button("Keep preview") { imported = true; beforeImport = nil }.buttonStyle(.borderedProminent)
            }
            Text("Review the app IDs and gestures below. Choose Keep preview to try the timing. This only changes your rehearsal.").font(.callout).foregroundStyle(.secondary)
        } else {
            HStack {
                Button("Import recipe…",systemImage:"square.and.arrow.down") { importRecipe() }
                Button("Export recipe…",systemImage:"square.and.arrow.up") { exportRecipe(report) }.disabled(steps.isEmpty)
                Spacer()
                Text("\(steps.count)/\(WorkflowRecipe.maxSteps)").monospacedDigit().foregroundStyle(.secondary)
            }
            Toggle("Include expected actions from this preview",isOn:$shareActions)
            Text(shareActions ? "Shares app IDs, gestures, delays and the action name shown for each step. Requires FLOW 0.9 or later. Tool destinations stay private." : "Shares app IDs, gestures and delays only. Each Mac uses its own bindings and tools.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
        if let recipeError {
            Label(recipeError,systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
        }
    }

    private func importRecipe() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.prompt = "Preview"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let imported = try WorkflowRecipe.read(url)
            shareActions = false
            beforeImport = steps
            steps = imported
            recipeError = nil
        } catch { recipeError = error.localizedDescription }
    }

    private func exportRecipe(_ report:Workflow) {
        do {
            let data = try shareActions ? WorkflowRecipe.encodeChecks(report) : WorkflowRecipe.encode(steps)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "FLOW Recipe.json"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try data.write(to:url,options:.atomic)
            recipeError = nil
        } catch { recipeError = error.localizedDescription }
    }

    private func example() {
        imported = false
        shareActions = false
        beforeImport = nil
        let first = m.profile
        let next = m.config.profiles.first { $0.id != first.id && !$0.excluded } ?? first
        steps = [WorkflowStep(app:first.id,trigger:.right),
                 WorkflowStep(app:next.id,trigger:.shortcut,delay:2)]
    }

    private func edit<T>(_ step: WorkflowStep, _ field: WritableKeyPath<WorkflowStep,T>) -> Binding<T> {
        Binding(get:{ step[keyPath:field] },set:{ value in
            if let index = steps.firstIndex(where:{ $0.id == step.id }) {
                steps[index][keyPath:field] = value
            }
        })
    }

    private func stepView(_ result: WorkflowResult,index: Int) -> some View {
        let step = result.step
        return VStack(alignment:.leading,spacing:9) {
            HStack {
                Text("Step \(index+1)  ·  \(result.time) s").font(.headline).monospacedDigit()
                Spacer()
                Picker("Wait",selection:edit(step,\.delay)) {
                    ForEach(0...60,id:\.self) { seconds in
                        Text("\(seconds) s").tag(seconds)
                    }
                }.frame(maxWidth:117)
                Button { steps.swapAt(index,index-1) } label: { Image(systemName:"arrow.up") }
                    .accessibilityLabel("Move step earlier").disabled(index == 0)
                Button { steps.swapAt(index,index+1) } label: { Image(systemName:"arrow.down") }
                    .accessibilityLabel("Move step later").disabled(index+1 == steps.count)
                Button { steps.removeAll { $0.id == step.id } } label: { Image(systemName:"minus.circle") }
                    .accessibilityLabel("Remove step").disabled(steps.count <= 1)
            }
            HStack {
                Picker("App",selection:edit(step,\.app)) {
                    if !m.config.profiles.contains(where:{ $0.id == step.app }) {
                        Text("No profile").tag(step.app)
                    }
                    ForEach(m.config.profiles) { profile in
                        Text(profile.name + (profile.excluded ? " · Excluded" : "")).tag(profile.id)
                    }
                }
                Picker("Trigger",selection:edit(step,\.trigger)) {
                    ForEach(Trigger.allCases) { trigger in Text(trigger.rawValue).tag(trigger) }
                }
            }
            Label(result.match.action.rawValue + "  ·  " + result.match.reason,systemImage:result.match.action.icon)
                .font(.body.weight(.medium)).fixedSize(horizontal:false,vertical:true)
            VStack(alignment:.leading,spacing:4) {
                if step.imported { Text(step.app).textSelection(.enabled) }
                if let expected = step.expectedAction, expected == result.match.action {
                    Label("Matches the shared action",systemImage:"checkmark.circle")
                }
                if let instruction = result.instruction { Text(instruction) }
                if let skipped = result.skipped { Text(skipped) }
                if !result.match.tools.isEmpty { Text(result.match.tools.map(\.title).joined(separator:"  ·  ")) }
                ForEach(result.warnings.indices,id:\.self) { i in
                    Label(result.warnings[i],systemImage:"info.circle")
                }
            }.font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func localCapabilities() -> WorkflowCapabilities {
        var status = WorkflowCapabilities()
        status.trackpad = FileManager.default.isExecutableFile(atPath:Bundle.main.bundlePath+"/Contents/Helpers/ContactSource")
        status.brightness = m.light != nil
        status.media = Playback.available
        status.volume = m.sound.enabled && m.sound.current != nil
        status.mute = status.volume && m.sound.current?.canMute == true
        status.keyboard = m.config.shortcut && m.shortcutState == .registered
        var ids = Set(steps.map(\.app))
        for step in steps {
            let match = m.config.resolve(step.trigger,app:step.app,pinned:ignorePin ? nil : m.pinned,paused:m.paused)
            for item in match.tools where item.url == nil && item.shortcutName == nil {
                ids.insert(item.target)
            }
        }
        status.missingApps = Set(ids.filter { $0 != "*" && NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0) == nil })
        return status
    }
}
