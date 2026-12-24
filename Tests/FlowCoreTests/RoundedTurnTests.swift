import XCTest
@testable import FlowCore

final class RoundedTurnTests:XCTestCase {
    private typealias Point = (Double,Double)
    private func run(_ path:[Point], side:Trigger, sign:Double, fault:Int? = nil) -> LiveRouter {
        var config = Config(), router = LiveRouter()
        config.update(side,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        for (i,p) in path.enumerated() {
            let x = side == .right ? 0.96-p.0 : 0.04+p.0
            let frame = Frame(Double(i)*0.008,x,0.5+sign*p.1,count:i == fault ? 2:1)
            XCTAssertNil(router.receive(frame,config:config,app:"*",current:.clear,soundEnabled:true))
        }
        _ = router.receive(Frame(Double(path.count)*0.008,0,0,count:0),config:config,app:"*",current:.clear,soundEnabled:true)
        return router
    }
    func testRoundedTurnsRequireASeparateApproachAndLift() {
        let paths:[[Point]] = [
            [(0,0),(0.014,0.001),(0.027,0.009),(0.042,0.019),(0.053,0.033),(0.064,0.054),(0.071,0.075),(0.075,0.093),(0.078,0.220)],
            [(0,0),(0.015,0.002),(0.024,0.003),(0.035,0.015),(0.045,0.025),(0.057,0.047),(0.061,0.085),(0.062,0.222)],
            [(0,0),(0.020,0.003),(0.036,0.012),(0.048,0.028),(0.056,0.049),(0.060,0.077),(0.060,0.16)],
            [(0,0),(0.040,0.006),(0.072,0.024),(0.096,0.054),(0.112,0.096),(0.119,0.15),(0.120,0.25)]
        ]
        for edge in [Trigger.left,.right] {
            for sign in [1.0,-1.0] {
                for path in paths {
                    let router = run(path,side:edge,sign:sign)
                    XCTAssertEqual(router.matched,edge)
                    XCTAssertEqual(router.travel > 0, sign > 0)
                    for i in path.indices {
                        XCTAssertNil(run(path,side:edge,sign:sign,fault:i).matched)
                    }
                }
            }
        }
    }

    func testShortLeadVerticalFirstDragsAndReturningDriftStayBlocked() {
        let blocked:[[Point]] = [
            [(0,0),(0.028,0.0135),(0.060,0.049),(0.06,0.25)],
            [(0,0),(0.027,0.009),(0.061,0.042),(0.061,0.26)],
            [(0,0),(0.028,-0.010),(0.059,0.045),(0.059,0.26)],
            [(0,0),(0,0.045),(0.04,0.01),(0.06,0.05),(0.06,0.22)],
            [(0,0),(0.02,0.02),(0.04,0.035),(0.06,0.05),(0.06,0.25)],
            [(0,0),(0.036,0.01),(0.050,0.045),(0.054,0.055),(0.054,0.29)],
            [(0,0),(0.036,0.01),(0.056,0.049),(0.060,0.122)],
            [(0,0),(0.036,0.01),(0.056,0.049),(0.060,0.19),(0.118,0.22),(0.06,0.27)],
            [(0,0),(0.035,0.01),(0.06,0.052),(0.15,0.070),(0.06,0.22)],
            [(0,0),(0.035,0.01),(0.061,0.16),(0.061,0.25)]
        ]
        for edge in [Trigger.left,.right] {
            for sign in [1.0,-1.0] {
                for path in blocked {
                    XCTAssertNil(run(path,side:edge,sign:sign).matched)
                }
            }
        }
    }

    func testWideAndSparselySampledSideBendsStillRequireSeparateLegs() {
        let wide:[Point] = [(0,0),(0.029,0.004),(0.044,0.008),(0.059,0.021),(0.074,0.034),
                            (0.085,0.051),(0.094,0.063),(0.104,0.084),(0.121,0.18),(0.121,0.247)]
        let sparse:[Point] = [(0,0),(0.045,0.012),(0.051,0.026),(0.059,0.069),(0.061,0.21)]
        let blocked:[[Point]] = [
            // Did not reach the required depth before the end of the bend.
            [(0,0),(0.045,0.012),(0.05,0.026),(0.0551,0.069),(0.061,0.21)],
            // No observed lead or an implausible gap across the bend.
            [(0,0),(0.051,0.026),(0.059,0.069),(0.061,0.21)],
            [(0,0),(0.045,0.012),(0.051,0.026),(0.059,0.085),(0.061,0.21)],
            // The corridor must freeze across subsequent travel and reversal.
            Array(wide.prefix(7)) + [(0.134,0.11),(0.121,0.247)],
            Array(wide.prefix(7)) + [(0.112,0.12),(0.137,0.18),(0.121,0.247)]
        ]
        for edge in [Trigger.left,.right] {
            for sign in [1.0,-1.0] {
                for path in [wide,sparse] {
                    let router = run(path,side:edge,sign:sign)
                    XCTAssertEqual(router.matched,edge)
                    XCTAssertEqual(router.travel > 0,sign > 0)
                    for i in path.indices {
                        XCTAssertNil(run(path,side:edge,sign:sign,fault:i).matched)
                    }
                }
                for path in blocked { XCTAssertNil(run(path,side:edge,sign:sign).matched) }
            }
        }
    }

    func testSparseLeadRequiresMeasuredApproachAndSeparateLeg() {
        let sparse:[Point] = [(0,0),(0.018,0.002),(0.023,0.005),(0.038,0.019),
                              (0.050,0.033),(0.057,0.049),(0.063,0.07),(0.064,0.23)]
        let blocked:[[Point]] = [
            // A single diagonal, a missed start, a reversal or a large gap is insufficient.
            [(0,0),(0.023,0.014),(0.038,0.022),(0.057,0.049),(0.063,0.23)],
            [(0,0),(0.038,0.019),(0.057,0.049),(0.063,0.23)],
            [(0,0),(0.023,-0.005),(0.038,0.019),(0.057,0.049),(0.063,0.23)],
            [(0,0),(0.014,0.003),(0.045,0.023),(0.057,0.049),(0.063,0.23)],
            [(0,0),(0.023,0.005),(0.038,0.032),(0.057,0.049),(0.063,0.23)],
            // Missing required depth or a separate final slide.
            Array(sparse.prefix(5)) + [(0.054,0.06),(0.054,0.23)],
            Array(sparse.prefix(7)) + [(0.064,0.11)]
        ]
        for edge in [Trigger.left,.right] {
            for sign in [1.0,-1.0] {
                let result = run(sparse,side:edge,sign:sign)
                XCTAssertEqual(result.matched,edge)
                XCTAssertEqual(result.travel > 0,sign > 0)
                for i in sparse.indices {
                    XCTAssertNil(run(sparse,side:edge,sign:sign,fault:i).matched)
                }
                for path in blocked { XCTAssertNil(run(path,side:edge,sign:sign).matched) }
            }
        }
    }

    func testNearDiagonalBendNeedsOneDecisiveVerticalSample() {
        // Reduced from the two misses in CheckTurnVariants, seeds 282571 and 451006.
        let first:[Point] = [(0,0),(0.02027,0.00253),(0.03590,0.01367),(0.04662,0.02196),
                             (0.06262,0.04032),(0.07422,0.06611),(0.08001,0.08758),(0.08545,0.30214)]
        let second:[Point] = [(0,0),(0.01848,0.00172),(0.04156,0.01023),(0.05359,0.02181),
                              (0.07347,0.04115),(0.08307,0.06146),(0.09308,0.09058),(0.10084,0.31897)]
        for edge in [Trigger.left,.right] {
            for sign in [1.0,-1.0] {
                for path in [first,second] {
                    let result = run(path,side:edge,sign:sign)
                    XCTAssertEqual(result.matched,edge)
                    XCTAssertEqual(result.travel > 0,sign > 0)
                    for i in path.indices {
                        XCTAssertNil(run(path,side:edge,sign:sign,fault:i).matched)
                    }
                    let prefix = Array(path.prefix(5))
                    let (x,y) = prefix[4]
                    let end:Point = (x,0.23)
                    var retreat = path
                    retreat.insert(contentsOf:[(0.047,0.029),(0.020,0.005)],at:3)
                    XCTAssertNil(run(retreat,side:edge,sign:sign).matched)
                    var dense = path
                    dense.insert(((x+path[5].0)/2,(y+path[5].1)/2),at:5)
                    XCTAssertEqual(run(dense,side:edge,sign:sign).matched,edge)
                    let invalid:[[Point]] = [
                        prefix, Array(path.prefix(6)),                  // no separate slide
                        prefix + [end],                                // gap across the confirmation
                        prefix + [(x,y-0.02),end],                     // reversal
                        prefix + [(x-0.01,y+0.03),end],                // outward drift
                        prefix + [(x+0.02,y+0.02),path[5],end],        // late bend
                        prefix + [(x+0.001,y+0.002),path[5],end],      // stationary jitter
                        Array(path.prefix(6)) + [(x+0.07,0.14),end]   // left the corridor
                    ]
                    for blocked in invalid {
                        XCTAssertNil(run(blocked,side:edge,sign:sign).matched)
                    }
                }
            }
        }
    }

    func testSparseFullArcsNeedAnInwardLeadAndASeparateSlide() {
        // A 10 mm arc with the first sample just short of the lead mark,
        // and a longer bend which requires a confirming change of direction.
        let short:[Point] = [(0,0),(0.0248,0.0063),(0.0473,0.0247),(0.0653,0.0533),
                             (0.0772,0.0897),(0.082,0.1302),(0.082,0.26)]
        let curved:[Point] = [(0,0),(0.0275,0.0068),(0.0523,0.0232),(0.0741,0.0477),
                              (0.0929,0.0796),(0.1078,0.1183),(0.117,0.1626),(0.118,0.28)]
        for edge in [Trigger.left,.right] {
            for sign in [1.0,-1.0] {
                for path in [short,curved] {
                    let result = run(path,side:edge,sign:sign)
                    XCTAssertEqual(result.matched,edge)
                    XCTAssertGreaterThan(result.travel * sign,0)
                    for i in path.indices {
                        XCTAssertNil(run(path,side:edge,sign:sign,fault:i).matched)
                    }
                    var gap = path
                    gap.remove(at:2)
                    XCTAssertNil(run(gap,side:edge,sign:sign).matched)
                    XCTAssertNil(run(Array(path.prefix(5)),side:edge,sign:sign).matched)
                }
                let pending = Array(curved.prefix(4))
                for step:Point in [(0.092,0.061),(0.064,0.069),(0.080,0.035),(0.075,0.049),(0.08,0.15)] {
                    let interrupted = pending + [step,(0.10,0.12),(0.105,0.27)]
                    XCTAssertNil(run(interrupted,side:edge,sign:sign).matched)
                }
            }
        }
    }

    func testStraightPointingAndDiagonalsAcrossSpeeds() {
        var total = 0
        for side in [Trigger.left,.right] {
            for sign in [-1.0,1.0] {
                for count in [4,12,37,80] {
                    for depth in stride(from:0,through:180,by:5) {
                        for height in [130,155,190,250,360] {
                            let path:[Point] = (0...count).map { i in
                                let t = Double(i)/Double(count)
                                return (Double(depth)*0.001*t, Double(height)*0.001*t)
                            }
                            XCTAssertNil(run(path,side:side,sign:sign).matched)
                            total += 1
                        }
                    }
                }
            }
        }
        XCTAssertEqual(total,2960)
    }
}
