import Foundation
import FlowCore

/// A manual queue of local Quick Tools choices. A timer can never advance a step.
struct WorkflowRun: Identifiable {
    let id = UUID()
    let steps: [WorkflowStep]
    let config: Config
    let pinned: String?
    private(set) var index = 0
    private(set) var sent = 0
    private(set) var pending: ToolReview?
    private(set) var paused = false
    private(set) var stopped = false
    private(set) var issue: String?

    var current: WorkflowStep? { !stopped && steps.indices.contains(index) ? steps[index] : nil }

    init?(steps:[WorkflowStep], config:Config, pinned:String?, imported:Bool, ignoringPin:Bool) {
        guard !imported, !steps.contains(where:\.imported), !ignoringPin, (1...WorkflowRecipe.maxSteps).contains(steps.count),
              !config.profiles.isEmpty,
              pinned == nil || config.profiles.contains(where:{ $0.id == pinned && !$0.excluded }),
              steps.contains(where:{ config.resolve($0.trigger,app:$0.app,pinned:pinned).action == .tools })
        else { return nil }
        self.steps = steps
        self.config = config
        self.pinned = pinned
    }

    struct Context {
        let app: String
        let config: Config
        let pinned: String?
        let allowed: Bool
    }

    func block(_ context:Context) -> String? {
        guard let step = current else { return "This run is over." }
        guard context.allowed, !context.app.isEmpty else { return "Return to FLOW with live gestures off." }
        guard context.config == config, context.pinned == pinned else { return "Settings changed. Stop and review the steps again." }
        guard let profile = config.profiles.first(where:{ $0.id == step.app }) else { return "Local profile missing." }
        let planned = config.resolve(step.trigger,app:step.app,pinned:pinned)
        guard planned.action == .tools else { return "Preview only · \(planned.action.rawValue). You can skip this step." }
        let active = config.profiles.first { $0.id == context.app }
        guard active?.excluded != true else { return "This app is excluded. Switch apps or skip this step." }
        guard step.app == (active?.id ?? "*") else {
            let name = step.app == "*" ? "an app without a custom profile" : profile.name
            return "Switch to \(name), then come back to FLOW. Or skip this step."
        }
        guard config.resolve(step.trigger,app:context.app,pinned:pinned) == planned else {
            return "The active rule differs from your preview."
        }
        return nil
    }

    func tools(_ context:Context) -> [Tool] {
        guard !paused, let step = current, block(context) == nil else { return [] }
        return config.resolve(step.trigger,app:context.app,pinned:pinned).tools
    }

    mutating func select(_ item:Tool, context:Context, resolve:(Tool) -> URL?) {
        guard pending == nil, item.valid, tools(context).contains(item), let url = resolve(item) else { return }
        pending = ToolReview(item:item,destination:url,origin:context.app)
        issue = nil
    }

    mutating func confirm(_ review:ToolReview, context:Context, resolve:(Tool) -> URL?, open:(URL) -> Bool) {
        guard pending == review else { return }
        pending = nil
        guard context.app == review.origin, tools(context).contains(review.item),
              resolve(review.item) == review.destination else {
            issue = "App or destination changed. Review the tool again."
            return
        }
        guard open(review.destination) else {
            issue = "macOS couldn’t open that tool. Choose another or skip."
            return
        }
        sent += 1
        index += 1
        paused = current != nil
    }

    mutating func back() { pending = nil; issue = nil }
    mutating func skip() {
        guard current != nil, !paused, pending == nil else { return }
        issue = nil
        index += 1
    }
    mutating func pause() { pending = nil; paused = current != nil }
    mutating func resume() { paused = false }
    mutating func stop() { pending = nil; stopped = true }
}
