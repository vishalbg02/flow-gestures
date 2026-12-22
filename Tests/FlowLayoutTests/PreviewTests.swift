#if DEBUG
import XCTest
import FlowCore
@testable import Flow

final class PreviewTests: XCTestCase {
    let upward = [Frame(1,0.93,0.45),Frame(1.04,0.93,0.53),Frame(1.08,0.93,0.69),Frame(1.1,0,0,count:0)]

    func testPhysicalPreviewUsesSelectedTurnRule() async {
        await MainActor.run {
            var config = Config()
            config.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
            for path in Movement.allCases {
                let session = Session()
                session.previewFixture(path.frames(edge:.right,up:true,config:config),edge:.right,config:config,app:"*",pressedAt:nil)
                XCTAssertEqual(session.count,path == .turn ? 1 : 0)
                XCTAssertEqual(session.level > 0.5,path == .turn)
                XCTAssertFalse(session.capturing)
            }
        }
    }

    func testFreshAndOldPress() async {
        await MainActor.run {
            let active = Session()
            active.previewFixture(upward,edge:.right,config:Config(),app:"*",pressedAt:0.84)
            XCTAssertEqual(active.count,1)
            XCTAssertEqual(active.trigger,.right)
            XCTAssertGreaterThan(active.level,0.5)
            XCTAssertTrue(active.result.contains("Volume"))
            XCTAssertNil(active.point)
            XCTAssertFalse(active.running)
            let stale = Session()
            stale.previewFixture(upward,edge:.right,config:Config(),app:"*",pressedAt:0.1)
            XCTAssertEqual(stale.count,0)
            XCTAssertEqual(stale.level,0.5)
            XCTAssertTrue(stale.result.contains("Blocked"))
        }
    }
    func testSelectedEdgeAndContext() async {
        await MainActor.run {
            let wrong = Session()
            wrong.previewFixture(upward,edge:.left,config:Config(),app:"*",pressedAt:0.92)
            XCTAssertEqual(wrong.count,0)
            let safari = Session()
            safari.previewFixture(upward,edge:.right,config:Config(),app:"com.apple.Safari",pressedAt:0.92)
            XCTAssertTrue(safari.result.contains("Quick Tools"))
            XCTAssertEqual(safari.count,1)
            var custom = Config()
            custom.update(.right,app:"*",action:.zoom,tuning:Tuning(key:nil,fresh:false,gain:1))
            let zoom = Session()
            zoom.previewFixture(upward,edge:.right,config:custom,app:"*",pressedAt:nil)
            XCTAssertTrue(zoom.result.contains("Zoom"))
            XCTAssertEqual(zoom.count,1)
        }
    }
}
#endif
