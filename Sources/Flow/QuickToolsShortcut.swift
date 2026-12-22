import AppKit
import Carbon

enum QuickToolsShortcutState: String {
    case off = "Off", paused = "Paused", registered = "Registered"
    case excluded = "Off in this app"
    case unavailable = "Unavailable · use the menu bar"
    case voiceOver = "Reserved for VoiceOver"

    static let voiceOverHelp = "FLOW leaves Control Option Space free for VoiceOver. Open Quick Tools from the FLOW menu bar icon."
}

/// Keep global keyboard registration out of setup previews and simulated tests.
@MainActor protocol QuickToolsShortcut: AnyObject {
    var voiceOverEnabled: Bool { get }
    func observeVoiceOver(_ changed: @escaping @MainActor () -> Void)
    func reserve(_ pressed: @escaping @MainActor () -> Void) -> Bool
    func release()
}

@MainActor final class SystemQuickToolsShortcut: QuickToolsShortcut {
    private var observation: NSKeyValueObservation?
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var onPress: (@MainActor () -> Void)?

    var voiceOverEnabled: Bool { NSWorkspace.shared.isVoiceOverEnabled }

    func observeVoiceOver(_ changed: @escaping @MainActor () -> Void) {
        observation = NSWorkspace.shared.observe(\.isVoiceOverEnabled,options:[.new]) { _,_ in
            // Re-read the current state on the main actor, even for rapid changes.
            Task { @MainActor in changed() }
        }
    }

    func reserve(_ pressed: @escaping @MainActor () -> Void) -> Bool {
        guard key == nil, !voiceOverEnabled else { return false }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind: UInt32(kEventHotKeyPressed))
            let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, ptr in
                guard let event, let ptr else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id) == noErr,
                      id.signature == 0x464C4F57, id.id == 1 else { return OSStatus(eventNotHandledErr) }
                return MainActor.assumeIsolated {
                    let driver = Unmanaged<SystemQuickToolsShortcut>.fromOpaque(ptr).takeUnretainedValue()
                    guard let onPress = driver.onPress, !driver.voiceOverEnabled else {
                        return OSStatus(eventNotHandledErr)
                    }
                    onPress()
                    return noErr
                }
            },1,&spec,Unmanaged.passUnretained(self).toOpaque(),&handler)
            guard result == noErr else { return false }
        }
        let status = RegisterEventHotKey(UInt32(kVK_Space),UInt32(controlKey | optionKey),
                    EventHotKeyID(signature:0x464C4F57,id:1),GetApplicationEventTarget(),0,&key)
        guard status == noErr, key != nil else { return false }
        onPress = pressed
        return true
    }

    func release() {
        onPress = nil
        if let key { UnregisterEventHotKey(key) }
        key = nil
    }

    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}
