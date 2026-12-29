import FlowCore

/// Inspect what each saved profile would do in automatic mode. A temporary pin
/// can help find a profile, but must never replace another app's search results.
struct ProfileSearch: Equatable {
    enum Scope: String, CaseIterable {
        case all = "All profiles", custom = "Custom actions", inherited = "Inherited actions"
        case disabled = "Disabled actions", excluded = "Excluded apps", pinned = "Pinned profile"
    }
    var query = ""
    var trigger: Trigger?
    var scope = Scope.all

    struct Result: Identifiable {
        let profile: Profile
        let preview: Rule?
        var id: String { profile.id }
    }

    struct Rule {
        let trigger: Trigger
        let action: Action
        /// Includes the keys or Apple Shortcut.
        let title: String
        let origin: String
        let instruction: String

        static func title(_ trigger: Trigger) -> String {
            trigger == .shortcut ? "Keyboard shortcut" : trigger.rawValue
        }

        init(_ trigger: Trigger, profile: Profile, config: Config) {
            let route = LiveRoute(trigger,config:config,app:profile.id,pinned:nil)
            self.trigger = trigger
            action = route.match.action
            title = route.match.title
            origin = profile.id == "*" ? "Default" : profile.bindings[trigger] == nil ? "Inherited" : "Custom"
            if action == .off {
                instruction = ""
            } else if trigger == .shortcut {
                instruction = config.shortcut ? "Enabled in settings" : "Off in settings"
            } else {
                instruction = route.instruction + (action.needsAccess ? " · Needs permission in System Settings" : "")
            }
        }

        var keywords: String {
            var text = "\(Self.title(trigger)) \(title) \(instruction) \(origin)"
            switch action {
            case .tracks: text += " media skip tracks"
            case .seek: text += " media playback rewind forward"
            case .mic: text += " sound audio input"
            case .keylight: text += " keyboard light backlight key light"
            case .micLevel: text += " mic input volume gain"
            case .warmth: text += " night shift color temperature yellow"
            case .history: text += " redo undo"
            case .apps, .desktops, .window: text += " apps spaces windows"
            case .keys: text += " keyboard hotkey"
            case .play: text += " media playback"
            case .volume, .mute: text += " sound audio"
            case .brightness: text += " display"
            case .off: text += " off"
            default: break
            }
            return text.lowercased()
        }
    }

    func results(in config: Config, pinned: String?) -> [Result] {
        let words = query.lowercased().split { $0.isWhitespace || $0 == "-" || $0 == "/" }
        guard !words.isEmpty || query.allSatisfy(\.isWhitespace) else { return [] }
        let triggers = trigger.map { [$0] } ?? Trigger.allCases.filter { edge in
            // An extra corner that was never set up is not a disabled rule.
            !Trigger.optional.contains(edge) || config.profiles.contains { $0.bindings[edge] != nil }
        }
        return config.profiles.compactMap { profile in
            if scope == .pinned && profile.id != pinned { return nil }
            if scope == .excluded && !profile.excluded { return nil }
            // Index display names only. Never include a link's private path or query.
            let identity = "\(profile.name) \(profile.id) \(profile.excluded ? "excluded" : "")".lowercased()
            let terms = words.filter { !identity.contains($0) }
            let tools = profile.tools.map(\.title).joined(separator:" ").lowercased()
            let rulesOnly = scope == .custom || scope == .inherited || scope == .disabled
            if trigger == nil && !rulesOnly && terms.allSatisfy({ tools.contains($0) }) {
                return Result(profile:profile,preview:nil)
            }
            guard !profile.excluded else { return nil }

            // Match all remaining words on the same rule. A left-edge action
            // cannot satisfy a search for that action on the right edge.
            for edge in triggers {
                if scope == .custom && (profile.id == "*" || profile.bindings[edge] == nil) { continue }
                if scope == .inherited && profile.bindings[edge] != nil { continue }
                let rule = Rule(edge,profile:profile,config:config)
                if scope == .disabled && rule.action != .off { continue }
                // Match word starts so “right” never matches “brightness”.
                let tokens = rule.keywords.split { !$0.isLetter && !$0.isNumber }
                if terms.allSatisfy({ term in
                    tokens.contains { $0.hasPrefix(term) } || (rule.action == .tools && tools.contains(term))
                }) {
                    return Result(profile:profile,preview:rule)
                }
            }
            return nil
        }
    }
}
