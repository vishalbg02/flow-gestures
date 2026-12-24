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

/// Apply only to the same built-in display at the originally observed level.
/// A successful setter alone doesn't tell us what the panel actually did.
struct BrightnessDriver {
    let read: () -> ScreenLevel?
    let write: (Double,CGDirectDisplayID) -> Bool

    func apply(_ target: Double, from source: ScreenLevel) -> (level:ScreenLevel?, note:String, verified:Bool) {
        guard let before = read(), before.valid else { return (nil,"Built-in display unavailable.",false) }
        guard before == source else { return (before,"Display or brightness changed. Try again.",false) }
        guard target.isFinite else { return (before,"Invalid brightness.",false) }
        let value = min(1,max(0.05,target))
        if abs(before.value-value) < 0.0001 {
            return (before,"Brightness \(Int((before.value*100).rounded()))%",true)
        }
        let accepted = write(value,source.display)
        guard let after = read(), after.valid else { return (nil,"Unable to verify built-in brightness.",false) }
        guard after.display == source.display else { return (after,"Display changed. Check brightness.",false) }
        guard accepted else { return (after,"Unable to set built-in brightness.",false) }
        guard abs(after.value-value) < 0.002 else { return (after,"Brightness change unverified. Check the display.",false) }
        return (after,"Brightness set to \(Int((after.value*100).rounded()))%",true)
    }
}

enum DisplayLight {
    typealias Read = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    typealias Write = @convention(c) (UInt32, Float) -> Int32
    private static let get = symbol("DisplayServices","DisplayServicesGetBrightness",as:Read.self)
    private static let set = symbol("DisplayServices","DisplayServicesSetBrightness",as:Write.self)

    static func read() -> ScreenLevel? {
        guard let get, set != nil else { return nil }
        var list = [CGDirectDisplayID](repeating:0,count:32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(32,&list,&count) == .success else { return nil }
        let builtIn = list.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) != 0 && CGDisplayIsAsleep($0) == 0 }
        guard builtIn.count == 1, let display = builtIn.first, display != 0 else { return nil }
        var level: Float = 0
        guard get(display,&level) == 0, (0...1).contains(level) else { return nil }
        return ScreenLevel(display:display,value:Double(level))
    }
    static let driver = BrightnessDriver(read:read) { value,display in
        guard let set else { return false }
        return set(display,Float(value)) == 0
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
