import Foundation

/// Measure a fixed fraction of the pad independently of reaction and lift time.
struct Pace {
    private var previous=0.0,position=0.0
    private(set) var start:Double?,finish:Double?
    var elapsedMS:Double? {
        guard let a=start,let b=finish,b>a else {return nil}
        return (b-a)*1000
    }
    var measured:String {
        guard let ms=elapsedMS else {return "unmeasured"}
        return ms<170 ? "fast":ms<450 ? "medium":"slow"
    }
    mutating func sample(time:Double,travel:Double) {
        defer {previous=time;position=travel}
        guard time>previous,travel>position else {return}
        func crossing(_ y:Double)->Double {
            previous+(time-previous)*(y-position)/(travel-position)
        }
        if start==nil && position<0.02 && travel>=0.02 {start=crossing(0.02)}
        if finish==nil && position<0.14 && travel>=0.14 {finish=crossing(0.14)}
    }
}

/// Local fingertip reference from stable, unpressed contact during initial holds.
/// Only the veto result and availability are persisted. No ellipse data on disk.
struct PalmGuard {
    private var calibration=[Double]()
    private var recent=[Double]()
    private var largeFrames=0
    private(set) var veto=false, hasSize=false, secondContact=false
    var calibrated:Bool {calibration.count>=12}
    mutating func begin() {
        recent.removeAll(keepingCapacity:true);largeFrames=0
        veto=false;hasSize=false;secondContact=false
    }
    mutating func receive(_ f:Sample,age:Double,button:Bool) {
        if f.count>1 {secondContact=true;veto=true}
        guard !veto,f.down,!button,let area=f.area else {return}
        hasSize=true
        if age>=0.05 && age<=0.19 {
            recent.append(area)
            if calibration.count<32 {calibration.append(area)}
        }
        guard calibrated else {return}
        let normal=calibration.sorted()[calibration.count/2]
        let initial=recent.isEmpty ? normal:recent.sorted()[recent.count/2]
        let wide=area>normal*2.4 || (area>normal*1.35 && area>initial*1.8)
        largeFrames=wide ? largeFrames+1:0
        if largeFrames>=2 {veto=true}
    }
}
