import AppKit
import CoreGraphics
import IOKit

/// Only contact-backed, current, built-in movement may be discarded.
/// The lease expires even if the main actor stalls. No event is synthesized.
struct MotionLease {
    private var since=0.0, latest=0.0
    private(set) var active=false
    mutating func arm(time:Double) {
        if !active || time-latest>0.075 { since=time }
        latest=time
        active=true
    }
    mutating func clear() {active=false}
    func allows(time:Double,eventTime:Double,match:Bool,buttons:Bool,focused:Bool) -> Bool {
        active && match && !buttons && focused && time>=latest && time-latest<0.075 &&
        time-since<4 && eventTime>=since && eventTime<=time+0.002 && time-eventTime<0.075
    }
}

// Only consult the HID ID of a mouse move during a live lease. No persistent device IDs.
final class MotionSource {
    typealias CopyEvent = @convention(c) (CGEvent) -> Unmanaged<CFTypeRef>?
    typealias Sender = @convention(c) (CFTypeRef) -> UInt64
    private let copyEvent:CopyEvent
    private let sender:Sender
    private let ids:Set<UInt64>
    init?() {
        guard let handle=dlopen(nil,RTLD_NOW),
              let a=dlsym(handle,"CGEventCopyIOHIDEvent"),
              let b=dlsym(handle,"IOHIDEventGetSenderID") else {return nil}
        copyEvent=unsafeBitCast(a,to:CopyEvent.self)
        sender=unsafeBitCast(b,to:Sender.self)
        var iterator:io_iterator_t=0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("AppleMultitouchTrackpadHIDEventDriver"),&iterator)==KERN_SUCCESS else {return nil}
        defer {IOObjectRelease(iterator)}
        var candidates=Set<UInt64>(), matches=0
        func collect(_ service:io_object_t) {
            var id:UInt64=0
            if IORegistryEntryGetRegistryEntryID(service,&id)==KERN_SUCCESS && id != 0 {
                candidates.insert(id)
            }
        }
        while true {
            let driver=IOIteratorNext(iterator)
            guard driver != 0 else {break}
            defer {IOObjectRelease(driver)}
            func property(_ name:String) -> String? {
                IORegistryEntryCreateCFProperty(driver,name as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? String
            }
            guard property("Transport")=="FIFO",property("Product")=="Apple Internal Keyboard / Trackpad" else {continue}
            matches+=1;collect(driver)
            var child:io_registry_entry_t=0
            if IORegistryEntryGetChildEntry(driver,kIOServicePlane,&child)==KERN_SUCCESS {
                if IOObjectConformsTo(child,"AppleMultitouchDevice") != 0 {collect(child)}
                IOObjectRelease(child)
            }
        }
        guard matches==1 && !candidates.isEmpty else {return nil}
        ids=candidates
    }
    func classification(_ event:CGEvent) -> Bool? {
        guard let hid=copyEvent(event)?.takeRetainedValue() else {return nil}
        let id=sender(hid)
        return id==0 ? nil : ids.contains(id)
    }
}

/// Cover the interval between an early vertical mouse delta and the next
/// physical sample. A zero integer delta can still deliver a changed absolute
/// location. Keep it inside the hold until the first horizontal escape.
struct LeadingMotion {
    private(set) var vertical=false, sideways=false
    mutating func accept(dx:Double,dy:Double)->Bool {
        if sideways {return false}
        if dx>dy && dx>=1 {sideways=true;vertical=false;return false}
        if dy>=1 && dy>=1.5*dx {vertical=true}
        return vertical || (dx==0 && dy==0)
    }
}

final class PointerGate {
    private var tap:CFMachPort?
    private var source:CFRunLoopSource?
    private var hardware:MotionSource?
    private var lease=MotionLease()
    private var leadingOnly=false
    private var leading=LeadingMotion()
    private(set) var earlyMoves=0
    private var labWindowNumber:Int?
    private(set) var nonzeroMoves=0
    private(set) var suppressedX=0.0, suppressedY=0.0
    private(set) var filtered=0, unmatched=0, unknown=0, timeouts=0
    private(set) var status="Off"
    var focused=false
    var available:Bool {tap.map{CGEvent.tapIsEnabled(tap:$0)} ?? false}
    func open(labWindow:Int?=nil) -> Bool {
        close()
        labWindowNumber=labWindow
        guard let hardware=MotionSource() else {status="Device identification unavailable";return false}
        self.hardware=hardware
        let mask:CGEventMask=1 << CGEventType.mouseMoved.rawValue
        guard let port=CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,options:.defaultTap,
            eventsOfInterest:mask,callback:{_,type,event,info in
                guard let info=info else {return Unmanaged.passUnretained(event)}
                let owner=Unmanaged<PointerGate>.fromOpaque(info).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    owner.release();owner.timeouts+=1;owner.status="Filter stopped"
                } else if type == .mouseMoved && owner.shouldHold(event) {return nil}
                return Unmanaged.passUnretained(event)
            },userInfo:Unmanaged.passUnretained(self).toOpaque()) else {
                status="Access needed";return false
            }
        guard let runSource=CFMachPortCreateRunLoopSource(kCFAllocatorDefault,port,0) else {
            CFMachPortInvalidate(port);status="Filter unavailable";return false
        }
        tap=port;source=runSource
        CFRunLoopAddSource(CFRunLoopGetMain(),runSource,.commonModes)
        CGEvent.tapEnable(tap:port,enable:true)
        status=available ? "Ready" : "Filter unavailable"
        return available
    }
    func renew(_ time:Double,leadingOnly:Bool=false) {
        if focused && available {
            self.leadingOnly=leadingOnly
            lease.arm(time:time)
        }
    }
    func release() {lease.clear();leading=LeadingMotion();leadingOnly=false}
    private func shouldHold(_ event:CGEvent) -> Bool {
        guard lease.active else {return false}
        let now=Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW))/1e9
        let currentFocus:Bool
        if let number=labWindowNumber {
            currentFocus=NSApp.isActive && NSApp.keyWindow?.windowNumber==number
        } else {currentFocus = !NSApp.isActive}
        guard lease.allows(time:now,eventTime:Double(event.timestamp)/1e9,match:true,
                           buttons:NSEvent.pressedMouseButtons != 0,focused:focused && currentFocus) else {return false}
        guard let match=hardware?.classification(event) else {unknown+=1;return false}
        guard match else {unmatched+=1;return false}
        let dx=abs(Double(event.getIntegerValueField(.mouseEventDeltaX)))
        let dy=abs(Double(event.getIntegerValueField(.mouseEventDeltaY)))
        if leadingOnly {
            guard leading.accept(dx:dx,dy:dy) else {return false}
            if dx>0 || dy>0 {earlyMoves+=1}
        }
        if dx>0 || dy>0 {nonzeroMoves+=1}
        suppressedX+=dx;suppressedY+=dy
        filtered+=1
        return true
    }
    func close() {
        release();focused=false
        if let tap=tap {CGEvent.tapEnable(tap:tap,enable:false);CFMachPortInvalidate(tap)}
        if let source=source {CFRunLoopRemoveSource(CFRunLoopGetMain(),source,.commonModes)}
        source=nil;tap=nil;hardware=nil
    }
    deinit {close()}
}
