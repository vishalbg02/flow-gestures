import Foundation

/// One key press, stored as a physical key and its modifiers. There is no
/// stored label: an imported file must not be able to misname what it presses.
package struct KeyStroke: Codable, Equatable {
    package let code: UInt16
    package let modifiers: [Key]
    package init(_ code: UInt16, _ modifiers: [Key] = []) {
        self.code = code
        self.modifiers = Key.allCases.filter(modifiers.contains)
    }
    /// The app supplies names for the current keyboard layout.
    package static var layoutName: (UInt16) -> String? = { _ in nil }
    private static let named: [UInt16:String] = [
        36:"Return",48:"Tab",49:"Space",51:"Delete",53:"Escape",117:"Forward Delete",115:"Home",119:"End",
        116:"Page Up",121:"Page Down",123:"←",124:"→",125:"↓",126:"↑",
        122:"F1",120:"F2",99:"F3",118:"F4",96:"F5",97:"F6",98:"F7",100:"F8",101:"F9",109:"F10",103:"F11",111:"F12",
        105:"F13",107:"F14",113:"F15",106:"F16",64:"F17",79:"F18",80:"F19",90:"F20",
        69:"Keypad +",78:"Keypad −",67:"Keypad ×",75:"Keypad ÷",65:"Keypad .",76:"Keypad Enter",81:"Keypad =",71:"Clear",
        82:"Keypad 0",83:"Keypad 1",84:"Keypad 2",85:"Keypad 3",86:"Keypad 4",87:"Keypad 5",88:"Keypad 6",89:"Keypad 7",
        91:"Keypad 8",92:"Keypad 9"
    ]
    /// macOS sets the Fn flag for these keys even when nobody holds Fn.
    package static let functionKeys: Set<UInt16> = [
        122,120,99,118,96,97,98,100,101,109,103,111,105,107,113,106,64,79,80,90,
        114,115,116,117,119,121,123,124,125,126
    ]
    package var key: String { Self.named[code] ?? Self.layoutName(code) ?? "Key \(code)" }
    private static let order: [(Key,String)] = [(.fn,"fn"),(.control,"⌃"),(.option,"⌥"),(.shift,"⇧"),(.command,"⌘")]
    package var keycaps: [String] { Self.order.filter { modifiers.contains($0.0) }.map(\.1) + [key] }
    package var caption: String { keycaps.map { $0 == "fn" ? "fn " : $0 }.joined() }
    package var spoken: String {
        let arrows = ["←":"Left Arrow","→":"Right Arrow","↑":"Up Arrow","↓":"Down Arrow"]
        return (Self.order.map(\.0).filter(modifiers.contains).map(\.rawValue) + [arrows[key] ?? key]).joined(separator:" ")
    }
    /// Modifier keys alone, Caps Lock and codes outside a keyboard are refused.
    package var valid: Bool {
        code <= 126 && !(54...63).contains(code) && Set(modifiers).count == modifiers.count
    }
}

/// Settings for actions that need more than their name. They always belong to
/// the same profile and gesture as the action itself.
package struct ActionDetail: Codable, Equatable {
    /// Up or right, and the only key for a double tap.
    package var forward: KeyStroke?
    /// Down or left. Without it, both directions press the same key.
    package var backward: KeyStroke?
    /// The exact name of an Apple Shortcut.
    package var shortcut: String?
    package init(forward: KeyStroke? = nil, backward: KeyStroke? = nil, shortcut: String? = nil) {
        self.forward = forward; self.backward = backward; self.shortcut = shortcut
    }
    /// Keys and a shortcut together would let a file show one and run the other.
    package var valid: Bool {
        (shortcut == nil || forward == nil) && [forward,backward].allSatisfy { $0?.valid ?? true } && (backward == nil || forward != nil) &&
            (shortcut.map { Tool.shortcut($0) != nil } ?? true)
    }
    package var caption: String? {
        if let shortcut { return shortcut }
        guard let forward else { return nil }
        return backward.map { forward.caption + " / " + $0.caption } ?? forward.caption
    }
    /// Only the part this action uses, or nothing when it isn't set up yet.
    package func used(by action: Action) -> ActionDetail? {
        switch action {
        case .keys: forward == nil ? nil : ActionDetail(forward:forward,backward:backward)
        case .shortcut: shortcut.map { ActionDetail(shortcut:$0) }
        default: nil
        }
    }
}

extension Match {
    /// The action with the keys or Apple Shortcut it runs.
    package var title: String {
        guard action.needsDetail else { return action.rawValue }
        return action.rawValue + " · " + (detail?.caption ?? "Not set up")
    }
}

/// The same order and sections in every menu that offers actions.
package struct ActionGroup: Identifiable {
    package let title: String
    package let actions: [Action]
    package var id: String { title }
}
extension Trigger {
    package var groups: [ActionGroup] {
        let all: [(String,[Action])] = [
            ("Levels",[.volume,.mute,.brightness,.keylight,.mic,.micLevel,.warmth]),
            ("Media",[.tracks,.seek,.play,.next,.previous]),
            ("Apps & windows",[.tools,.apps,.desktops,.window,.zoom,.overview,.windows,.reveal,.launcher,.fullScreen,.minimize]),
            ("Editing & tabs",[.copy,.paste,.undo,.redo,.history,.tabs,.newTab,.closeTab,.reopenTab]),
            ("Mac",[.spotlight,.screenshot,.awake,.displayOff,.lock]),
            ("Custom",[.keys,.shortcut]),
            ("Off",[.off])
        ]
        return all.compactMap { title,actions in
            let offered = actions.filter(choices.contains)
            return offered.isEmpty ? nil : ActionGroup(title:title,actions:offered)
        }
    }
}

package enum WindowMove: Equatable {
    case left, right, fill, restore
    package var title: String {
        switch self {
        case .left: "Window on left half"
        case .right: "Window on right half"
        case .fill: "Window fills screen"
        case .restore: "Window restored"
        }
    }
}

extension Action {
    /// Fits on the small trackpad illustrations.
    package var shortName: String {
        switch self {
        case .tracks: "Tracks"
        case .tools: "Tools"
        case .mic: "Microphone"
        case .keylight: "Keyboard"
        case .micLevel: "Mic level"
        case .warmth: "Warmth"
        case .tabs: "Tabs"
        case .seek: "Skip 15 s"
        case .apps: "Apps"
        case .desktops: "Desktops"
        case .window: "Window"
        case .keys: "Keys"
        case .shortcut: "Shortcut"
        case .overview: "Overview"
        case .reveal: "Desktop"
        case .next: "Next"
        case .previous: "Previous"
        case .launcher: "Apps"
        case .minimize: "Minimize"
        case .reopenTab: "Reopen tab"
        case .displayOff: "Display off"
        default: rawValue
        }
    }
    /// These follow the finger. Every other action happens once, on lift.
    package var isLevel: Bool { [.volume,.brightness].contains(self) || isDial }
    /// Levels other than sound and the display. Each has its own device to read.
    package var isDial: Bool { [.keylight,.micLevel,.warmth].contains(self) }
    /// Pressing keys and moving windows needs Accessibility access.
    package var needsAccess: Bool { [.zoom,.tabs,.history,.keys,.desktops,.window,.lock,.spotlight].contains(self) || pressesKeys }
    /// Standard shortcuts of the app in front, by the letter on its key.
    package var letter: (key: String, modifiers: [Key])? {
        switch self {
        case .copy: ("C",[.command])
        case .paste: ("V",[.command])
        case .undo: ("Z",[.command])
        case .redo: ("Z",[.shift,.command])
        case .newTab: ("T",[.command])
        case .closeTab: ("W",[.command])
        case .reopenTab: ("T",[.shift,.command])
        case .minimize: ("M",[.command])
        case .fullScreen: ("F",[.control,.command])
        default: nil
        }
    }
    package var pressesKeys: Bool { letter != nil }
    package var needsDetail: Bool { self == .keys || self == .shortcut }
    package var summary: String {
        switch self {
        case .volume: "change volume"
        case .mute: "toggle mute"
        case .mic: "mute the microphone"
        case .brightness: "adjust brightness"
        case .keylight: "adjust the keyboard brightness"
        case .micLevel: "change the microphone level"
        case .warmth: "make the screen warmer or cooler"
        case .tabs: "switch tabs"
        case .history: "undo and redo"
        case .tracks, .play, .seek, .next, .previous: "control playback"
        case .zoom: "zoom in and out"
        case .apps: "switch apps"
        case .desktops: "switch desktops"
        case .window: "arrange windows"
        case .keys: "press keys you chose"
        case .shortcut: "run Apple Shortcuts"
        case .tools: "show Quick Tools"
        case .overview, .windows, .reveal: "show your windows or desktop"
        case .screenshot: "take screenshots"
        case .lock: "lock the screen"
        case .launcher: "open your apps"
        case .fullScreen, .minimize: "resize windows"
        case .copy, .paste, .undo, .redo: "copy, paste and undo"
        case .newTab, .closeTab, .reopenTab: "open and close tabs"
        case .spotlight: "open Spotlight"
        case .awake: "keep your Mac awake"
        case .displayOff: "turn the display off"
        case .off: ""
        }
    }
}

extension LiveEffect {
    package static let zoomIn = KeyStroke(69,[.command]), zoomOut = KeyStroke(78,[.command])
    package static let nextTab = KeyStroke(48,[.control]), previousTab = KeyStroke(48,[.control,.shift])
    package var title: String {
        switch self {
        case .volume(let d): d > 0 ? "Volume increases" : "Volume decreases"
        case .brightness(let d): d > 0 ? "Brightness increases" : "Brightness decreases"
        case .dial(.warmth,let d): d > 0 ? "Screen gets warmer" : "Screen gets cooler"
        case .dial(let action,let d): action.rawValue + (d > 0 ? " increases" : " decreases")
        case .mute: "Mute toggles"
        case .microphone: "Microphone mute toggles"
        case .system(let action): action.rawValue
        case .media(let command): command.title
        case .tools: "Quick Tools appears"
        case .keys(let stroke):
            stroke == Self.zoomIn ? "Zoom in" : stroke == Self.zoomOut ? "Zoom out" :
                stroke == Self.nextTab ? "Next tab" : stroke == Self.previousTab ? "Previous tab" : "Press " + stroke.caption
        case .app(let forward): forward ? "Next app" : "Previous app"
        case .desktop(let right): right ? "Desktop to the right" : "Desktop to the left"
        case .window(let move): move.title
        case .shortcut(let name): "Run “\(name)”"
        }
    }
}

extension Config {
    /// A gesture in any profile presses keys, moves windows or locks the Mac.
    package var needsAccess: Bool { profiles.contains { $0.bindings.values.contains(where:\.needsAccess) } }

    /// Set or clear the detail for one gesture in one profile.
    package mutating func setDetail(_ detail: ActionDetail?, for trigger: Trigger, app: String) {
        guard let index = profiles.firstIndex(where:{ $0.id == app }) else { return }
        var all = profiles[index].details ?? [:]
        all[trigger] = detail
        profiles[index].details = all.isEmpty ? nil : all
    }

    /// Choose an action, or nil to follow Default. Keys and shortcuts chosen for
    /// another action never stay behind. Making an inherited action local keeps
    /// what it runs, so the gesture doesn't change until the user edits it.
    package mutating func assign(_ action: Action?, to trigger: Trigger, app: String) {
        guard let index = profiles.firstIndex(where:{ $0.id == app }) else { return }
        guard let action else {
            guard index > 0 else { return }
            profiles[index].bindings[trigger] = nil
            setDetail(nil,for:trigger,app:app)
            return
        }
        guard trigger.choices.contains(action) else { return }
        let owner = profiles[index].bindings[trigger] == nil ? profiles[0] : profiles[index]
        let kept = owner.bindings[trigger] == action ? owner.details?[trigger]?.used(by:action) : nil
        profiles[index].bindings[trigger] = action
        setDetail(kept,for:trigger,app:app)
    }
}
