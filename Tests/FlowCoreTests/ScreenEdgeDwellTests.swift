import CoreGraphics
import XCTest
import FlowCore

final class ScreenEdgeDwellTests: XCTestCase {
    private typealias Display = ScreenEdgeDwell.Display
    private let frame = CGRect(x:0,y:0,width:1200,height:900)
    private var standard: Display { Display(frame:frame,visible:frame) }

    private func hits(x: Double = 1199, y: Double = 450, screens: [Display]? = nil,
                      entry: Bool = true, interruption: Int = 0) -> [Int] {
        var dwell = ScreenEdgeDwell()
        return (0..<40).filter { i in
            let point = CGPoint(x:(entry && (i == 0 || i == 20)) ? x < 0 ? -600 : 600 : x,
                                y:y + (interruption == 6 && i == 10 ? 10 : 0))
            let event = i == 10 ? interruption : 0
            let delay = interruption == 5 && i >= 10 ? 1.0 : 0
            return dwell.step(at:Double(i)*0.05 + delay,point:point,displays:screens ?? [standard],
                              modifier:event != 1,dragging:event == 2,scrolling:event == 3,blocked:event == 4)
        }
    }

    func testMiddleThirdRequiresDwellThenInteriorReentry() {
        for x in [0.0,2,1199] {
            let triggers = hits(x:x)
            XCTAssertEqual(triggers.count,2)
            XCTAssertTrue(triggers.first.map { (14...15).contains($0) } ?? false)
            // The second interior entry is inside the default cooldown. A
            // second wait can only begin 500 ms after the first trigger.
            if let first = triggers.first, let second = triggers.last {
                XCTAssertTrue((23...25).contains(second - first))
            }
        }
        XCTAssertTrue(hits(entry:false).isEmpty)
        XCTAssertTrue(hits(x:1180).isEmpty)
    }

    func testGuardInterruptionsAndMotion() {
        // Releasing modifiers, dragging, scrolling, menus, a sampling gap,
        // and moving along the edge must all cancel the first attempt.
        for condition in 1...6 {
            let triggers = hits(interruption:condition)
            XCTAssertEqual(triggers.count,1)
            XCTAssertTrue(triggers.allSatisfy { $0 >= 34 })
        }
    }

    func testRejectCornersDockAndSharedEdges() {
        for y in [2.0,290,601,899] { XCTAssertTrue(hits(y:y).isEmpty) }
        let dock = Display(frame:frame,visible:CGRect(x:0,y:0,width:1110,height:900))
        XCTAssertTrue(hits(screens:[dock]).isEmpty)
        XCTAssertEqual(hits(x:0,screens:[dock]).count,2)
        let right = frame.offsetBy(dx:1200,dy:400)
        let other = Display(frame:right,visible:right)
        XCTAssertTrue(hits(screens:[standard,other]).isEmpty)
        XCTAssertEqual(hits(y:350,screens:[standard,other]).count,2)
    }

    private func simulated(_ settings:ScreenEdgeDwell.Settings, point:CGPoint,
                           layout:[Display], switched:[Display]? = nil) -> [Int] {
        var detector = ScreenEdgeDwell()
        return (0...45).filter { index in
            detector.step(at:Double(index)*0.05,
                          point:index == 0 ? CGPoint(x:point.x > 0 ? 600 : -600,y:point.y) : point,
                          displays:index >= 6 ? (switched ?? layout) : layout,
                          modifier:true,dragging:false,scrolling:false,blocked:false,settings:settings)
        }
    }

    func testChosenSideAreaAndDwellTimes() {
        for delay in ScreenEdgeDwell.Delay.allCases {
            for segment in ScreenEdgeDwell.Segment.allCases {
                var settings = ScreenEdgeDwell.Settings()
                settings.side = .right
                settings.segment = segment
                settings.delay = delay
                let y:CGFloat = segment == .upper ? 710 : segment == .middle ? 450 : 180
                let hits = simulated(settings,point:CGPoint(x:1199,y:y),layout:[standard])
                XCTAssertEqual(hits.count,1)
                if let first = hits.first {
                    XCTAssertTrue((delay.rawValue/50+1...delay.rawValue/50+2).contains(first))
                }
                for wrong in [CGPoint(x:1,y:y),CGPoint(x:1199,y:5),CGPoint(x:1199,y:895),
                              CGPoint(x:1199,y:segment == .middle ? 710:450)] {
                    XCTAssertTrue(simulated(settings,point:wrong,layout:[standard]).isEmpty)
                }
                settings.side = .left
                XCTAssertEqual(simulated(settings,point:CGPoint(x:1,y:y),layout:[standard]).count,1)
            }
        }
    }

    func testSpecificDisplayAndTopologyChangesNeverFallBack() {
        let left = frame.offsetBy(dx:-1200,dy:0)
        let main = Display(frame:frame,visible:frame,id:10)
        let other = Display(frame:left,visible:left,id:11)
        let replaced = Display(frame:frame,visible:frame,id:12)
        var settings = ScreenEdgeDwell.Settings()
        settings.displayID = 10
        let point = CGPoint(x:1199,y:450)
        XCTAssertEqual(simulated(settings,point:point,layout:[main,other]).count,1)
        XCTAssertTrue(simulated(settings,point:CGPoint(x:-1199,y:450),layout:[main,other]).isEmpty)
        XCTAssertTrue(simulated(settings,point:point,layout:[replaced]).isEmpty)
        XCTAssertTrue(simulated(settings,point:point,layout:[main,replaced]).isEmpty)
        XCTAssertTrue(simulated(settings,point:point,layout:[main],switched:[replaced]).isEmpty)
        XCTAssertTrue(simulated(settings,point:point,layout:[main],switched:[main,other]).isEmpty)
        XCTAssertTrue(simulated(settings,point:point,layout:[main,other],switched:[main]).isEmpty)
    }

    func testChangingTheDelayRequiresInteriorReentry() {
        var settings = ScreenEdgeDwell.Settings()
        var detector = ScreenEdgeDwell()
        for index in 0...40 {
            if index == 10 { settings.delay = .quick }
            XCTAssertFalse(detector.step(at:Double(index)*0.05,point:CGPoint(x:index == 0 ? 600:1199,y:450),
                                         displays:[standard],modifier:true,dragging:false,scrolling:false,
                                         blocked:false,settings:settings))
        }
    }

    func testStaggeredNeighboursCanCoverPartsOrAllOfOneSide() {
        let main = Display(frame:frame,visible:frame,id:1)
        let bottom = frame.offsetBy(dx:1200,dy:-450)
        let neighbour = Display(frame:bottom,visible:bottom,id:2)
        let top = frame.offsetBy(dx:1200,dy:450)
        let next = Display(frame:top,visible:top,id:3)
        var settings = ScreenEdgeDwell.Settings()
        settings.displayID = 1
        settings.side = .right
        let partial = [main,neighbour]
        XCTAssertEqual(ScreenEdgeDwell.availableSides(in:partial,settings:settings),[.right])
        for y in [430.0,450] {
            XCTAssertTrue(simulated(settings,point:CGPoint(x:1199,y:y),layout:partial).isEmpty)
        }
        XCTAssertEqual(simulated(settings,point:CGPoint(x:1199,y:451),layout:partial).count,1)
        let covered = partial + [next]
        XCTAssertTrue(ScreenEdgeDwell.availableSides(in:covered,settings:settings).isEmpty)
        settings.side = .either
        XCTAssertEqual(ScreenEdgeDwell.availableSides(in:covered,settings:settings),[.left])
        settings.displayID = nil
        XCTAssertEqual(ScreenEdgeDwell.availableSides(in:covered,settings:settings),[.left,.right])
    }

    func testPreviewRejectsMirrorsAndChecksDockAndArea() {
        var settings = ScreenEdgeDwell.Settings()
        XCTAssertTrue(ScreenEdgeDwell.availableSides(in:[standard,standard],settings:settings).isEmpty)
        let dock = Display(frame:frame,visible:CGRect(x:70,y:0,width:1130,height:900),id:1)
        let right = frame.offsetBy(dx:1200,dy:410)
        let screens = [dock,Display(frame:right,visible:right,id:2)]
        settings.displayID = 1
        settings.segment = .upper
        XCTAssertTrue(ScreenEdgeDwell.availableSides(in:screens,settings:settings).isEmpty)
        settings.segment = .lower
        XCTAssertEqual(ScreenEdgeDwell.availableSides(in:screens,settings:settings),[.right])
        settings.displayID = 9
        XCTAssertTrue(ScreenEdgeDwell.availableSides(in:screens,settings:settings).isEmpty)
    }

    func testDisplayWithNegativeOrigin() {
        let left = frame.offsetBy(dx:-1200,dy:0)
        let screens = [standard,Display(frame:left,visible:left)]
        XCTAssertEqual(hits(x:-1200,screens:screens).count,2)
        XCTAssertTrue(hits(x:-1,screens:screens).isEmpty)
        XCTAssertTrue(hits(x:0,screens:screens).isEmpty)
    }
}
