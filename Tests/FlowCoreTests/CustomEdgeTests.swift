import XCTest
import FlowCore

final class CustomEdgeTests:XCTestCase {
    typealias Dwell = ScreenEdgeDwell
    private let frame = CGRect(x:-1200,y:-420,width:1200,height:1000)
    private var screen:Dwell.Display { .init(frame:frame,visible:frame,id:8) }

    func testZonesStartFromTopAndKeepCornersClear() throws {
        XCTAssertNil(Dwell.Zone(start:.max,end:.max))
        XCTAssertNil(Dwell.Zone(start:9,end:20))
        XCTAssertNil(Dwell.Zone(start:75,end:91))
        XCTAssertNil(Dwell.Zone(start:33,end:42))
        XCTAssertNotNil(Dwell.Zone(start:80,end:90))
        var settings = Dwell.Settings()
        settings.custom = try XCTUnwrap(Dwell.Zone(start:15,end:40))
        settings.side = .right
        XCTAssertEqual(Dwell.spans(on:screen,side:.right,displays:[screen],settings:settings),[180...430])
        XCTAssertEqual(Dwell.spans(on:screen,side:.left,displays:[screen],settings:settings),[])
        let frame = CGRect(x:0,y:290,width:300,height:200)
        let other = Dwell.Display(frame:frame,visible:frame,id:9)
        let spans = Dwell.spans(on:screen,side:.right,displays:[screen,other],settings:settings)
        XCTAssertEqual(spans,[180...CGFloat(290).nextDown])
        for y:CGFloat in [179,180,240,289,290,430,431] {
            var detector = Dwell()
            let hits = (0...20).filter { i in
                detector.step(at:Double(i)*0.05,point:CGPoint(x:i == 0 ? -600:-1,y:y),
                              displays:[screen,other],modifier:true,dragging:false,
                              scrolling:false,blocked:false,settings:settings)
            }
            XCTAssertEqual(!hits.isEmpty,spans.contains { $0.contains(y) })
        }
    }

    func testAmbiguousOrNonfiniteNeighboursDisablePreviewAndDwellTogether() {
        let frame = CGRect(x:0,y:-420,width:600,height:1000)
        let neighbour = Dwell.Display(frame:frame,visible:frame,id:3)
        let malformed = Dwell.Display(frame:CGRect.null,visible:CGRect.null,id:10)
        for displays in [[screen,neighbour,neighbour],[screen,malformed]] {
            let settings = Dwell.Settings()
            XCTAssertTrue(Dwell.availableSides(in:displays,settings:settings).isEmpty)
            XCTAssertTrue(Dwell.spans(on:screen,side:.left,displays:displays,settings:settings).isEmpty)
            var detector = Dwell()
            for i in 0...30 {
                XCTAssertFalse(detector.step(at:Double(i)*0.05,point:CGPoint(x:i == 0 ? -600:-1200,y:80),
                                             displays:displays,modifier:true,dragging:false,scrolling:false,blocked:false))
            }
        }
    }

    func testInvalidTimingAndExactFourPointEdges() {
        for invalid in [100,149,151,1499,1550] { XCTAssertNil(Dwell.Delay(rawValue:invalid)) }
        XCTAssertEqual(Dwell.Delay.allCases.count,28)
        for x:CGFloat in [-1200,-1197,-1196,-5,-4,-1] {
            var detector = Dwell()
            let hits = (0...25).filter { i in
                detector.step(at:Double(i)*0.05,point:CGPoint(x:i == 0 ? -600:x,y:80),displays:[screen],
                              modifier:true,dragging:false,scrolling:false,blocked:false)
            }
            XCTAssertEqual(hits.count,(x == -1196 || x == -5) ? 0 : 1)
        }
        for invalid in [-50,13,3001,.max] {
            var settings = Dwell.Settings()
            settings.cooldownMS = invalid
            XCTAssertTrue(Dwell.availableSides(in:[screen],settings:settings).isEmpty)
        }
    }

    func testCooldownRequiresACompleteNewDwellEvenAfterFocusOrKeyChanges() throws {
        var settings = Dwell.Settings()
        settings.delay = try XCTUnwrap(Dwell.Delay(rawValue:150))
        for cooldown in stride(from:0,through:3000,by:50) {
            settings.cooldownMS = cooldown
            var detector = Dwell()
            var hits = [Double]()
            for i in 0...85 {
                let time = Double(i)*0.05
                if i == 7 { detector.cancel() }
                let retreat = i == 0 || i == 9
                if detector.step(at:time,point:CGPoint(x:retreat ? -600:-1,y:90),displays:[screen],
                                 modifier:i != 8,dragging:false,scrolling:false,blocked:false,settings:settings) {
                    hits.append(time)
                }
            }
            XCTAssertEqual(hits.count,2)
            if hits.count == 2 {
                XCTAssertGreaterThanOrEqual(hits[1]-hits[0]+1e-9,Double(cooldown+150)/1000)
                XCTAssertLessThan(hits[1],max(0.50,hits[0]+Double(cooldown)/1000)+0.26)
            }
        }
    }
}
