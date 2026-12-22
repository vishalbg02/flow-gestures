import XCTest
@testable import FlowCore

final class TurnPracticeTests: XCTestCase {
    private var config:Config {
        var c = Config()
        c.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        return c
    }

    func testOldResultsCarryNoGuessedCauses() throws {
        let text = #"{"completed":"2026-12-21T13:23:00Z","edge":"Right edge","upAttempts":3,"downAttempts":2}"#
        let old = try XCTUnwrap(TurnSummary.read(Data(text.utf8)))
        XCTAssertEqual(old.upAttempts,3)
        XCTAssertEqual(old.downAttempts,2)
        XCTAssertNil(old.upRetries)
        XCTAssertNil(old.downRetries)
        XCTAssertNil(TurnSummary.read(Data(text.replacingOccurrences(of:"Right edge",with:"Bottom edge").utf8)))
        XCTAssertNil(TurnSummary.read(Data(text.replacingOccurrences(of:"\":3",with:"\":0").utf8)))
        XCTAssertNil(TurnSummary.read(Data(repeating:65,count:9000)))
    }

    func testRetrySummaryOnlyIncludesCountsAndContext() throws {
        let record = TurnSummary(edge:.left,up:["offEdge":1,"key":2],down:[:])
        let data = try record.encoded()
        let copy = try XCTUnwrap(TurnSummary.read(data))
        XCTAssertEqual(copy.upAttempts,4)
        XCTAssertEqual(copy.downAttempts,1)
        XCTAssertEqual(copy.upRetries,record.upRetries)
        let text = String(decoding:data,as:UTF8.self)
        let values = try XCTUnwrap(try JSONSerialization.jsonObject(with:data) as? [String:Any])
        XCTAssertEqual(Set(values.keys),Set(["completed","edge","upAttempts","downAttempts","upRetries","downRetries"]))
        XCTAssertNil(TurnSummary.read(Data(text.replacingOccurrences(of:"offEdge",with:"unrecognized").utf8)))
        XCTAssertNil(TurnSummary.read(Data(text.replacingOccurrences(of:"\"upAttempts\":4",with:"\"upAttempts\":2").utf8)))
    }

    func testSameTurnAcrossActualRuleTypes() {
        for up in [true,false] {
            let c = config
            let rows = TurnPreview.simulate(c,edge:.right,up:up)
            XCTAssertEqual(rows.count,c.profiles.count)
            for i in [0,3] {
                guard case .volume(let amount) = rows[i].proposal else { return XCTFail("Missing volume") }
                XCTAssertEqual(amount > 0,up)
            }
            for i in [1,2] { XCTAssertEqual(rows[i].proposal,.tools(c.resolve(.right,app:rows[i].id))) }
            XCTAssertEqual(rows[4].proposal,.media(up ? .next:.previous))
        }
    }

    func testEdgeOverridePauseReverseAndPin() {
        var c = config
        c.profiles[3].excluded = true
        c.reverse = true
        c.update(.right,app:c.profiles[2].id,tuning:Tuning(key:.option,fresh:true,gain:1))
        let rows = TurnPreview.simulate(c,edge:.right,up:true)
        XCTAssertNil(rows[2].proposal)
        XCTAssertTrue(rows[2].note.contains("Option"))
        XCTAssertNil(rows[3].proposal)
        XCTAssertEqual(rows[4].proposal,.media(.previous))
        let pinned = TurnPreview.simulate(c,edge:.right,up:true,pinned:c.profiles[4].id)
        XCTAssertEqual(pinned[0].proposal,.media(.previous))
        XCTAssertNil(pinned[3].proposal)
        XCTAssertTrue(TurnPreview.simulate(c,edge:.right,up:false,paused:true).allSatisfy{$0.proposal == nil})
        XCTAssertTrue(TurnPreview.simulate(c,edge:.bottom,up:true).isEmpty)
        c.flip = true
        c.update(.left,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        guard case .brightness(let value) = TurnPreview.simulate(c,edge:.left,up:true)[0].proposal else {
            return XCTFail("Missing brightness")
        }
        XCTAssertLessThan(value,0)
    }

    // Vary the amount of overlap between the two legs using a quadratic bend.
    // Check the teaching distance with no changes to the live thresholds.
    func testCurvedExamplesAtGuideDistance() {
        var count = 0
        for right in [true,false] {
            let edge:Trigger = right ? .right:.left
            var c = config
            c.update(edge,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
            for sign in [-1.0,1.0] {
                for height in [0.16,0.20,0.25] {
                    for curve in [0.0,0.25,0.5,0.75,1.0] {
                        for samples in [12,24,48,96] {
                            var router = LiveRouter()
                            for i in 0...samples {
                                let t = Double(i)/Double(samples)
                                let start = 0.30*(1-curve), end = 0.30+0.15*curve
                                let u = curve == 0 ? 0 : min(1,max(0,(t-start)/(end-start)))
                                let dx = 0.08*(t < start ? t/0.30 : 1-curve*(1-u)*(1-u))
                                let h = curve*min(0.12,0.70*height)
                                let dy = t < end ? h*u*u : h+(height-h)*(t-end)/(1-end)
                                let f = Frame(1+Double(i)*0.008,right ? 0.965-dx : 0.035+dx,0.5+sign*dy)
                                XCTAssertNil(router.receive(f,config:c,app:"*",current:.clear,soundEnabled:true))
                            }
                            let lift = Frame(1+Double(samples+1)*0.008,0,0,count:0)
                            XCTAssertNotNil(router.receive(lift,config:c,app:"*",current:.clear,soundEnabled:true))
                            XCTAssertEqual(router.matched,edge)
                            XCTAssertEqual(router.travel > 0,sign > 0)
                            count += 1
                        }
                    }
                }
            }
        }
        XCTAssertEqual(count,240)
    }
}
