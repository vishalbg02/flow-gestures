import Foundation

package enum Trigger: String, CaseIterable, Codable, Identifiable {
    case right = "Right edge", left = "Left edge", top = "Top edge"
    case bottom = "Bottom edge", corner = "Top-right double tap", media = "Bottom double tap"
    case shortcut = "Quick Tools"
    case topLeft = "Top-left double tap", bottomLeft = "Bottom-left double tap", bottomRight = "Bottom-right double tap"
    case topMiddle = "Top double tap", leftMiddle = "Left double tap", rightMiddle = "Right double tap", center = "Center double tap"
    package static let corners: [Trigger] = [.corner,.topLeft,.bottomLeft,.bottomRight]
    /// Files saved before 0.18 have no rule for these. They stay off.
    package static let optional: Set<Trigger> = [.topLeft,.bottomLeft,.bottomRight,.topMiddle,.leftMiddle,.rightMiddle,.center]
    /// Taps with a place of their own. The others share an edge with a slide.
    package static let spots: [Trigger] = corners + [.center]
    package static let middles: [Trigger] = [.topMiddle,.leftMiddle,.rightMiddle]
    package var isSpot: Bool { Self.spots.contains(self) }
    /// Ordinary taps land here all the time, so these always need a held key.
    package var needsKey: Bool { self == .center || Self.middles.contains(self) }
    /// The edge whose slide starts in the same place.
    package var tapEdge: Trigger? {
        switch self { case .media: .bottom; case .topMiddle: .top; case .leftMiddle: .left; case .rightMiddle: .right; default: nil }
    }
    package var middleTap: Trigger? {
        switch self { case .bottom: .media; case .top: .topMiddle; case .left: .leftMiddle; case .right: .rightMiddle; default: nil }
    }
    package var isCorner: Bool { Self.corners.contains(self) }
    package var onRight: Bool { self == .corner || self == .bottomRight || self == .rightMiddle }
    package var onTop: Bool { self == .corner || self == .topLeft || self == .topMiddle }
    package var id: String { rawValue }
    package var vertical: Bool { self == .left || self == .right }
    package var doubleTap: Bool { isSpot || tapEdge != nil }
    package var choices: [Action] {
        if self == .shortcut { return [.tools, .off] }
        if doubleTap { return [.mute, .mic, .play, .next, .previous, .tools, .overview, .windows, .reveal, .launcher, .fullScreen, .minimize,
                                 .copy, .paste, .undo, .redo, .newTab, .closeTab, .reopenTab,
                                 .spotlight, .screenshot, .awake, .displayOff, .lock, .keys, .shortcut, .off] }
        return [.volume, .brightness, .keylight, .micLevel, .warmth, .tracks, .seek, .tools, .apps, .desktops, .window, .zoom,
                .tabs, .history, .keys, .shortcut, .off]
    }
}

package enum Action: String, Codable {
    case zoom = "Zoom", volume = "Volume", brightness = "Brightness", mute = "Mute"
    case tracks = "Previous / next", play = "Play / pause", tools = "Quick Tools", off = "Disabled"
    case mic = "Mute microphone", keylight = "Keyboard brightness", seek = "Skip 15 seconds", apps = "Switch app"
    case desktops = "Switch desktop", window = "Arrange window", keys = "Press keys", shortcut = "Apple Shortcut"
    case overview = "Mission Control", windows = "App windows", reveal = "Show desktop"
    case screenshot = "Screenshot", lock = "Lock screen"
    case next = "Next track", previous = "Previous track"
    case launcher = "Open Apps", fullScreen = "Full screen", minimize = "Minimize window"
    case copy = "Copy", paste = "Paste", undo = "Undo"
    case newTab = "New tab", closeTab = "Close tab", reopenTab = "Reopen closed tab"
    case spotlight = "Spotlight", awake = "Keep awake", displayOff = "Turn display off"
    case micLevel = "Microphone level", warmth = "Screen warmth"
    case tabs = "Switch tab", history = "Undo / redo", redo = "Redo"

    // Saved files keep the first name of a renamed action, so older ones still load.
    private static let saved: [Action:String] = [.keylight:"Keyboard light"]
    package init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer(), name = try box.decode(String.self)
        guard let action = Self.saved.first(where:{ $0.value == name })?.key ?? Action(rawValue:name) else {
            throw DecodingError.dataCorruptedError(in:box,debugDescription:"Unknown action.")
        }
        self = action
    }
    package func encode(to encoder: Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(Self.saved[self] ?? rawValue)
    }
    package var icon: String {
        switch self {
        case .zoom: "plus.magnifyingglass"
        case .volume: "speaker.wave.2.fill"
        case .brightness: "sun.max.fill"
        case .mute: "speaker.slash.fill"
        case .tracks: "forward.end.fill"
        case .play: "playpause.fill"
        case .tools: "square.grid.2x2.fill"
        case .mic: "mic.slash.fill"
        case .keylight: "light.max"
        case .seek: "goforward.15"
        case .apps: "rectangle.on.rectangle"
        case .desktops: "rectangle.split.3x1"
        case .window: "rectangle.lefthalf.filled"
        case .keys: "command"
        case .shortcut: "sparkles.rectangle.stack"
        case .overview: "rectangle.3.group"
        case .windows: "macwindow.on.rectangle"
        case .reveal: "menubar.dock.rectangle"
        case .screenshot: "camera.viewfinder"
        case .lock: "lock.fill"
        case .next: "forward.end.fill"
        case .previous: "backward.end.fill"
        case .launcher: "square.grid.3x3.fill"
        case .fullScreen: "arrow.up.left.and.arrow.down.right"
        case .minimize: "arrow.down.right.and.arrow.up.left"
        case .copy: "doc.on.doc"
        case .paste: "doc.on.clipboard"
        case .undo: "arrow.uturn.backward"
        case .newTab: "plus.square"
        case .closeTab: "xmark.square"
        case .reopenTab: "arrow.counterclockwise"
        case .spotlight: "magnifyingglass"
        case .awake: "cup.and.saucer.fill"
        case .displayOff: "display"
        case .micLevel: "mic.fill"
        case .warmth: "sunset.fill"
        case .tabs: "rectangle.stack"
        case .history: "arrow.uturn.backward.circle"
        case .redo: "arrow.uturn.forward"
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
    package var details: [Trigger: ActionDetail]?
    package init(_ id: String, _ name: String, _ tools: [Tool], _ bindings: [Trigger: Action] = [:]) {
        self.id = id; self.name = name; self.tools = tools; self.bindings = bindings
    }
}

package struct Match: Equatable {
    package let action: Action
    package let reason: String
    package let tools: [Tool]
    package let detail: ActionDetail?
    init(_ action: Action, _ reason: String, _ tools: [Tool] = [], detail: ActionDetail? = nil) {
        self.detail = detail?.used(by:action)
        self.action = action; self.reason = reason; self.tools = action == .tools ? tools : []
    }
}

extension Match {
    /// One shortcut waiting for its first approval from a gesture.
    package static func review(_ name: String) -> Match? {
        Tool.shortcut(name).map { Match(.tools,"First run",[$0]) }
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
    // Only present while Easy mode is on.
    package var easy: EasyMode?
    // Earlier profiles have no timing setting. Only an explicit on-lift
    // selection should defer volume and brightness changes.
    package var applyOnLift: Bool?
    package var hudStyle: String?
    package var hapticStyle: String?
    package static let defaultHapticStyle = "strong"
    package var effectiveHapticStyle: String { hapticStyle ?? Self.defaultHapticStyle }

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
        // The detail always comes from the profile that chose the action.
        let owner = local == nil ? profiles[0] : active
        return Match(action, origin, active.tools, detail:owner.details?[trigger])
    }

    package var error: String? {
        guard version == 1, profiles.first?.id == "*", profiles.count <= 100,
              Set(profiles.map(\.id)).count == profiles.count, !profiles[0].excluded,
              Trigger.allCases.allSatisfy({ Trigger.optional.contains($0) || profiles[0].bindings[$0] != nil }) else {
            return "Check the format, default rules and duplicate profiles."
        }
        guard (0.06...0.20).contains(width), (0...1).contains(start), (0...1).contains(end),
              end - start >= 0.149, (0.5...2).contains(sensitivity) else { return "Choose a valid zone at least 15% tall." }
        if excludeCorners == true && min(1-width,end) <= max(start,width) {
            return "The excluded corners cover this side zone. Extend the selected segment."
        }
        guard ["system","light","dark"].contains(hudStyle ?? "system"),
              ["light","standard","strong"].contains(effectiveHapticStyle) else { return "Unknown feedback style." }
        for p in profiles {
            for (edge,tune) in p.tuning ?? [:] {
                if tune.centerTurn && (edge != .bottom || !tune.usesTurn || tune.key != nil || tune.fresh || tune.holdMS != nil) {
                    return "Center turn is available only at the bottom without a modifier."
                }
                if tune.isEasy && (!Studio.edges.contains(edge) || tune.usesTurn || tune.key != nil || tune.fresh ||
                                   tune.holdMS != nil || (edge != .bottom && tune.bottomTapKey != nil)) {
                    return "Easy slides work on the four edges without a key or turn."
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
                    } else if (edge != .top && edge != .bottom) || setting.key == nil {
                        return "Choose a modifier for top and bottom turns."
                    }
                }
            }
            guard p.details?.allSatisfy({ $0.key != .shortcut && $0.value.valid }) ?? true else {
                return "Check the keys and Apple Shortcuts chosen for \(p.name)."
            }
            guard !p.name.isEmpty, p.name.count <= 80, p.id == "*" || (Tool(p.name,p.id).valid && !p.id.contains(":")),
                (2...5).contains(p.tools.count), Set(p.tools.map(\.target)).count == p.tools.count,
                p.tools.allSatisfy(\.valid), p.bindings.allSatisfy({ $0.key.choices.contains($0.value) })
            else { return "Check \(p.name). Choose 2–5 different apps, HTTPS sites or Apple Shortcuts and valid actions." }
        }
        // Check the way back too, so Easy mode can always be turned off.
        if let easy {
            guard easy.valid else { return "Check the movements saved by Easy mode." }
            return settingEasy(false).error
        }
        return nil
    }
}

package struct Storage {
    package let file: URL
    package var backup: URL { file.appendingPathExtension("previous") }
    package init(_ file: URL) { self.file = file }
    private static let limit = 1_000_000

    /// Inspect the entry itself before opening. A pipe would block the UI and
    /// a link could redirect profile imports or the last working settings.
    private static func exists(_ url:URL) throws -> Bool {
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath:url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw CocoaError(.fileReadInvalidFileName)
            }
            return true
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return false
        }
    }

    package static func load(_ file: URL) throws -> Config {
        guard try exists(file) else { throw CocoaError(.fileReadNoSuchFile) }
        let handle = try FileHandle(forReadingFrom:file)
        defer { try? handle.close() }
        let data = try handle.read(upToCount:limit+1) ?? Data()
        guard data.count <= limit else { throw CocoaError(.fileReadTooLarge) }
        let value = try JSONDecoder().decode(Config.self, from: data)
        if let issue = value.error { throw NSError(domain:"FLOW",code:1,userInfo:[NSLocalizedDescriptionKey:issue]) }
        return value
    }
    package func save(_ value: Config, previous: Config) throws {
        try save(value,previous:previous,install:{ try $0.write(to:file,options:.atomic) })
    }

    func save(_ value:Config, previous:Config, install:(Data) throws -> Void) throws {
        guard value.error == nil, previous.error == nil else { throw CocoaError(.fileWriteUnknown) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        let data = try encoder.encode(value)
        let undo = try encoder.encode(previous)
        guard data.count <= Self.limit, undo.count <= Self.limit else { throw CocoaError(.fileWriteOutOfSpace) }
        let manager = FileManager.default
        let folder = file.deletingLastPathComponent()
        try manager.createDirectory(at:folder,withIntermediateDirectories:true)
        _ = try Self.exists(file)
        let hadBackup = try Self.exists(backup)
        // Keep the previous undo file alive until the primary write succeeds.
        // Same-directory rename can roll back even after a disk-full error.
        let held = folder.appendingPathComponent(".undo-" + UUID().uuidString)
        if hadBackup { try manager.linkItem(at:backup,to:held) }
        var release = hadBackup
        defer { if release { try? manager.removeItem(at:held) } }
        try undo.write(to:backup,options:.atomic)
        do {
            try install(data)
        } catch {
            if hadBackup {
                release = false
                guard rename(held.path,backup.path) == 0 else {
                    throw NSError(domain:"FLOW",code:5,userInfo:[NSLocalizedDescriptionKey:
                        "Settings weren’t saved. The earlier backup remains in " + held.lastPathComponent + "."])
                }
            } else {
                try manager.removeItem(at:backup)
            }
            throw error
        }
    }
}
