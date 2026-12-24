import SwiftUI
import FlowCore
import UniformTypeIdentifiers

/// Editing and timing stay isolated from the separate manual approvals sheet.
struct WorkflowRehearsalView: View {
    @EnvironmentObject private var m: Workspace
    @State private var steps: [WorkflowStep] = []
    private let ignorePin = false
    @State private var beforeImport: [WorkflowStep]?
    @State private var recipeError: String?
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
                Label("Quick Tools sequence",systemImage:"list.number").font(.headline)
                Spacer()
                Text("\(steps.count) steps").foregroundStyle(.secondary)
            }
            Text("Choose a profile for each step. You approve each tool before it opens.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            recipeControls(report)
            if let comparison = report.comparison {
                Label(comparison,systemImage:"checklist").font(.headline)
                Text("These checks compare action names only. Changing an app or gesture removes its check. Tool destinations and device availability may still differ.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if m.live {
                Label("Turn off gestures in Controls before running a sequence.",systemImage:"info.circle").foregroundStyle(.orange)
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
                    steps.append(WorkflowStep(app:prior?.app ?? m.profile.id,trigger:prior?.trigger ?? .shortcut))
                }
                .disabled(steps.count >= WorkflowRecipe.maxSteps)
                .help("Add another step using the previous profile. You can change it below.")
                Spacer()
                Button("Start over") { example() }
                    .help("Replace this sequence with one step for the selected profile.")

            }
            if report.results.contains(where:{ $0.match.action == .tools }) {
                Divider()
                if imported || beforeImport != nil || steps.contains(where:\.imported) {
                    Text("Imported files are read-only. Start over to create your own sequence.").font(.callout)
                } else {
                    HStack {
                        Text(ignorePin ? "Restore the live pin to run these steps." :
                             "Open tools one at a time. Review each destination first.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        Spacer()
                        Button("Run sequence…",systemImage:"hand.tap") {
                            guard !m.live, m.acceptsBackgroundGestures, !m.needsRecovery else { return }
                            manual = WorkflowRun(steps:steps,config:m.config,pinned:m.pinned,
                                                 imported:imported || beforeImport != nil,ignoringPin:ignorePin)
                        }.help("Review each destination and choose whether to open it.").disabled(ignorePin || m.live || !m.acceptsBackgroundGestures || m.needsRecovery)
                    }
                }
            }
        }
        .onAppear { if steps.isEmpty { example() } }
        .sheet(item:$manual) { run in
            WorkflowRunPanel(run).environmentObject(m)
        }
        .onChange(of:m.pinned) { _,_ in manual = nil }
        .onChange(of:m.paused) { _,_ in manual = nil }
        .onChange(of:m.live) { _,_ in manual = nil }
        .onChange(of:m.config) { _,_ in manual = nil }
    }

    @ViewBuilder private func recipeControls(_ report:Workflow) -> some View {
        if let original = beforeImport {
            HStack {
                Label("Imported steps",systemImage:"doc.text.magnifyingglass").font(.headline)
                Spacer()
                Button("Cancel") { steps = original; beforeImport = nil }
                Button("Keep steps") { imported = true; beforeImport = nil }.buttonStyle(.borderedProminent)
            }
            Text("Review these steps before keeping them. Imported files can’t run tools.").font(.callout).foregroundStyle(.secondary)
        } else {
            HStack {
                Button("Import recipe…",systemImage:"square.and.arrow.down") { importRecipe() }
                    .help("Review steps from a file. Imported steps cannot run tools.")
                Button("Export recipe…",systemImage:"square.and.arrow.up") { exportRecipe(report) }.disabled(steps.isEmpty)
                    .help("Save the sequence to a file without including tool destinations.")
                Spacer()
                Text("\(steps.count)/\(WorkflowRecipe.maxSteps)").monospacedDigit().foregroundStyle(.secondary)
            }
            Toggle("Include action names when sharing",isOn:$shareActions)
                .help("Let others compare the actions in this sequence with their own settings.")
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
        panel.prompt = "Review"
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
        steps = [WorkflowStep(app:m.profile.id,trigger:.shortcut)]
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
                Text("Step \(index+1)").font(.headline)
                Spacer()
                Button { steps.swapAt(index,index-1) } label: { Image(systemName:"arrow.up") }
                    .accessibilityLabel("Move step earlier").help("Move step earlier").disabled(index == 0)
                Button { steps.swapAt(index,index+1) } label: { Image(systemName:"arrow.down") }
                    .accessibilityLabel("Move step later").help("Move step later").disabled(index+1 == steps.count)
                Button { steps.removeAll { $0.id == step.id } } label: { Image(systemName:"minus.circle") }
                    .accessibilityLabel("Remove step").help("Remove step").disabled(steps.count <= 1)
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
                .help("Choose which profile provides the tools for this step.")
                if step.imported { Text(step.trigger.rawValue).foregroundStyle(.secondary) }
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
