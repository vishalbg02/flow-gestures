import XCTest
import FlowCore
@testable import Flow

final class ControlsTests: XCTestCase {
    func testPracticeAndEditorPreventLiveStart() async {
        await MainActor.run {
            let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
            XCTAssertFalse(m.live)
            m.runtime.running = true
            m.enableLive()
            XCTAssertFalse(m.live)
            m.runtime.running = false
            m.edit(tools:true)
            m.enableLive()
            XCTAssertFalse(m.live)
            XCTAssertEqual(m.editorTab,1)
            m.draft = nil
            XCTAssertEqual(m.editorTab,0)
            m.paused = true
            m.enableLive()
            XCTAssertFalse(m.live)
        }
    }
    func testPinAndPauseResetToolsWithoutChangingSettings() async {
        await MainActor.run {
            let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
            let old = m.config
            m.pinned = "com.apple.Safari"
            let rule = m.config.resolve(.shortcut,app:"com.apple.finder",pinned:m.pinned)
            XCTAssertEqual(rule.tools.map(\.title),["Notes","Calculator"])
            m.picker = rule
            m.togglePause()
            XCTAssertNil(m.picker)
            XCTAssertEqual(m.config,old)
            XCTAssertFalse(m.live)
        }
    }
    func testLegacyShortcutAndTurnCaption() async {
        var c = Config()
        c.update(.bottom,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
        XCTAssertEqual(LiveRoute(.media,config:c,app:"*",pinned:nil).instruction,"Tap twice")
        XCTAssertEqual(LiveRoute(.bottom,config:c,app:"*",pinned:nil).instruction,"Slide only")
    }
}
