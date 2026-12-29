import AppKit
import CoreAudio
import FlowCore

/// The input level of the microphone in use, the same one as in Sound settings.
enum MicrophoneLevel {
    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector:selector,mScope:scope,mElement:kAudioObjectPropertyElementMain)
    }
    private static func device() -> AudioDeviceID? {
        var id = AudioDeviceID(kAudioObjectUnknown), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var key = address(kAudioHardwarePropertyDefaultInputDevice,kAudioObjectPropertyScopeGlobal)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&key,0,nil,&size,&id) == noErr,
              id != kAudioObjectUnknown else { return nil }
        var level = address(kAudioDevicePropertyVolumeScalar,kAudioDevicePropertyScopeInput), settable = DarwinBoolean(false)
        guard AudioObjectHasProperty(id,&level), AudioObjectIsPropertySettable(id,&level,&settable) == noErr, settable.boolValue else { return nil }
        return id
    }
    static var available: Bool { device() != nil }
    static func read() -> ScreenLevel? {
        guard let id = device() else { return nil }
        var key = address(kAudioDevicePropertyVolumeScalar,kAudioDevicePropertyScopeInput)
        var value = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(id,&key,0,nil,&size,&value) == noErr, (0...1).contains(value) else { return nil }
        return ScreenLevel(display:id,value:Double(value))
    }
    // The device rounds to its own steps, so its answer can differ a little.
    static let driver = BrightnessDriver(read:{ read() },write:{ value,id in
        var key = address(kAudioDevicePropertyVolumeScalar,kAudioDevicePropertyScopeInput), level = Float32(value)
        return AudioObjectSetPropertyData(id,&key,0,nil,UInt32(MemoryLayout<Float32>.size),&level) == noErr
    },minimum:0,name:"Microphone level",fades:true)
}

/// Night Shift as one level. Zero turns it off, anything above turns it on.
enum ScreenWarmth {
    private typealias Get = @convention(c) (AnyObject,Selector,UnsafeMutableRawPointer) -> Bool
    private typealias Turn = @convention(c) (AnyObject,Selector,Bool) -> Bool
    private typealias Set = @convention(c) (AnyObject,Selector,Float,Bool) -> Bool
    nonisolated(unsafe) private static let client: NSObject? = {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness",RTLD_NOW | RTLD_LOCAL) != nil,
              let type = NSClassFromString("CBBlueLightClient") as? NSObject.Type else { return nil }
        let client = type.init(), needed = ["getStrength:","getBlueLightStatus:","setEnabled:","setStrength:commit:"]
        return needed.allSatisfy { client.responds(to:NSSelectorFromString($0)) } ? client:nil
    }()
    private static func method<T>(_ name: String, _ type: T.Type) -> (NSObject,Selector,T)? {
        guard let client else { return nil }
        let selector = NSSelectorFromString(name)
        return (client,selector,unsafeBitCast(client.method(for:selector),to:type))
    }
    /// The answer starts with three flags: active, enabled and schedule allowed.
    private static var on: Bool? {
        guard let (client,selector,call) = method("getBlueLightStatus:",Get.self) else { return nil }
        return withUnsafeTemporaryAllocation(byteCount:256,alignment:16) { room in
            room.initializeMemory(as:UInt8.self,repeating:0)
            return call(client,selector,room.baseAddress!) ? room[1] != 0:nil
        }
    }
    // Sliding down to zero passes through very low strengths. Put the usual one
    // back when it turns off, so a schedule does not come back too weak.
    nonisolated(unsafe) private static var usual: Float?
    nonisolated(unsafe) private static var changed = 0.0
    static var available: Bool { read() != nil }
    static func read() -> ScreenLevel? {
        guard let on, let (client,selector,call) = method("getStrength:",Get.self) else { return nil }
        var strength = Float(-1)
        guard call(client,selector,&strength), (0...1).contains(strength) else { return nil }
        if usual == nil || ProcessInfo.processInfo.systemUptime - changed > 1 { usual = strength }
        return ScreenLevel(display:1,value:on ? Double(strength):0)
    }
    static let driver = BrightnessDriver(read:{ read() },write:{ value,_ in
        guard let (client,turn,enable) = method("setEnabled:",Turn.self), let (_,set,apply) = method("setStrength:commit:",Set.self) else { return false }
        defer { changed = ProcessInfo.processInfo.systemUptime }
        guard value > 0.001 else {
            guard enable(client,turn,false) else { return false }
            if let usual { _ = apply(client,set,usual,true) }
            return true
        }
        // Strength first, so it never flashes at the old one.
        guard apply(client,set,Float(value),true) else { return false }
        return on == true || enable(client,turn,true)
    },minimum:0,name:"Screen warmth",fades:true)
}
