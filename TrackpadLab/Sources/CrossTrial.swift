import Foundation

enum SlideKey:String,CaseIterable {
    case option="Option",shift="Shift",control="Control",command="Command"
    var alternate:SlideKey {self == .shift ? .option:.shift}
    var label:String {
        switch self {
        case .option:return "⌥ Option"
        case .shift:return "⇧ Shift"
        case .control:return "⌃ Control"
        case .command:return "⌘ Command"
        }
    }
}
enum ModifierSample:String {case clear,selected,alternate,other}

/// Independent of prompts. Once disqualified, a contact cannot rearm until lift.
struct ModifierGate {
    private(set) var initial:ModifierSample?
    private(set) var current=ModifierSample.clear
    private(set) var lost=false, changed=false, mixed=false
    private(set) var firstChangeMS:Int?
    mutating func sample(_ value:ModifierSample,ms:Int) {
        if initial==nil {initial=value;current=value}
        if value != current {
            if firstChangeMS==nil {firstChangeMS=ms}
            if changed {mixed=true}
            changed=true;current=value
        }
        if value != .selected {lost=true}
    }
    var allowed:Bool {initial == .selected && !lost}
}

struct CrossStep {
    let task:String,sign:Int,delayMS:Int
    var intended:Bool {task=="slide"}
    var direction:String {sign>0 ? "up":sign<0 ? "down":"left"}
    init(_ task:String,_ sign:Int,_ delayMS:Int) {
        self.task=task;self.sign=sign;self.delayMS=delayMS
    }
}

/// Only the guide sees the label. The recognizer gets samples and exclusions.
struct CrossTrial {
    static let apps=["Finder","Safari","TextEdit"]
    static let block:[CrossStep]=[
        .init("point",1,650),.init("point",-1,650),
        .init("slide",1,500),.init("slide",-1,500),
        .init("left",0,650),.init("diagonal",1,1000),
        .init("point",-1,1000),.init("point",1,1000),
        .init("slide",-1,500),.init("slide",1,500),
        .init("diagonal",-1,650),.init("left",0,1000)]
    static let keyBlock:[CrossStep]=[
        .init("point",1,650),.init("point",-1,1000),
        .init("slide",1,0),.init("slide",-1,0),
        .init("wrong",1,350),.init("release",-1,0),
        .init("late",1,0),.init("left",0,350),
        .init("slide",-1,0),.init("slide",1,0),
        .init("heldPoint",1,650),.init("heldPoint",-1,1000)]
    static let total=apps.count*block.count
    let key:SlideKey?
    private(set) var state=ModifierSample.clear
    private(set) var gate=ModifierGate()
    private var atMotion:ModifierSample?
    init(key:SlideKey?=nil) {self.key=key}
    var expectedKey:ModifierSample {
        switch step.task {
        case "point","late":return .clear
        case "wrong":return .alternate
        default:return .selected
        }
    }
    var changing:Bool {step.task=="release" || step.task=="late"}
    var movementKey:ModifierSample {
        step.task=="release" ? .clear:step.task=="late" ? .selected:expectedKey
    }
    var keyReady:Bool {key==nil || state==expectedKey}
    var keyInstruction:String {
        guard let key=key else {return ""}
        switch expectedKey {
        case .clear:return "Release all keys"
        case .alternate:return "Hold "+key.alternate.label
        default:return "Hold "+key.label
        }
    }
    enum Stage {case switching,wait,place,holding,move,lift,done}
    private(set) var stage=Stage.switching
    private(set) var index=0,retries=0,skips=0,misplaced=0,frames=0,unverified=0,gaps=0,stale=0
    private(set) var records=[[String:Any]]()
    private(set) var point:Sample?
    private(set) var note="Wait for the next instruction."
    private(set) var verifiedApps=[String]()
    private var deadline=0.0, occupied=false, last:Double?
    private var origin:Sample?, edge=Edge(),palm=PalmGuard()
    private var left=0.0, vertical=0.0, age=0.0
    private var motionMS:Int?, armedMS:Int?, detectedMS:Int?,cueMS:Int?
    private var hit="none",observedFrames=0
    private var multi=false,pressed=false
    var done:Bool {index==Self.total}
    var app:String {Self.apps[min(index/Self.block.count,Self.apps.count-1)]}
    var step:CrossStep {(key == nil ? Self.block:Self.keyBlock)[index%Self.block.count]}
    var active:Bool {origin != nil}
    var summary:[String:Any] {
        var result:[String:Any]=["steps":index,"planned":Self.total,"apps":Self.apps,"verifiedApps":verifiedApps,
         "attempts":records,"retries":retries,"skipped":skips,"misplaced":misplaced,
         "frames":frames,"unverifiedFrames":unverified,"contactGaps":gaps,"staleFrames":stale,
         "holdMilliseconds":key==nil ? 500:0,"slideTravel":VerticalIntent.commit]
        if let key=key {
            result["modifier"]=key.rawValue;result["alternate"]=key.alternate.rawValue
            result["activation"]="modifier"
        }
        return result
    }
    func tally(_ name:String,_ intended:Bool)->(Int,Int) {
        let rows=records.filter{$0["app"] as? String==name && $0["intended"] as? Bool==intended && $0["outcome"] as? String=="observed"}
        return (rows.filter{row in
            let hit=row["direction"] as? String
            return intended ? hit==row["requested"] as? String:hit != "none"
        }.count,rows.count)
    }
    private mutating func record(_ result:String,_ reason:String) {
        var r:[String:Any]=["step":index+1,"app":app,"task":step.task,"requested":step.direction,
            "intended":step.intended,"delayMS":step.delayMS,"outcome":result,"reason":reason,
            "direction":hit,"verifiedFrames":observedFrames,"durationMS":Int(age*1000),
            "verticalPercent":Int(vertical*100),"leftPercent":Int(left*100),
            "pressed":pressed,"multiple":multi,"palmVeto":palm.veto]
        if let ms=motionMS {r["motionMS"]=ms}
        if let ms=armedMS {r["armedMS"]=ms}
        if let ms=detectedMS {r["detectedMS"]=ms}
        if let ms=cueMS {r["cueMS"]=ms}
        if key != nil {
            r["startKey"]=gate.initial?.rawValue
            r["motionKey"]=atMotion?.rawValue
            r["lastKey"]=gate.current.rawValue
            r["changedMS"]=gate.firstChangeMS
            r["multipleChanges"]=gate.mixed
            r["keyEligibleAtEnd"]=gate.allowed
        }
        records.append(r)
    }
    private mutating func clear() {
        gate=ModifierGate();atMotion=nil
        origin=nil;point=nil;last=nil;age=0;left=0;vertical=0
        motionMS=nil;armedMS=nil;detectedMS=nil;cueMS=nil;hit="none"
        observedFrames=0;multi=false;pressed=false;edge=Edge();palm.begin()
    }
    private mutating func advance(_ t:Double) {
        let name=app
        clear();index+=1;note="Saved. Lift and wait for the next step."
        stage=done ? .done:app==name ? .wait:.switching
        deadline=t+1.1
    }
    mutating func interrupt(_ t:Double,_ reason:String,old:Bool=false) {
        guard !done else {return}
        if old {stale+=1}
        if active {record("retry",reason);retries+=1}
        clear();note=reason;stage = .wait;deadline=t+1.35
    }
    mutating func skip(_ t:Double) {
        guard !done else {return}
        interrupt(t,"Interrupted by skip")
        record("skipped","Skipped by user");skips+=1;advance(t)
    }
    mutating func focusLost(_ t:Double) {
        guard !done && stage != .switching else {return}
        interrupt(t,"App changed. Lift before repeating.");stage = .switching
    }
    mutating func tick(_ t:Double,verified:String?,modifier:ModifierSample = .clear) {
        if key != nil {state=modifier}
        guard !done else {return}
        guard verified==app else {focusLost(t);return}
        if stage == .switching {
            if !verifiedApps.contains(app) {verifiedApps.append(app)}
            stage = .wait;note="\(app) is ready. Lift and wait for the ring.";deadline=t+1
        }
        if stage == .wait && !occupied && (key==nil || modifier == .clear) && t>=deadline {stage = .place}
    }
    mutating func consume(_ f:Sample,verified:String?,button:Bool,fresh:Bool=true,modifier:ModifierSample = .clear) {
        if key != nil {state=modifier}
        guard !done else {return}
        frames+=1
        let t=f.time
        let released=f.count==0 || (f.count==1 && (f.phase==0 || f.phase>=5))
        if released {occupied=false;point=nil}
        if f.down || f.count>1 {occupied=true}
        guard verified==app else {unverified+=1;focusLost(t);return}
        guard fresh else {interrupt(t,"Delayed sample. Lift and repeat.",old:true);return}
        if stage == .switching || stage == .wait {
            if occupied {deadline=max(deadline,t+0.50)}
            return
        }
        if stage == .place {
            guard f.down || f.count>1 else {return}
            guard f.down,f.x>=0.88,(0.1...0.9).contains(f.y),!button else {
                misplaced+=1;retries+=1;interrupt(t,"Use one light finger closer to the right edge. No click.");return
            }
            clear();origin=f;stage = .holding
            edge.directionAware=true;edge.requireHold=key==nil;edge.width=0.12;edge.holdMS=500
            edge.prepareForGuide()
        }
        guard let start=origin else {return}
        if let previous=last,t<previous || t-previous>0.10 {
            gaps+=1;interrupt(t,"Signal gap. Lift and repeat.");return
        }
        guard !f.down || multi || f.id==start.id else {interrupt(t,"Contact changed. Lift and repeat.");return}
        observedFrames+=1;age=t-start.time;last=t
        let ms=Int(age*1000)
        pressed = pressed || button
        multi = multi || f.count>1
        palm.receive(f,age:age,button:pressed)
        if key != nil && f.down {gate.sample(modifier,ms:ms)}
        let keyBlocked=key != nil && !gate.allowed
        edge.receive(f,blocked:pressed || palm.veto || multi || keyBlocked)
        if edge.armed && edge.held && armedMS==nil {armedMS=ms}
        if edge.slides>0 && detectedMS==nil {hit=edge.up>0 ? "up":"down";detectedMS=ms}
        if f.down && !multi {
            point=f
            let dx=start.x-f.x,dy=f.y-start.y
            left=max(left,dx)
            if abs(dy)>abs(vertical) {vertical=dy}
            if motionMS==nil && hypot(dx,dy)>0.025 {motionMS=ms;atMotion=modifier}
            // The blue pointing cue depends only on elapsed time, even if recognition cancelled.
            let show:Bool
            if key != nil {show=modifier==movementKey && ms>=step.delayMS}
            else {show=step.intended ? edge.held && edge.armed:ms>=step.delayMS}
            if stage == .holding && show {cueMS=ms;stage = .move}
        }
        if !released {
            if travelOK || multi || pressed || age>(key==nil ? 3.5:6) || (key != nil && gate.initial != expectedKey) {stage = .lift}
            return
        }
        if pressed || multi {interrupt(t,"Use just one finger without pressing.");return}
        if key != nil {
            guard gate.initial==expectedKey else {interrupt(t,keyInstruction+" before touching the strip. Lift to retry.");return}
            guard atMotion==movementKey,let cue=cueMS,let moved=motionMS,moved>=cue else {
                interrupt(t,"Use the requested key and wait for the arrow. Lift to retry.");return
            }
            if !step.intended && (gate.mixed || gate.changed != changing || gate.current != movementKey) {
                interrupt(t,"Key state changed unexpectedly. Lift and repeat the full step.");return
            }
        }
        guard travelOK else {interrupt(t,"Move farther in the arrow direction. Lift and try again.");return}
        if !step.intended && (motionMS ?? 0)<step.delayMS {
            interrupt(t,"Moved before the blue arrow. Wait for it before pointing.");return
        }
        record("observed","");advance(t)
    }
    private var travelOK:Bool {
        let dy=vertical*Double(step.sign)
        switch step.task {
        case "left":return left>=0.12 && left>abs(vertical)
        case "diagonal":return left>=0.07 && dy>=0.09
        default:return dy>=0.16 && dy>left
        }
    }
}
