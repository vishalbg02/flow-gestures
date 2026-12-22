import Foundation

enum FieldPhase:String { case slides, ordinary, mouse, sleep, wake, finished }

struct FieldTrial {
    var phase=FieldPhase.slides
    var recoveryOf:String?
    var ordinarySeconds=0.0, touches=0, multiTouches=0, falseSlides=0, falseHolds=0
    var otherMoves=0, otherDrift=0.0, mouseOutcome="pending"
    var slept=false, woke=false
    private var single=false, multi=false
    private var lastTick:Double?
    var foregroundName:String {
        switch phase {
        case .slides: return "Slides"
        case .ordinary: return "Everyday movement"
        case .mouse: return "Mouse check"
        case .sleep,.wake: return "Sleep & wake"
        case .finished: return "Finished"
        }
    }
    static func app(_ completed:Int)->String {
        switch completed {
        case 2,3: return "Safari"
        case 4,5: return "TextEdit"
        default: return "Finder"
        }
    }
    var enoughInput:Bool {ordinarySeconds>=20 && touches>=5 && multiTouches>=1}
    mutating func tick(_ t:Double, valid:Bool) {
        if phase == .ordinary && valid,let previous=lastTick {
            ordinarySeconds+=max(0,min(0.1,t-previous))
        }
        lastTick=valid ? t:nil
    }
    mutating func observe(_ f:Sample, recognized:Bool, newlyHeld:Bool) {
        if f.down && !single {touches+=1}
        if f.count>1 && !multi {multiTouches+=1}
        if recognized {falseSlides+=1}
        if newlyHeld {falseHolds+=1}
        single=f.down;multi=f.count>1
    }
    mutating func systemSleep() {if phase == .sleep {slept=true}}
    mutating func systemWake() {
        if phase == .sleep && slept {woke=true;phase = .wake}
    }
    var report:[String:Any] {
        var value:[String:Any]=[
            "phase":phase.rawValue, "ordinarySeconds":ordinarySeconds,
            "singleStarts":touches,"multiStarts":multiTouches,
            "falseSlides":falseSlides,"wouldArm":falseHolds,
            "mouse":mouseOutcome,"otherMoves":otherMoves,"otherDrift":otherDrift,
            "systemSleep":slept,"systemWake":woke]
        if let id=recoveryOf {value["recoveryOf"]=id}
        return value
    }
}
