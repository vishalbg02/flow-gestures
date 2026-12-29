import AppKit
import IOKit.pwr_mgt
import Carbon
import CoreAudio
import FlowCore

/// Everything a gesture can do outside sound, brightness and media. Tests
/// replace these closures, so no test can press a key or move a window.
@MainActor struct CommandDriver {
    var trusted: () -> Bool = { SystemAccess.trusted() }
    var press: (KeyStroke) -> Bool = SystemCommands.press
    var microphone: () -> String = SystemCommands.toggleMicrophone
    var app: (Bool) -> String? = SystemCommands.switchApp
    var desktop: (Bool) -> String? = SystemCommands.switchDesktop
    var window: (WindowMove) -> String = { SystemCommands.windows.move($0) }
    /// Returns what went wrong, or nil.
    var system: (Action) -> String? = SystemCommands.run
    var shortcut: (String, @escaping @MainActor (Bool) -> Void) -> Bool = SystemCommands.runShortcut
    var shortcutNames: () async -> [String] = SystemCommands.shortcutNames
    static let accessNote = "Allow FLOW in System Settings › " + AccessPane.current.name
}

@MainActor enum SystemCommands {
    static let windows = WindowSnap()

    // MARK: Keys

    /// Post explicit flags from a private source. The Option key that is still
    /// held for a top or bottom gesture must not join the pressed shortcut.
    static func press(_ stroke: KeyStroke) -> Bool {
        guard stroke.valid else { return false }
        var flags = CGEventFlags()
        for key in stroke.modifiers {
            switch key {
            case .option: flags.insert(.maskAlternate)
            case .shift: flags.insert(.maskShift)
            case .control: flags.insert(.maskControl)
            case .command: flags.insert(.maskCommand)
            case .fn: flags.insert(.maskSecondaryFn)
            }
        }
        return post(stroke.code,flags)
    }

    private static func post(_ code: UInt16, _ requested: CGEventFlags) -> Bool {
        guard SystemAccess.trusted(), let source = CGEventSource(stateID:.privateState),
              let down = CGEvent(keyboardEventSource:source,virtualKey:code,keyDown:true),
              let up = CGEvent(keyboardEventSource:source,virtualKey:code,keyDown:false) else { return false }
        var flags = requested
        // Hardware function and arrow keys always carry these flags.
        if KeyStroke.functionKeys.contains(code) { flags.insert(.maskSecondaryFn) }
        if (123...126).contains(code) || (65...92).contains(code) && !KeyStroke.functionKeys.contains(code) {
            flags.insert(.maskNumericPad)
        }
        down.flags = flags; up.flags = flags
        down.post(tap:.cghidEventTap); up.post(tap:.cghidEventTap)
        return true
    }

    /// Name a physical key in the user's current keyboard layout.
    static func layoutName(_ code: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source,kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0
        var text = [UniChar](repeating:0,count:4)
        let status = data.withUnsafeBytes { bytes -> OSStatus in
            guard let layout = bytes.bindMemory(to:UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(layout,code,UInt16(kUCKeyActionDisplay),0,UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysBit),&dead,text.count,&length,&text)
        }
        guard status == noErr, length > 0 else { return nil }
        let name = String(utf16CodeUnits:text,count:length).uppercased()
        return name.rangeOfCharacter(from:.controlCharacters.union(.whitespacesAndNewlines)) == nil ? name : nil
    }

    // MARK: Mac

    /// Mission Control and Screenshot are ordinary Apple apps that need no
    /// permission. The lock screen has no public call, so press its shortcut.
    static func run(_ action: Action) -> String? {
        if action == .lock { return press(KeyStroke(keyCode("Q"),[.control,.command])) ? nil : CommandDriver.accessNote }
        if let (key,modifiers) = action.letter { return press(KeyStroke(keyCode(key),modifiers)) ? nil : CommandDriver.accessNote }
        if action == .spotlight { return openSpotlight() }
        if action == .awake { return StayAwake.shared.toggle() }
        let folder = "/System/Applications/"
        let (path,arguments): (String,[String]) = switch action {
        case .windows: (folder + "Mission Control.app",["2"])
        case .reveal: (folder + "Mission Control.app",["1"])
        case .screenshot: (folder + "Utilities/Screenshot.app",[])
        case .displayOff: ("/usr/bin/pmset",["displaysleepnow"])
        default: (folder + "Mission Control.app",[])
        }
        if action == .launcher {
            // Named Launchpad before macOS 26.
            guard let app = ["Apps.app","Launchpad.app"].map({ URL(fileURLWithPath:folder + $0) })
                .first(where:{ FileManager.default.fileExists(atPath:$0.path) }) else { return "Your apps can’t be opened on this Mac" }
            NSWorkspace.shared.openApplication(at:app,configuration:NSWorkspace.OpenConfiguration())
            return nil
        }
        guard let program = path.hasPrefix("/usr/") ? URL(fileURLWithPath:path):Bundle(path:path)?.executableURL else { return "\(action.rawValue) is unavailable on this Mac" }
        let process = Process()
        process.executableURL = program; process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return "Couldn’t open \(action.rawValue)" }
        return nil
    }

    private static let letters: [String:UInt16] = ["Q":12,"C":8,"V":9,"Z":6,"T":17,"W":13,"M":46,"F":3]
    /// Shortcuts follow the letter, which sits elsewhere on AZERTY or Dvorak.
    static func keyCode(_ letter: String, name: @MainActor (UInt16) -> String? = { SystemCommands.layoutName($0) }) -> UInt16 {
        let usual = letters[letter] ?? 0
        if name(usual) == letter { return usual }
        return (0...50).first { name($0) == letter } ?? usual
    }

    /// Spotlight has no public call either. Use its own shortcut.
    private static func openSpotlight() -> String? {
        let settings = UserDefaults(suiteName:"com.apple.symbolichotkeys")?.dictionary(forKey:"AppleSymbolicHotKeys")
        guard let key = DesktopKey(entry:settings?["64"],code:49,flags:.maskCommand) else {
            return "Turn on Spotlight’s shortcut in Keyboard settings"
        }
        return post(key.code,CGEventFlags(rawValue:key.flags)) ? nil : CommandDriver.accessNote
    }

    // MARK: Desktops

    /// macOS has no public call for this. Use the shortcut from System Settings,
    /// including a changed or disabled one, instead of assuming Control + Arrow.
    struct DesktopKey: Equatable {
        let code: UInt16
        let flags: UInt64
        init?(right: Bool, settings: [String:Any]?) {
            self.init(entry:settings?[right ? "81" : "79"],code:right ? 124 : 123,flags:.maskControl)
        }
        init?(entry raw: Any?, code standard: UInt16, flags usual: CGEventFlags) {
            let entry = raw as? [String:Any]
            if let on = entry?["enabled"] as? NSNumber, !on.boolValue { return nil }
            guard let values = (entry?["value"] as? [String:Any])?["parameters"] as? [NSNumber], values.count == 3 else {
                code = standard; flags = usual.rawValue
                return
            }
            guard (0...126).contains(values[1].intValue) else { return nil }
            code = values[1].uint16Value
            flags = values[2].uint64Value
        }
    }
    static func switchDesktop(_ right: Bool) -> String? {
        let settings = UserDefaults(suiteName:"com.apple.symbolichotkeys")?.dictionary(forKey:"AppleSymbolicHotKeys")
        guard let key = DesktopKey(right:right,settings:settings) else {
            return "Turn on Mission Control’s desktop shortcuts in Keyboard settings"
        }
        guard post(key.code,CGEventFlags(rawValue:key.flags)) else { return CommandDriver.accessNote }
        return nil
    }

    // MARK: Apps

    /// Front-to-back window order gives the same neighbours as Command + Tab,
    /// limited to apps with a window on this desktop.
    static func neighbour(_ order: [pid_t], forward: Bool) -> pid_t? {
        var seen = Set<pid_t>()
        let apps = order.filter { seen.insert($0).inserted }
        guard apps.count > 1 else { return nil }
        return forward ? apps[1] : apps[apps.count-1]
    }
    static func switchApp(_ forward: Bool) -> String? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        let order = list.compactMap { item -> pid_t? in
            guard item[kCGWindowLayer as String] as? Int == 0, let pid = item[kCGWindowOwnerPID as String] as? pid_t,
                  NSRunningApplication(processIdentifier:pid)?.activationPolicy == .regular else { return nil }
            return pid
        }
        guard let pid = neighbour(order,forward:forward), let app = NSRunningApplication(processIdentifier:pid),
              let url = app.bundleURL else { return nil }
        // A background app may not activate another one directly.
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        options.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at:url,configuration:options)
        return app.localizedName ?? "App"
    }

    // MARK: Microphone

    static func toggleMicrophone() -> String {
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var key = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultInputDevice,
                                             mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&key,0,nil,&size,&device) == noErr,
              device != kAudioObjectUnknown else { return "No microphone found" }
        var mute = AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyMute,mScope:kAudioDevicePropertyScopeInput,
                                              mElement:kAudioObjectPropertyElementMain)
        var settable = DarwinBoolean(false)
        guard AudioObjectHasProperty(device,&mute),
              AudioObjectIsPropertySettable(device,&mute,&settable) == noErr, settable.boolValue else {
            return "This microphone can’t be muted"
        }
        func read() -> UInt32? {
            var value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(device,&mute,0,nil,&size,&value) == noErr ? value : nil
        }
        guard let before = read() else { return "Microphone unavailable" }
        var next: UInt32 = before == 0 ? 1 : 0
        guard AudioObjectSetPropertyData(device,&mute,0,nil,UInt32(MemoryLayout<UInt32>.size),&next) == noErr,
              let after = read() else { return "Couldn’t change the microphone" }
        // Report what the device says, never what was asked for. Someone may be
        // about to speak on the strength of this message.
        guard after == next else { return "Microphone didn’t change • " + (after == 0 ? "On" : "Muted") }
        return after == 0 ? "Microphone on" : "Microphone muted"
    }

    // MARK: Apple Shortcuts

    private static var running = Set<String>()
    private static let tool = URL(fileURLWithPath:"/usr/bin/shortcuts")

    /// No input is passed. The same shortcut never runs twice at once.
    static func runShortcut(_ name: String, done: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard Tool.shortcut(name) != nil, running.insert(name).inserted else { return false }
        let process = Process()
        process.executableURL = tool
        process.arguments = ["run","--",name]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { finished in
            let ok = finished.terminationReason == .exit && finished.terminationStatus == 0
            Task { @MainActor in running.remove(name); done(ok) }
        }
        do { try process.run() } catch { running.remove(name); return false }
        return true
    }
    nonisolated static func shortcutNames() async -> [String] {
        await Task.detached {
            let process = Process(), output = Pipe()
            process.executableURL = URL(fileURLWithPath:"/usr/bin/shortcuts")
            process.arguments = ["list"]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return [] }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding:data,as:UTF8.self).split(separator:"\n").map(String.init)
                .filter { Tool.shortcut($0) != nil }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }.value
    }
}

/// Accessibility access, replaceable in tests so results never depend on the Mac.
enum SystemAccess {
    nonisolated(unsafe) static var trusted: () -> Bool = { AXIsProcessTrustedWithOptions(options()) }
    /// From macOS 27.3 the plain check also says yes when FLOW may control only
    /// one app. Gestures work in every app, so ask about all of them. The names
    /// are looked up at run time because earlier systems do not have them.
    static func options(prompt: Bool = false) -> CFDictionary {
        func constant(_ name: String) -> CFString? {
            dlsym(UnsafeMutableRawPointer(bitPattern:-2),name).flatMap { $0.assumingMemoryBound(to:CFString?.self).pointee }
        }
        var options: [CFString:Any] = ["AXTrustedCheckOptionPrompt" as CFString:prompt]
        if let key = constant("kAXTrustedCheckOptionTargetBundleIdentifier"), let all = constant("kAXTrustedCheckTargetAllApplications") {
            options[key] = all
        }
        return options as CFDictionary
    }
    static let laterKey = "access.later"
    /// Shows the macOS question. Only the installed app may ask it.
    nonisolated(unsafe) static var request: () -> Bool = {
        AXIsProcessTrustedWithOptions(options(prompt:true))
    }
    /// Without a lasting signature, macOS ties access to one exact build. After
    /// an update the old record still looks on in System Settings but no longer
    /// counts, and switching it cannot repair it. Remove FLOW's own
    /// record so the next request makes a fresh one.
    nonisolated(unsafe) static var clearStale: @Sendable () async -> Void = {
        guard let id = Bundle.main.bundleIdentifier else { return }
        await Task.detached {
            let tool = Process()
            tool.executableURL = URL(fileURLWithPath:"/usr/bin/tccutil")
            tool.arguments = ["reset","Accessibility",id]
            tool.standardOutput = FileHandle.nullDevice; tool.standardError = FileHandle.nullDevice
            guard (try? tool.run()) != nil else { return }
            tool.waitUntilExit()
        }.value
    }
    static let settings = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
}

/// Move the front app's main window. One original position is kept in memory.
@MainActor final class WindowSnap {
    private var original: (window: any PairWindow, frame: CGRect)?
    private let front: @MainActor () throws -> any PairWindow
    private let displays: @MainActor () -> [PairDisplay]
    init(front: @escaping @MainActor () throws -> any PairWindow = WindowSnap.frontWindow,
         displays: @escaping @MainActor () -> [PairDisplay] = WindowPairs.displays) {
        self.front = front
        self.displays = displays
    }
    private static func frontWindow() throws -> any PairWindow {
        guard let app = NSWorkspace.shared.frontmostApplication else { throw PairFailure("No app is in front.") }
        return try SelectedWindow(app)
    }
    static func frame(_ move: WindowMove, in work: CGRect) -> CGRect {
        let half = (work.width/2).rounded(.down)
        switch move {
        case .left: return CGRect(x:work.minX,y:work.minY,width:half,height:work.height)
        case .right: return CGRect(x:work.minX+half,y:work.minY,width:work.width-half,height:work.height)
        case .fill, .restore: return work
        }
    }
    func move(_ move: WindowMove) -> String {
        do {
            let window = try front()
            let current = try window.checkedFrame()
            if move == .restore {
                guard let original, original.window.isSame(as:window) else { return "No earlier position for this window" }
                try place(original.window,original.frame)
                self.original = nil
                return move.title
            }
            let center = CGPoint(x:current.midX,y:current.midY)
            guard let screen = displays().first(where:{ $0.frame.contains(center) }) else { return "Window isn’t on a display" }
            // Several moves in a row still restore the first position.
            if original?.window.isSame(as:window) != true { original = (window,current) }
            try place(window,Self.frame(move,in:screen.work))
            return move.title
        } catch { return error.localizedDescription }
    }
    /// Size first so the window fits, then move, then size again: apps limit a
    /// window to the space left at its current position.
    private func place(_ window: any PairWindow, _ frame: CGRect) throws {
        try window.setSize(frame.size)
        try window.setPosition(frame.origin)
        try window.setSize(frame.size)
    }
}

/// The built-in keyboard's backlight, through the same optional framework
/// macOS uses. It fades to a new level, so an immediate readback lags behind.
enum KeyboardLight {
    private static let client: NSObject? = {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness",RTLD_NOW | RTLD_LOCAL) != nil,
              let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        let client = type.init()
        let needed = ["copyKeyboardBacklightIDs","brightnessForKeyboard:","setBrightness:forKeyboard:","isKeyboardBuiltIn:"]
        return needed.allSatisfy { client.responds(to:NSSelectorFromString($0)) } ? client : nil
    }()
    private static let keyboard: UInt64? = {
        typealias BuiltIn = @convention(c) (AnyObject,Selector,UInt64) -> Bool
        guard let client, let ids = client.perform(NSSelectorFromString("copyKeyboardBacklightIDs"))?.takeRetainedValue() as? [NSNumber]
        else { return nil }
        let test = NSSelectorFromString("isKeyboardBuiltIn:")
        let builtIn = unsafeBitCast(client.method(for:test),to:BuiltIn.self)
        return ids.map(\.uint64Value).first { builtIn(client,test,$0) }
    }()
    static var available: Bool { keyboard != nil }
    static func read() -> ScreenLevel? {
        typealias Read = @convention(c) (AnyObject,Selector,UInt64) -> Float
        guard let client, let keyboard else { return nil }
        let get = NSSelectorFromString("brightnessForKeyboard:")
        let level = unsafeBitCast(client.method(for:get),to:Read.self)(client,get,keyboard)
        guard (0...1).contains(level) else { return nil }
        return ScreenLevel(display:CGDirectDisplayID(truncatingIfNeeded:keyboard),value:Double(level))
    }
    static let driver = BrightnessDriver(read:{ read() },write:{ value,_ in
        typealias Write = @convention(c) (AnyObject,Selector,Float,UInt64) -> Bool
        guard let client, let keyboard else { return false }
        let set = NSSelectorFromString("setBrightness:forKeyboard:")
        return unsafeBitCast(client.method(for:set),to:Write.self)(client,set,Float(value),keyboard)
    },minimum:0,name:"Keyboard brightness",fades:true)
}

/// Holds the display on until it is switched off or FLOW quits. macOS drops
/// the request by itself if FLOW ever stops.
@MainActor final class StayAwake: ObservableObject {
    static let shared = StayAwake()
    @Published private(set) var on = false
    private var request = IOPMAssertionID(0)

    /// Returns a message only if macOS refuses.
    func toggle() -> String? {
        if on { stop(); return nil }
        guard IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                          "Keep awake in FLOW" as CFString,&request) == kIOReturnSuccess else { return "Couldn’t keep your Mac awake" }
        on = true
        return nil
    }
    func stop() {
        guard on else { return }
        IOPMAssertionRelease(request)
        on = false
    }
}
