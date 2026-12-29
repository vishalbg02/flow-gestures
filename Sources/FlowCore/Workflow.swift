import Foundation

/// A rehearsal is ephemeral. The model has match data, never action dispatchers.
package struct WorkflowStep: Identifiable, Equatable {
    package let id = UUID()
    package var app: String { didSet { if app != oldValue { expectedAction = nil } } }
    package var trigger: Trigger { didSet { if trigger != oldValue { expectedAction = nil } } }
    package fileprivate(set) var expectedAction: Action?
    package fileprivate(set) var imported = false
    package var delay: Int
    package init(app: String, trigger: Trigger, delay: Int = 0) {
        self.app = app
        self.trigger = trigger
        self.delay = delay
    }
}

/// Recipes reference local bindings only. A new step identity is created on
/// each import, even when the same app and gesture occur more than once.
package enum WorkflowRecipe {
    package static let maxSteps = 32
    package static let byteLimit = 32 * 1024
    private static let explanation = "Preview gestures in order using local FLOW profiles. Wait delaySeconds before each step. The app ID * uses Default. A recipe never runs actions."
    private static let checkedExplanation = explanation + " Compare expectedAction with the local rule. The name does not select an action or a tool."
    private struct Document: Codable {
        let version: Int
        let purpose: String
        let steps: [Reference]
    }
    private struct Reference: Codable {
        let appID: String
        let trigger: Trigger
        let delaySeconds: Int
        let expectedAction: Action?
    }

    private static func invalid(_ reason: String) -> NSError {
        NSError(domain:"FLOW.WorkflowRecipe",code:1,userInfo:[NSLocalizedDescriptionKey:reason])
    }

    private static func validate(_ doc: Document) throws {
        guard doc.version == 1 || doc.version == 2 else { throw invalid("Choose a version 1 or 2 FLOW recipe.") }
        guard doc.purpose == (doc.version == 1 ? explanation : checkedExplanation) else { throw invalid("This file does not match the FLOW recipe format.") }
        guard (1...maxSteps).contains(doc.steps.count) else { throw invalid("Choose 1–\(maxSteps) workflow steps.") }
        for (index,step) in doc.steps.enumerated() {
            guard (doc.version == 2) == (step.expectedAction != nil),
                  step.expectedAction.map(step.trigger.choices.contains) ?? true else {
                throw invalid("Check the expected action in step \(index+1).")
            }
            let app = step.appID
            guard app == "*" || (app.utf8.count <= 255 &&
                app.range(of:#"\A[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)+\z"#,options:.regularExpression) != nil)
            else { throw invalid("Check the app identifier in step \(index+1).") }
            guard (0...60).contains(step.delaySeconds) else { throw invalid("Step \(index+1) needs a delay from 0 to 60 seconds.") }
        }
    }

    package static func encode(_ steps: [WorkflowStep]) throws -> Data {
        let doc = Document(version:1,purpose:explanation,steps:steps.map {
            Reference(appID:$0.app,trigger:$0.trigger,delaySeconds:$0.delay,expectedAction:nil)
        })
        return try serialize(doc)
    }

    /// Opt-in export snapshots the displayed local decisions. No destination,
    /// permissions, hardware state or profile names are shared.
    package static func encodeChecks(_ report: Workflow) throws -> Data {
        let doc = Document(version:2,purpose:checkedExplanation,steps:report.results.map {
            Reference(appID:$0.step.app,trigger:$0.step.trigger,delaySeconds:$0.step.delay,
                      expectedAction:$0.match.action)
        })
        return try serialize(doc)
    }

    private static func serialize(_ doc: Document) throws -> Data {
        try validate(doc)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        let data = try encoder.encode(doc)
        guard data.count <= byteLimit else { throw invalid("Recipe exceeds the 32 KB limit.") }
        return data
    }

    package static func decode(_ data: Data) throws -> [WorkflowStep] {
        guard data.count <= byteLimit else { throw invalid("Recipe exceeds the 32 KB limit.") }
        guard String(data:data,encoding:.utf8) != nil,
              let doc = try? JSONDecoder().decode(Document.self,from:data) else {
            throw invalid("Choose a JSON recipe with valid app IDs, gesture names and whole-second delays.")
        }
        try validate(doc)
        // All fields are required, and none of the allowed keys or values
        // contain a colon. Each extra or duplicate key adds a separator that
        // JSONDecoder alone would silently ignore.
        let separators = data.lazy.filter { $0 == 0x3a }.count
        guard separators == 3 + (doc.version == 1 ? 3 : 4) * doc.steps.count else {
            throw invalid("Recipe includes extra or repeated fields.")
        }
        return doc.steps.map {
            var step = WorkflowStep(app:$0.appID,trigger:$0.trigger,delay:$0.delaySeconds)
            step.imported = true
            step.expectedAction = $0.expectedAction
            return step
        }
    }

    package static func read(_ url: URL) throws -> [WorkflowStep] {
        guard url.isFileURL, try url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true else {
            throw invalid("Choose a local JSON file.")
        }
        let handle = try FileHandle(forReadingFrom:url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount:byteLimit+1) ?? Data()
        return try decode(data)
    }
}

package struct WorkflowCapabilities {
    package var trackpad = false
    package var brightness = false
    package var media = false
    package var volume = false
    package var mute = false
    package var keyboard = false
    package var missingApps: Set<String> = []
    package init() {}
}

package struct WorkflowResult: Identifiable {
    package let step: WorkflowStep
    package var id: UUID { step.id }
    package let time: Int
    package let match: Match
    package let skipped: String?
    package let instruction: String?
    package let warnings: [String]
}

package struct Workflow {
    package let results: [WorkflowResult]
    package var duration: Int { results.last?.time ?? 0 }
    package var comparison: String? {
        let checks = results.filter { $0.step.expectedAction != nil }
        guard !checks.isEmpty else { return nil }
        let matched = checks.filter { $0.step.expectedAction == $0.match.action }.count
        if checks.count == 1 { return matched == 1 ? "The expected action matches this preview" : "The expected action differs from this preview" }
        return "\(matched) of \(checks.count) expected actions match this preview"
    }

    package init(steps: [WorkflowStep], config: Config, capabilities: WorkflowCapabilities,
                 paused: Bool = false, pinned: String? = nil) {
        var clock = 0
        results = steps.map { step in
            clock += min(60,max(0,step.delay))
            let match = config.resolve(step.trigger,app:step.app,pinned:pinned,paused:paused)
            let front = config.profiles.first { $0.id == step.app }
            let owner = config.profiles.first { $0.id == (pinned ?? step.app) } ?? config.profiles[0]
            let fallback = config.profiles[0].bindings[step.trigger] ?? .off
            let skipped: String?
            if paused { skipped = "Pause blocks app and Default rules." }
            else if front?.excluded == true || owner.excluded { skipped = "Exclusion takes priority over pinned and Default rules." }
            else if pinned != nil && pinned != step.app {
                skipped = "\(owner.name) is pinned. Skips automatic app selection."
            } else if owner.id != "*" && owner.bindings[step.trigger] != nil {
                skipped = "Overrides Default · \(fallback.rawValue)"
            } else if owner.id != "*" {
                skipped = "\(owner.name) has no override for this trigger."
            } else { skipped = nil }

            var warnings = [String]()
            if let expected = step.expectedAction, expected != match.action {
                warnings.append("Recipe expects \(expected.rawValue). This preview resolves to \(match.action.rawValue).")
            }
            if capabilities.missingApps.contains(step.app) {
                warnings.append("This app is missing on this Mac · \(step.app)")
            }
            if front == nil { warnings.append("No local profile for \(step.app). Review the fallback or choose another app.") }
            let instruction: String?
            if match.action == .off { instruction = nil }
            else if step.trigger == .shortcut {
                instruction = capabilities.keyboard ? "Control + Option + Space or menu bar" : "Menu bar"
                if config.shortcut && !capabilities.keyboard { warnings.append("The global keyboard shortcut is unavailable.") }
            } else {
                instruction = LiveRoute(step.trigger,config:config,app:step.app,pinned:pinned).instruction
                if !capabilities.trackpad { warnings.append("Requires the trackpad helper.") }
            }
            switch match.action {
            case .volume where !capabilities.volume:
                warnings.append("Requires enabled sound controls and a writable output.")
            case .mute where !capabilities.mute:
                warnings.append("Requires enabled sound controls and a mute-capable output.")
            case .brightness where !capabilities.brightness:
                warnings.append("Requires an adjustable display.")
            case .tracks where !capabilities.media, .play where !capabilities.media, .next where !capabilities.media, .previous where !capabilities.media:
                warnings.append("Media controls are unavailable.")
            case .seek where !capabilities.media:
                warnings.append("Media controls are unavailable.")
            case .keys, .shortcut:
                if match.detail == nil { warnings.append("Choose what this gesture runs first.") }
                else if let name = match.detail?.shortcut { warnings.append("“\(name)” asks before its first run.") }
                else { warnings.append("Needs permission in System Settings.") }
            case let action where action.needsAccess: warnings.append("Needs permission in System Settings.")
            case .tools:
                for tool in match.tools {
                    if let name = tool.shortcutName {
                        warnings.append("“\(name)” requires your confirmation in FLOW.")
                    } else if tool.url == nil && capabilities.missingApps.contains(tool.target) {
                        warnings.append("\(tool.title) is missing from this Mac.")
                    }
                }
            default: break
            }
            return WorkflowResult(step:step,time:clock,match:match,skipped:skipped,instruction:instruction,warnings:warnings)
        }
    }
}
