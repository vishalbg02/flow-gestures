import AppKit
import Carbon

enum QuickToolsShortcutState: String {
    case off = "Off", paused = "Paused", registered = "Registered"
    case excluded = "Off in this app"
    case unavailable = "Unavailable · use the menu bar"
    case voiceOver = "Reserved for VoiceOver"

    static let voiceOverHelp = "FLOW releases its keyboard shortcut while VoiceOver is on. Open Quick Tools from the FLOW menu bar icon."
}

/// Keep global keyboard registration out of setup previews and simulated tests.
@MainActor protocol QuickToolsShortcut: AnyObject {
    var voiceOverEnabled: Bool { get }
    func observeVoiceOver(_ changed: @escaping @MainActor () -> Void)
    func reserve(_ chord:QuickToolsChord, pressed: @escaping @MainActor () -> Void) -> Bool
    func release()
}

@MainActor final class SystemQuickToolsShortcut: QuickToolsShortcut {
    private var observation: NSKeyValueObservation?
    private var key: EventHotKeyRef?
    private var current:QuickToolsChord?
    private var generation:UInt32 = 0
    private var handler: EventHandlerRef?
    private var onPress: (@MainActor () -> Void)?

    var voiceOverEnabled: Bool { NSWorkspace.shared.isVoiceOverEnabled }

    func observeVoiceOver(_ changed: @escaping @MainActor () -> Void) {
        observation = NSWorkspace.shared.observe(\.isVoiceOverEnabled,options:[.new]) { _,_ in
            // Re-read the current state on the main actor, even for rapid changes.
            Task { @MainActor in changed() }
        }
    }

    func reserve(_ chord:QuickToolsChord, pressed: @escaping @MainActor () -> Void) -> Bool {
        guard !voiceOverEnabled, chord.problem == nil else { return false }
        if let current, key != nil, current.keyCode == chord.keyCode, current.mask == chord.mask {
            self.current = chord
            onPress = pressed
            return true
        }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind: UInt32(kEventHotKeyPressed))
            let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, ptr in
                guard let event, let ptr else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id) == noErr,
                      id.signature == 0x464C4F57 else { return OSStatus(eventNotHandledErr) }
                return MainActor.assumeIsolated {
                    let driver = Unmanaged<SystemQuickToolsShortcut>.fromOpaque(ptr).takeUnretainedValue()
                    guard id.id == driver.generation, let onPress = driver.onPress, !driver.voiceOverEnabled else {
                        return OSStatus(eventNotHandledErr)
                    }
                    onPress()
                    return noErr
                }
            },1,&spec,Unmanaged.passUnretained(self).toOpaque(),&handler)
            guard result == noErr else { return false }
        }
        // Keep the working binding until the candidate is actually reserved.
        var candidate:EventHotKeyRef?
        let next = generation &+ 1
        let status = RegisterEventHotKey(UInt32(chord.keyCode),chord.carbonModifiers,
                    EventHotKeyID(signature:0x464C4F57,id:next),GetApplicationEventTarget(),0,&candidate)
        guard status == noErr, let candidate else { return false }
        if let key, UnregisterEventHotKey(key) != noErr {
            UnregisterEventHotKey(candidate)
            return false
        }
        generation = next
        key = candidate
        current = chord
        onPress = pressed
        return true
    }

    func release() {
        onPress = nil
        current = nil
        if let key { UnregisterEventHotKey(key) }
        key = nil
    }

    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}
