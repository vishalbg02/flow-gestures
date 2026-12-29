import AppKit
import CoreGraphics
import Darwin
import FlowCore

// These two optional macOS frameworks are resolved at runtime. Never substitute
// another display, simulated keystrokes, or an estimated level on failure.
private func symbol<T>(_ framework: String, _ name: String, as: T.Type) -> T? {
    guard let handle = dlopen("/System/Library/PrivateFrameworks/\(framework).framework/\(framework)",RTLD_NOW | RTLD_LOCAL),
          let address = dlsym(handle,name) else { return nil }
    return unsafeBitCast(address,to:T.self)
}

struct ScreenLevel: Equatable {
    let display: CGDirectDisplayID
    let value: Double
    var valid: Bool { display != 0 && (0...1).contains(value) }
}

/// Apply only to the same display at the originally observed level.
/// A successful setter alone doesn't tell us what the panel actually did.
struct BrightnessDriver {
    let read: () -> ScreenLevel?
    let write: (Double,CGDirectDisplayID) -> Bool
    var minimum = 0.05
    var name = "Brightness"
    /// Set for devices that move to a new level gradually. Their immediate
    /// readback can't confirm the target, only that the device is the same.
    var fades = false
    /// Read one particular device again, even if the pointer has moved on.
    var reread: ((CGDirectDisplayID) -> ScreenLevel?)?
    /// True for a monitor that accepts a level now and confirms it later.
    /// Unlike fades, a level changed elsewhere still cancels.
    var answersLater: ((CGDirectDisplayID) -> Bool)?

    /// Automatic brightness keeps moving the level a little during a slide.
    /// This stays below one brightness key press (1/16), which still cancels.
    static let ambientDrift = 0.05

    private func current(_ source: ScreenLevel) -> ScreenLevel? { reread.map { $0(source.display) } ?? read() }

    func apply(_ target: Double, from source: ScreenLevel, drift: Double = 0) -> (level:ScreenLevel?, note:String, verified:Bool) {
        guard let before = current(source), before.valid else { return (nil,name == "Brightness" ? "Display unavailable." : name + " unavailable.",false) }
        guard before.display == source.display, fades || before == source || abs(before.value-source.value) <= drift else { return (before,(name == "Brightness" ? "Display or brightness" : name) + " changed. Try again.",false) }
        guard target.isFinite else { return (before,"Invalid brightness.",false) }
        let value = min(1,max(minimum,target))
        if abs(before.value-value) < 0.0001 {
            return (before,"\(name) \(Int((before.value*100).rounded()))%",true)
        }
        let accepted = write(value,source.display)
        guard let after = current(source), after.valid else { return (nil,"Unable to verify \(name.lowercased()).",false) }
        guard after.display == source.display else { return (after,"Display changed. Check brightness.",false) }
        guard accepted else { return (after,"Unable to set \(name.lowercased()).",false) }
        if fades || answersLater?(source.display) == true { return (ScreenLevel(display:source.display,value:value),"\(name) \(Int((value*100).rounded()))%",true) }
        // Stay under the finest 1/64 step so an ignored write is never verified.
        guard abs(after.value-value) < (drift > 0 ? 0.01 : 0.002) else { return (after,"\(name) change unverified. Check the display.",false) }
        return (after,"\(name) set to \(Int((after.value*100).rounded()))%",true)
    }
}

enum DisplayLight {
    typealias Read = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    typealias Write = @convention(c) (UInt32, Float) -> Int32
    private static let get = symbol("DisplayServices","DisplayServicesGetBrightness",as:Read.self)
    private static let set = symbol("DisplayServices","DisplayServicesSetBrightness",as:Write.self)

    typealias Can = @convention(c) (UInt32) -> Bool
    private static let can = symbol("DisplayServices","DisplayServicesCanChangeBrightness",as:Can.self)

    static let changed = Notification.Name("flow.display-level")
    /// Off until chosen. Monitor control over DDC has not been qualified on
    /// real monitors yet, so FLOW sends one nothing without a request.
    static let monitorKey = "brightness.externalMonitors"
    static func allowsMonitors(_ preferences: UserDefaults = .standard) -> Bool {
        MonitorBus.available && preferences.bool(forKey:monitorKey)
    }
    static func allowMonitors(_ on: Bool) {
        UserDefaults.standard.set(on,forKey:monitorKey)
        monitors.reset()
        NotificationCenter.default.post(name:changed,object:nil)
    }
    private static let monitors: DDCLevels = {
        let levels = DDCLevels(connect:MonitorBus.connect)
        levels.changed = { id,failed in
            NotificationCenter.default.post(name:changed,object:nil,userInfo:failed ? ["failed":name(id)]:nil)
        }
        // Display IDs and connections can change here and during sleep.
        for (center,event) in [(NotificationCenter.default,NSApplication.didChangeScreenParametersNotification),
                               (NSWorkspace.shared.notificationCenter,NSWorkspace.screensDidWakeNotification)] {
            _ = center.addObserver(forName:event,object:nil,queue:.main) { _ in
                levels.reset()
                NotificationCenter.default.post(name:changed,object:nil)
            }
        }
        return levels
    }()

    /// Notice monitors that are connected later, before the first slide.
    static func watch() { if MonitorBus.available { _ = monitors } }

    /// What one display can do. Loading means its monitor has not answered yet.
    enum Access: Equatable { case system, monitor, loading, none }

    /// The display under the pointer, then the built-in one. A monitor that is
    /// still answering gets neither: the fallback would adjust another screen.
    static func target(pointer: CGDirectDisplayID?, builtIn: CGDirectDisplayID?,
                       access: (CGDirectDisplayID) -> Access) -> CGDirectDisplayID? {
        if let pointer {
            switch access(pointer) {
            case .system, .monitor: return pointer
            case .loading: return nil
            case .none: break
            }
        }
        guard let builtIn, access(builtIn) == .system else { return nil }
        return builtIn
    }
    private static func access(_ id: CGDirectDisplayID) -> Access {
        if system(id) { return .system }
        guard allowsMonitors(), CGDisplayIsBuiltin(id) == 0 else { return .none }
        return switch monitors.state(id) {
        case .loading: .loading
        case .ready: .monitor
        case .unsupported: .none
        }
    }
    // The built-in panel never depended on the capability check.
    private static func system(_ id: CGDirectDisplayID) -> Bool {
        get != nil && set != nil && (CGDisplayIsBuiltin(id) != 0 || can?(id) == true)
    }
    private static var active: [CGDirectDisplayID] {
        var list = [CGDirectDisplayID](repeating:0,count:32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(32,&list,&count) == .success else { return [] }
        return list.prefix(Int(count)).filter { $0 != 0 && CGDisplayIsAsleep($0) == 0 }
    }
    private static var pointer: CGDirectDisplayID? {
        guard let point = CGEvent(source:nil)?.location else { return nil }
        var id: CGDirectDisplayID = 0, count: UInt32 = 0
        guard CGGetDisplaysWithPoint(point,1,&id,&count) == .success, count > 0, CGDisplayIsAsleep(id) == 0 else { return nil }
        return id
    }

    static func read() -> ScreenLevel? {
        let active = active
        let builtIn = active.filter { CGDisplayIsBuiltin($0) != 0 }
        // Ask every monitor early, so the first slide on one finds an answer.
        for id in active where CGDisplayIsBuiltin(id) == 0 { _ = access(id) }
        return target(pointer:pointer,builtIn:builtIn.count == 1 ? builtIn[0]:nil,access:access).flatMap(level)
    }
    /// One display again, wherever the pointer is now.
    static func level(_ id: CGDirectDisplayID) -> ScreenLevel? {
        guard active.contains(id) else { return nil }
        guard system(id) else { return !allowsMonitors() ? nil:monitors.level(id).map { ScreenLevel(display:id,value:$0) } }
        var level: Float = 0
        guard let get, get(id,&level) == 0, (0...1).contains(level) else { return nil }
        return ScreenLevel(display:id,value:Double(level))
    }
    /// True while the monitor under the pointer has not answered yet.
    static var loading: Bool { pointer.map { access($0) == .loading } ?? false }
    static func name(_ id: CGDirectDisplayID) -> String {
        NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id }?
            .localizedName ?? (CGDisplayIsBuiltin(id) != 0 ? "Built-in display":"Display")
    }
    static let driver = BrightnessDriver(read:read,write:{ value,display in
        guard system(display) else { return allowsMonitors() && monitors.set(value,display) }
        guard let set else { return false }
        return set(display,Float(value)) == 0
    },reread:level,answersLater:{ !system($0) })
}

extension Workspace {
    /// Brightness follows the pointer. A session depends on having a display
    /// to adjust, so moving to another one must not cancel its review.
    var sessionDisplay: CGDirectDisplayID? { light == nil ? nil:1 }

    /// A monitor answered late, changed its own level or refused a change.
    func displayChanged(failed: String?) {
        if let failed { controlNote = "Couldn’t set brightness on \(failed)." }
        if !paused { light = DisplayLight.read() ?? (DisplayLight.loading ? light:nil) }
    }
}

enum Playback {
    typealias Send = @convention(c) (Int32,CFDictionary?) -> UInt8
    typealias Player = @convention(c) (DispatchQueue,@escaping @convention(block) (Int32)->Void)->Void
    typealias State = @convention(c) (DispatchQueue,@escaping @convention(block) (UInt8)->Void)->Void
    private static let send = symbol("MediaRemote","MRMediaRemoteSendCommand",as:Send.self)
    private static let player = symbol("MediaRemote","MRMediaRemoteGetNowPlayingApplicationPID",as:Player.self)
    private static let playing = symbol("MediaRemote","MRMediaRemoteGetNowPlayingApplicationIsPlaying",as:State.self)
    static var available: Bool { send != nil }
    static func request(_ command: MediaCommand) -> Bool {
        // Tests must not skip the music of whoever runs them.
        guard NSClassFromString("XCTestCase") == nil else { return true }
        guard let send else { return false }
        return send(command.rawValue,nil) != 0
    }
    static func snapshot(_ done: @escaping (Int32?, Bool?) -> Void) {
        guard let player, let playing else { done(nil,nil); return }
        player(.main) { pid in
            playing(.main) { flag in done(pid > 0 ? pid : nil, flag != 0) }
        }
    }
}
