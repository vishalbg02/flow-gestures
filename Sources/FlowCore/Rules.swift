import Foundation

package enum Trigger: String, CaseIterable, Codable, Identifiable {
    case right = "Right edge", left = "Left edge", top = "Top edge"
    case bottom = "Bottom edge", corner = "Top-right double tap", media = "Bottom double tap"
    case shortcut = "Quick Tools"
    package var id: String { rawValue }
    package var vertical: Bool { self == .left || self == .right }
    package var doubleTap: Bool { self == .corner || self == .media }
    package var choices: [Action] {
        if self == .shortcut { return [.tools, .off] }
        if doubleTap { return [.mute, .play, .tools, .off] }
        return [.volume, .brightness, .tracks, .tools, .zoom, .off]
    }
}

package enum Action: String, Codable {
    case zoom = "Zoom", volume = "Volume", brightness = "Brightness", mute = "Mute"
    case tracks = "Previous / next", play = "Play / pause", tools = "Quick Tools", off = "Disabled"
    package var icon: String {
        switch self {
        case .zoom: "plus.magnifyingglass"
        case .volume: "speaker.wave.2.fill"
        case .brightness: "sun.max.fill"
        case .mute: "speaker.slash.fill"
        case .tracks: "forward.end.fill"
        case .play: "playpause.fill"
        case .tools: "square.grid.2x2.fill"
        case .off: "minus.circle"
        }
    }
}

package struct Tool: Codable, Equatable, Identifiable {
    package var title: String
    package var target: String
    package var id: String { target }
    package init(_ title: String, _ target: String) { self.title = title; self.target = target }
    // Store a name, never an executable URL, external input or callback.
    private static let shortcutPrefix = "flow-shortcut:"
    package static func shortcut(_ name: String) -> Tool? {
        let item = Tool(name, shortcutPrefix + name)
        return item.shortcutName == nil ? nil : item
    }
    package var shortcutName: String? {
        guard target.hasPrefix(Self.shortcutPrefix) else { return nil }
        let name = String(target.dropFirst(Self.shortcutPrefix.count))
        guard title == name, (1...60).contains(name.count),
              name == name.trimmingCharacters(in:.whitespacesAndNewlines),
              name.rangeOfCharacter(from:.controlCharacters) == nil else { return nil }
        return name
    }
    package var shortcutURL: URL? {
        guard let name = shortcutName,
              let encoded = name.addingPercentEncoding(withAllowedCharacters:.alphanumerics) else { return nil }
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.percentEncodedQuery = "name=" + encoded
        return components.url
    }
    package var url: URL? {
        guard let c = URLComponents(string: target), c.scheme?.lowercased() == "https",
              let host = c.host, !host.isEmpty, c.user == nil, c.password == nil else { return nil }
        return c.url
    }
    package var valid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 60 &&
        title.rangeOfCharacter(from:.controlCharacters) == nil &&
        target.rangeOfCharacter(from:.controlCharacters) == nil &&
        target.count <= 2048 && (shortcutURL != nil || url != nil ||
            target.range(of: #"^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)+$"#, options: .regularExpression) != nil)
    }
}

package struct Profile: Codable, Equatable, Identifiable {
    package var id: String
    package var name: String
    package var excluded = false
    package var bindings: [Trigger: Action] = [:]
    package var tuning: [Trigger: Tuning]?
    package var tools: [Tool]
    package init(_ id: String, _ name: String, _ tools: [Tool], _ bindings: [Trigger: Action] = [:]) {
        self.id = id; self.name = name; self.tools = tools; self.bindings = bindings
    }
}

package struct Match: Equatable {
    package let action: Action
    package let reason: String
    package let tools: [Tool]
    init(_ action: Action, _ reason: String, _ tools: [Tool] = []) {
        self.action = action; self.reason = reason; self.tools = action == .tools ? tools : []
    }
}

package enum Key: String, Codable, CaseIterable {
    case option = "Option", shift = "Shift", control = "Control", command = "Command", fn = "Fn"
}

package struct Config: Codable, Equatable {
    package var version = 1
    package var profiles: [Profile]
    package var key = Key.option
    package var fresh = true
    package var width = 0.12
    package var start = 0.0
    package var end = 1.0
    package var sensitivity = 1.0
    package var precise = false
    package var flip = false
    package var reverse = false
    package var haptics = false
    package var hud = true
    package var shortcut = false
    package var excludeCorners: Bool?
    package var precisionChord: Bool?
    package var hudStyle: String?
    package var hapticStyle: String?

    package init() {
        let notes = Tool("Notes","com.apple.Notes"), calculator = Tool("Calculator","com.apple.calculator")
        let terminal = Tool("Terminal","com.apple.Terminal")
        profiles = [
            Profile("*","Default",[notes,calculator,terminal],
                    [.right:.volume, .left:.brightness, .top:.tools, .bottom:.tracks,
                     .corner:.mute, .media:.play, .shortcut:.tools]),
            Profile("com.apple.Safari","Safari",[notes,calculator],[.right:.tools]),
            Profile("com.apple.dt.Xcode","Xcode",[terminal,Tool("Documentation","https://developer.apple.com/documentation/")],[.right:.tools]),
            Profile("com.apple.finder","Finder",[notes,calculator,terminal]),
            Profile("com.apple.Music","Music",[Tool("Music","com.apple.Music"),Tool("Clock","com.apple.clock"),notes],[.right:.tracks])
        ]
    }

    package func resolve(_ trigger: Trigger, app: String, pinned: String? = nil, paused: Bool = false) -> Match {
        if paused { return Match(.off,"FLOW is paused") }
        let front = profiles.first { $0.id == app }
        if front?.excluded == true { return Match(.off, "\(front!.name) is excluded") }
        let active = profiles.first { $0.id == (pinned ?? app) } ?? profiles[0]
        if active.excluded { return Match(.off, "Pinned profile is excluded") }
        let local = active.bindings[trigger]
        let action = local ?? profiles[0].bindings[trigger] ?? .off
        let origin = local == nil ? "Inherited from Default" :
            (pinned == nil ? "\(active.name) rule" : "Pinned to \(active.name)")
        return Match(action, origin, active.tools)
    }

    package var error: String? {
        guard version == 1, profiles.first?.id == "*", profiles.count <= 100,
              Set(profiles.map(\.id)).count == profiles.count, !profiles[0].excluded,
              Trigger.allCases.allSatisfy({ profiles[0].bindings[$0] != nil }) else {
            return "Check the format, default rules and duplicate profiles."
        }
        guard (0.06...0.20).contains(width), (0...1).contains(start), (0...1).contains(end),
              end - start >= 0.149, (0.5...2).contains(sensitivity) else { return "Choose a valid zone at least 15% tall." }
        if excludeCorners == true && min(1-width,end) <= max(start,width) {
            return "The excluded corners cover this side zone. Extend the selected segment."
        }
        guard ["system","light","dark"].contains(hudStyle ?? "system"),
              ["light","standard","strong"].contains(hapticStyle ?? "standard") else { return "Unknown feedback style." }
        for p in profiles {
            for (edge,tune) in p.tuning ?? [:] {
                if tune.centerTurn && (edge != .bottom || !tune.usesTurn || tune.key != nil || tune.fresh || tune.holdMS != nil) {
                    return "Center turn is available only at the bottom without a modifier."
                }
                if let delay = tune.holdMS, !edge.vertical || ![150,300,500].contains(delay) || tune.key != nil || tune.fresh || tune.usesTurn {
                    return "Hold requires a side edge and no key."
                }
            }
            guard p.tuning?.values.allSatisfy({ (0.5...2).contains($0.gain) }) ?? true else { return "Invalid sensitivity." }
            if let tuning = p.tuning {
                for (edge, setting) in tuning where setting.usesTurn {
                    if setting.centerTurn { continue }
                    if edge.vertical {
                        guard setting.key == nil, !setting.fresh else { return "Use a side turn without a modifier." }
                    } else if (edge != .top && edge != .bottom) || setting.key == nil || !setting.fresh {
                        return "Top and bottom turns require a fresh modifier."
                    }
                }
            }
            guard !p.name.isEmpty, p.name.count <= 80, p.id == "*" || (Tool(p.name,p.id).valid && !p.id.contains(":")),
                (2...5).contains(p.tools.count), Set(p.tools.map(\.target)).count == p.tools.count,
                p.tools.allSatisfy(\.valid), p.bindings.allSatisfy({ $0.key.choices.contains($0.value) })
            else { return "Check \(p.name). Choose 2–5 different apps, HTTPS sites or Apple Shortcuts and valid actions." }
        }
        return nil
    }
}

package struct Storage {
    package let file: URL
    package var backup: URL { file.appendingPathExtension("previous") }
    package init(_ file: URL) { self.file = file }
    package static func load(_ file: URL) throws -> Config {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        guard data.count <= 1_000_000 else { throw CocoaError(.fileReadTooLarge) }
        let value = try JSONDecoder().decode(Config.self, from: data)
        if let issue = value.error { throw NSError(domain:"FLOW",code:1,userInfo:[NSLocalizedDescriptionKey:issue]) }
        return value
    }
    package func save(_ value: Config, previous: Config) throws {
        guard value.error == nil, previous.error == nil else { throw CocoaError(.fileWriteUnknown) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        let data = try encoder.encode(value)
        guard data.count <= 1_000_000 else { throw CocoaError(.fileWriteOutOfSpace) }
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try encoder.encode(previous).write(to:backup, options:.atomic)
        try data.write(to:file,options:.atomic)
    }
}
