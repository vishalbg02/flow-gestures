import XCTest
@testable import Flow
@testable import FlowCore

final class PadAccessTests: XCTestCase {
    func testLevelStepsAndLimitsMatchConfiguredPrecision() {
        let config = Config()
        for precise in [false,true] {
            let volume = PadPreview(match:config.resolve(.right,app:"*"),precise:precise)
            let brightness = PadPreview(match:config.resolve(.left,app:"*"),precise:precise)
            let step = 1.0 / (precise ? 64 : 16)
            XCTAssertEqual(volume.step(from:0.68,increasing:true),0.68 + step)
            XCTAssertEqual(brightness.step(from:0.82,increasing:false),0.82 - step)
            XCTAssertEqual(volume.step(from:0,increasing:false),0)
            XCTAssertEqual(brightness.step(from:0.05,increasing:false),0.05)
            XCTAssertEqual(brightness.step(from:0.999,increasing:true),1)
        }
    }

    func testEachStepSelectsOneToolFromTheResolvedProfile() throws {
        let config = Config()
        for (edge, app) in [(Trigger.top,"*"),(.right,"com.apple.Safari")] {
            let match = config.resolve(edge,app:app)
            let preview = PadPreview(match:match,precise:false)
            var value = 0.0
            for tool in match.tools {
                XCTAssertEqual(Studio.readout(match,level:value),tool.title)
                value = try XCTUnwrap(preview.step(from:value,increasing:true))
            }
            XCTAssertEqual(Studio.readout(match,level:value),match.tools.last?.title)
            value = try XCTUnwrap(preview.step(from:1,increasing:false))
            XCTAssertEqual(Studio.readout(match,level:value),match.tools.dropLast().last?.title)
            XCTAssertEqual(preview.step(from:0,increasing:false),0)
        }
    }

    func testTrackChoiceMovesOneBandAndRespectsReversedReadout() throws {
        let match = Config().resolve(.bottom,app:"*")
        let preview = PadPreview(match:match,precise:true)
        let next = try XCTUnwrap(preview.step(from:0.38,increasing:true))
        XCTAssertEqual(Studio.readout(match,level:next),"Next")
        XCTAssertEqual(Studio.readout(match,level:next,reverse:true),"Previous")
        let center = try XCTUnwrap(preview.step(from:0.63,increasing:false))
        XCTAssertEqual(Studio.readout(match,level:center),"Now playing")
        let previous = try XCTUnwrap(preview.step(from:0.62,increasing:false))
        XCTAssertEqual(Studio.readout(match,level:previous),"Previous")
    }

    func testZoomChangesVisiblePercentageWithoutLeavingRange() throws {
        var config = Config()
        config.update(.right,app:"*",action:.zoom)
        let preview = PadPreview(match:config.resolve(.right,app:"*"),precise:true)
        let level = try XCTUnwrap(preview.step(from:0.5,increasing:true))
        XCTAssertEqual(Studio.readout(preview.match,level:level),"128%")
        XCTAssertEqual(preview.step(from:0,increasing:false),0)
        XCTAssertEqual(preview.step(from:1,increasing:true),1)
    }

    func testInactiveAndNonSlideActionsDoNotOfferAdjustment() {
        var config = Config()
        config.update(.left,app:"*",action:.off)
        config.profiles[1].excluded = true
        for match in [config.resolve(.left,app:"*"),config.resolve(.right,app:"com.apple.Safari"),
                      config.resolve(.right,app:"*",paused:true),config.resolve(.corner,app:"*"),
                      config.resolve(.media,app:"*")] {
            let preview = PadPreview(match:match,precise:false)
            XCTAssertFalse(preview.adjustable)
            XCTAssertNil(preview.step(from:0.5,increasing:true))
            XCTAssertNil(preview.step(from:0.5,increasing:false))
        }
    }
}
