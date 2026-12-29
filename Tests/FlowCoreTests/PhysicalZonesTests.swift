import XCTest
@testable import FlowCore

final class PhysicalZonesTests: XCTestCase {
    func testOwnershipTracksDetectorIncludingTiesAndExcludedCorners() {
        var config = Config()
        let detector = Recognizer()
        for excluded in [false,true] {
            config.excludeCorners = excluded
            for width in [0.06,0.12,0.20] {
                config.width = width
                config.start = 0.10
                config.end = 0.93
                let zones = PhysicalZones(config,app:"*")
                let probes = [0,0.04,width/2,width,0.25,0.5,0.75,1-width,0.97,1]
                for x in probes {
                    for y in probes {
                        XCTAssertEqual(zones.start(x:x,y:y)?.owner,detector.zone(Frame(0,x,y),config))
                    }
                }
                XCTAssertEqual(zones.start(x:1-width,y:1-width)?.tap,.corner)
                XCTAssertNil(zones.start(x:0.01,y:0.02)) // nearest side outside the segment
            }
        }
    }

    func testDisabledAndExcludedAssignmentsNeverFallThrough() {
        var config = Config()
        let app = config.profiles[1].id
        config.update(.corner,app:app,action:.off)
        config.update(.bottom,app:app,action:.off)
        var zones = PhysicalZones(config,app:app)
        XCTAssertEqual(zones.start(x:0.99,y:0.99)?.owner,.right,"A corner without a double tap belongs to its edge")
        XCTAssertNil(zones.start(x:0.99,y:0.99)?.tap)
        XCTAssertEqual(zones.start(x:0.5,y:0.02)?.slide,false)
        XCTAssertEqual(zones.start(x:0.5,y:0.02)?.tap,.media)
        XCTAssertEqual(zones.action(.media),.play)
        config.profiles[1].excluded = true
        zones = PhysicalZones(config,app:app)
        XCTAssertNil(zones.sideLimits(.left))
        XCTAssertNil(zones.start(x:0.5,y:0.02)?.tap)
        XCTAssertEqual(zones.start(x:0.5,y:0.99)?.slide,false)
    }

    func testTurnBoundariesAndIndependentBottomTap() {
        var config = Config()
        let mode = Tuning(key:.option,fresh:true,gain:1,inward:true)
        config.update(.bottom,app:"*",tuning:.bottomCenter(from:mode))
        config.update(.top,app:"*",tuning:mode)
        let zones = PhysicalZones(config,app:config.profiles[1].id)
        for x in [0.25,0.75] {
            XCTAssertEqual(zones.start(x:x,y:0.98)?.slide,true)
            XCTAssertEqual(zones.start(x:x,y:0.06)?.slide,false)
            XCTAssertEqual(zones.start(x:x,y:0.06)?.tap,.media)
        }
        for x in [0.15,0.85] {
            XCTAssertEqual(zones.start(x:x,y:0.98)?.slide,true)
        }
        for x in [(0.15).nextDown,(0.85).nextUp] {
            XCTAssertEqual(zones.start(x:x,y:0.98)?.slide,false)
        }
        for x in [1.0/3,2.0/3] {
            XCTAssertEqual(zones.start(x:x,y:0.06)?.slide,true)
            XCTAssertEqual(zones.start(x:x,y:(0.06).nextUp)?.slide,false)
            XCTAssertEqual(zones.start(x:x,y:(0.06).nextUp)?.tap,.media)
        }
        for x in [(1.0/3).nextDown,(2.0/3).nextUp] {
            XCTAssertEqual(zones.start(x:x,y:0.01)?.slide,false)
        }
    }

    func testACornerTapWithTheSameKeyCoversTheUpperBand() {
        var config = Config()
        config.start = 0.85
        config.width = 0.20
        var free = config
        free.update(.corner,app:"*",action:.off)
        XCTAssertEqual(PhysicalZones(free,app:"*").sideLimits(.right),0.85...1)
        let zones = PhysicalZones(config,app:"*")
        XCTAssertNil(config.error)
        XCTAssertNil(zones.sideLimits(.right))
        XCTAssertEqual(zones.twoWayLimits(.left),0.85...0.88)
        // Without the key, the same slide belongs to the edge again.
        let slide = Movement.straight.frames(edge:.right,up:false,config:config)
        XCTAssertNotNil(Movement.match(slide,edge:.right,config:config,turn:false))
        config.update(.corner,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
        XCTAssertNil(Movement.match(slide,edge:.right,config:config,turn:false))
        config.excludeCorners = true
        XCTAssertNil(PhysicalZones(config,app:"*").sideLimits(.left))
        XCTAssertNotNil(config.error)
    }

    func testBothDirectionsFromShortSegmentsSurviveLift() throws {
        for low in [0.0,0.10,0.75,0.85] {
            for exclude in [true,false] {
                for turn in [true,false] {
                    var config = Config()
                    config.start = low
                    config.end = low + 0.15
                    config.excludeCorners = exclude
                    config.width = 0.12
                    XCTAssertNil(config.error)
                    for edge in [Trigger.left,.right] {
                        config.update(edge,app:"*",action:.brightness,tuning:Tuning(key:nil,fresh:false,gain:1,inward:turn))
                        let zones = PhysicalZones(config,app:"*")
                        let band = try XCTUnwrap(zones.twoWayLimits(edge))
                        let y = (band.lowerBound + band.upperBound)/2
                        let x = edge == .left ? 0.03 : 0.97
                        XCTAssertEqual(zones.start(x:x,y:y)?.slide,true)
                        for direction in [-1.0,1.0] {
                            var router = LiveRouter()
                            let pivot = turn ? (edge == .left ? 0.11 : 0.89) : x
                            let distance = direction * zones.mode(edge).minimumSlide(edge)
                            for frame in [Frame(0,x,y), Frame(0.03,pivot,y), Frame(0.06,pivot,y+distance)] {
                                XCTAssertNil(router.receive(frame,config:config,app:"*",current:.clear))
                            }
                            let proposal = router.receive(Frame(0.08,0,0,count:0),config:config,app:"*",current:.clear)
                            guard case .brightness(let delta) = proposal else { return XCTFail(router.reason) }
                            XCTAssertEqual(router.matched,edge)
                            XCTAssertEqual(delta.sign,direction.sign)
                        }
                    }
                }
            }
        }
    }
}
