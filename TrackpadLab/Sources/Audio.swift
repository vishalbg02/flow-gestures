import CoreAudio
import AudioToolbox
import Foundation

/// The baseline is a hard ceiling. A downward test may attenuate up to 5 points.
/// Never unmute, touch another route, or override an outside volume adjustment.
struct LevelGuard {
    let baseline: Float
    var expected: Float
    init(_ level: Float) {baseline=level;expected=level}
    func target(_ change: Float, current: Float) -> Float? {
        guard baseline.isFinite, baseline>0.06, baseline<=1, change.isFinite,
              abs(current-expected)<0.002 else {return nil}
        return min(baseline,max(baseline-0.05,expected+min(0.01,max(-0.01,change))))
    }
}

extension LevelGuard {
    func guidedTarget(down:Bool, fraction:Double, current:Float) -> Float? {
        guard fraction.isFinite else {return nil}
        let progress=Float(min(1,max(0,(fraction-0.16)/0.74)))
        let goal=baseline-0.04*(down ? progress:1-progress)
        // A short or retried stroke must never jump back in the wrong direction.
        let delta=goal-expected
        return target(down ? min(0,delta):max(0,delta),current:current)
    }
}

final class AudioTrial {
    typealias Address=AudioObjectPropertyAddress
    private static func read<T>(_ object: AudioObjectID, _ address: Address, _ initial:T) -> T? {
        var address=address, value=initial, size=UInt32(MemoryLayout<T>.size)
        let result=withUnsafeMutableBytes(of:&value) { bytes in
            AudioObjectGetPropertyData(object,&address,0,nil,&size,bytes.baseAddress!)
        }
        return result==noErr && size==MemoryLayout<T>.size ? value:nil
    }
    private static func output() -> AudioDeviceID? {
        read(AudioObjectID(kAudioObjectSystemObject),
             Address(mSelector:kAudioHardwarePropertyDefaultOutputDevice,
                     mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain),UInt32(0))
    }
    private static func address(_ sel: AudioObjectPropertySelector) -> Address {
        Address(mSelector:sel,mScope:kAudioDevicePropertyScopeOutput,mElement:kAudioObjectPropertyElementMain)
    }
    private let device: AudioDeviceID
    private var volume = AudioTrial.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
    private var level: LevelGuard
    private var lastWrite=0.0
    private var anchor: Double?
    private(set) var writes=0
    init?() {
        guard let id=Self.output(),id != 0,
              Self.read(id,Self.address(kAudioDevicePropertyMute),UInt32(1))==0 else {return nil}
        var canWrite:DarwinBoolean=false
        var addr=Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard AudioObjectIsPropertySettable(id,&addr,&canWrite)==noErr,canWrite.boolValue,
              let initial=Self.read(id,addr,Float(0)),initial>0.06,initial<=1 else {return nil}
        device=id;level=LevelGuard(initial)
    }

    private func checkedLevel() -> Float? {
        guard Self.output()==device,
              Self.read(device,Self.address(kAudioDevicePropertyMute),UInt32(1))==0,
              let current=Self.read(device,volume,Float(0)),
              abs(current-level.expected)<0.002 else {return nil}
        return current
    }
    private func write(_ target:Float) -> Bool {
        guard checkedLevel() != nil else {return false}
        var value=target
        guard AudioObjectSetPropertyData(device,&volume,0,nil,4,&value)==noErr else {return false}
        level.expected=value;writes+=1;return true
    }
    func sample(_ f:Sample, state:Edge.State) -> Bool {
        if state == .candidate { if anchor==nil {anchor=f.y};return true }
        guard state == .sliding, let start=anchor else {anchor=nil;return true}
        guard abs(f.y-start)>0.028, f.time-lastWrite>=0.09 else {return true}
        guard let current=checkedLevel(),let target=level.target(Float(f.y-start),current:current) else {return false}
        anchor=f.y
        if abs(target-current)<0.002 {return true}
        guard write(target) else {return false}
        lastWrite=f.time;return true
    }
    // Follow measured displacement while the recognized contact is still down.
    // The first part of the stroke is a dead zone. Every subsequent change must
    // be read back before another write. There is no synthetic ramp on lift.
    var reduction:Float {level.baseline-level.expected}
    func follow(down:Bool, fraction:Double, time:Double) -> Bool {
        guard time-lastWrite >= 0.05 else {return true}
        guard let current=checkedLevel(),
              let next=level.guidedTarget(down:down,fraction:fraction,current:current) else {return false}
        if abs(next-level.expected)<0.0021 {return true}
        guard write(next) else {return false}
        lastWrite=time
        return true
    }
    var atBaseline:Bool { abs(level.expected-level.baseline)<0.002 && verifyExpected() }
    func verifyExpected() -> Bool {checkedLevel() != nil}
    func release() {anchor=nil}
    func restore() -> Bool {
        if writes==0 || level.expected==level.baseline {return true}
        return write(level.baseline)
    }
}
