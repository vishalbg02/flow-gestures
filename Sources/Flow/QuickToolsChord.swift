import AppKit
import Carbon

/// Device-local. A preset, imported profile or shared workflow cannot supply a
/// new system shortcut. The legend is the key cap at the time of recording.
struct QuickToolsChord: Equatable, Codable {
    let keyCode:UInt16
    let legend:String
    let mask:UInt
    static let standard = Self(keyCode:49,legend:"Space",mask:NSEvent.ModifierFlags([.control,.option]).rawValue)
    private static let supported:NSEvent.ModifierFlags = [.control,.option,.shift,.command]
    var flags:NSEvent.ModifierFlags { .init(rawValue:mask) }
    private var modifiers:[(String,String)] {
        let choices:[(NSEvent.ModifierFlags,String,String)] = [
            (.control,"⌃","Control"),(.option,"⌥","Option"),(.shift,"⇧","Shift"),(.command,"⌘","Command")
        ]
        return choices.filter { flags.contains($0.0) }.map { ($0.1,$0.2) }
    }
    var keycaps:[String] { modifiers.map { $0.0 } + [legend] }
    var label:String { keycaps.joined() }
    var spoken:String { (modifiers.map { $0.1 } + [legend]).joined(separator:" ") }
    var carbonModifiers:UInt32 {
        var value = 0
        if flags.contains(.command) { value |= cmdKey }
        if flags.contains(.shift) { value |= shiftKey }
        if flags.contains(.control) { value |= controlKey }
        if flags.contains(.option) { value |= optionKey }
        return UInt32(value)
    }

    /// Limit shortcuts to the main typing area. No escape, navigation,
    /// media or unmodified typing keys. The OS arbitrates other conflicts.
    var problem:String? {
        guard flags.subtracting(Self.supported).isEmpty, modifiers.count >= 2,
              flags.contains(.command) || flags.contains(.control) else {
            return "Use at least two modifiers, including Control or Command."
        }
        if keyCode == 49 {
            guard legend == "Space" else { return "Record the shortcut again." }
            if flags.contains(.command) {
                return "macOS uses Command with Space for Spotlight, emoji and input switching. Choose another key."
            }
            return nil
        }
        guard (0...35).contains(keyCode) || [37,38,40,45,46].contains(keyCode),
              legend.unicodeScalars.count == 1, legend.unicodeScalars.allSatisfy(CharacterSet.alphanumerics.contains)
        else { return "Use a letter, a number or Space on the main keyboard." }
        if flags.contains(.command) {
            let reserved: Set<String>
            switch flags {
            case [.command,.control]: reserved = ["S","F","Q","D"]
            case [.command,.shift]: reserved = ["3","4","5","6","Q","Z","N","G","T","W","P","S"]
            case [.command,.option]: reserved = ["D","H","W","M","V","I","L"]
            default: reserved = ["Q"]
            }
            if reserved.contains(legend.uppercased()) || (flags == [.command,.control] && keyCode == 1) {
                return "This shortcut overlaps a common Mac command. Choose another combination."
            }
        }
        return nil
    }
    static func recorded(code:UInt16,flags:NSEvent.ModifierFlags,characters:String?) -> Self {
        var modifiers = flags.intersection(.deviceIndependentFlagsMask)
        modifiers.remove(.capsLock)
        let key = code == 49 ? "Space" : (characters ?? "").uppercased()
        return Self(keyCode:code,legend:key,mask:modifiers.rawValue)
    }
    static let storageKey = "quickTools.localChord.v1"
    static func load(_ defaults:UserDefaults?) -> Self {
        guard let data = defaults?.data(forKey:storageKey),
              let value = try? JSONDecoder().decode(Self.self,from:data),
              value.problem == nil else { return .standard }
        return value
    }
    func persist(_ defaults:UserDefaults?) {
        guard problem == nil else { return }
        if self == .standard { defaults?.removeObject(forKey:Self.storageKey) }
        else if let data = try? JSONEncoder().encode(self) { defaults?.set(data,forKey:Self.storageKey) }
    }
}
