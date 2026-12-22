import XCTest
import SwiftUI
@testable import Flow
import FlowCore

final class SessionRehearsalTests:XCTestCase {
    private func check(_ scope:SessionScope) async throws -> SessionRehearsal {
        let result = await SessionRehearsal.run(scope)
        return try XCTUnwrap(result)
    }

    @MainActor func testFactoryUsesRehearsedTurnsWithoutMigratingSavedSlides() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:file) }
        let fresh = Workspace(file:file)
        XCTAssertEqual(fresh.config,Config.factory)
        XCTAssertEqual(fresh.config,SetupTurns.check(Config())?.preview)
        XCTAssertFalse(fresh.live || fresh.sound.enabled || fresh.stabilize)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
        var legacy = Config()
        legacy.key = .control
        let saved = try JSONEncoder().encode(legacy)
        try saved.write(to:file)
        let upgraded = Workspace(file:file)
        XCTAssertEqual(upgraded.config,legacy)
        XCTAssertEqual(upgraded.config.tuning(for:.right,app:"*").key,.control)
        XCTAssertFalse(upgraded.config.tuning(for:.right,app:"*").usesTurn)
        XCTAssertEqual(try Data(contentsOf:file),saved)
    }

    func testRiskOnlyAfterAppSwitchIsVisibleEvenWithSoundOff() async throws {
        var config = Config()
        config.profiles[0].bindings[.top] = .off
        config.profiles[2].excluded = true
        let scope = SessionScope(config:config,pin:nil,sound:nil,display:nil,playback:false,stabilize:false)
        let report = try await check(scope)
        XCTAssertEqual(report.profiles,1)
        XCTAssertEqual(report.flagged,["com.apple.Safari":[.right]])
        XCTAssertEqual(report.sequence.blocked,6)
        XCTAssertEqual(report.sequence.matched,6)
        XCTAssertEqual(report.intended,2)
        XCTAssertEqual(report.ordinary,6)
        XCTAssertTrue(report.passed)
        XCTAssertTrue(report.firstFlag?.contains("Safari") == true)
        let pin = SessionScope(config:config,pin:"*",sound:nil,display:nil,playback:false,stabilize:false)
        let pinned = try await check(pin)
        XCTAssertFalse(pinned.passed)
        XCTAssertEqual(pinned.intended,0)
        XCTAssertTrue(pinned.flagged.isEmpty)
        XCTAssertFalse(pinned.canStart(pin,inventory:.found(1,1)))
    }

    func testMaximumLibraryAndCancelledRehearsal() async throws {
        var config = Config()
        for index in config.profiles.count..<100 {
            config.profiles.append(Profile("org.example.reader\(index)","Reader \(index)",config.profiles[0].tools))
        }
        let sound = SoundSnapshot(device:12,property:9,value:0.5,muted:false,canMute:true)
        let scope = SessionScope(config:config,pin:nil,sound:sound,display:9,playback:true,stabilize:false)
        let report = try await check(scope)
        XCTAssertTrue(report.passed)
        XCTAssertEqual(report.profiles,100)
        XCTAssertEqual(report.matched,1000)
        XCTAssertEqual(report.ordinary,3400)
        XCTAssertEqual(report.sequence.matched,2400)
        XCTAssertEqual(report.sequence.blocked,2400)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await SessionRehearsal.run(scope)
        }
        let cancelled = await task.value
        XCTAssertNil(cancelled)
    }

    func testNoMuteOnUnsupportedOutputAndTapOnlySessions() async throws {
        var config = Config()
        for edge in MenuSession.triggers where edge != .corner { config.profiles[0].bindings[edge] = .off }
        for available in [true,false] {
            let sound = SoundSnapshot(device:12,property:9,value:0.5,muted:false,canMute:available)
            let scope = SessionScope(config:config,pin:"*",sound:sound,display:nil,playback:false,stabilize:false)
            let report = try await check(scope)
            XCTAssertEqual(report.intended,available ? 1 : 0)
            XCTAssertEqual(report.sequence.expected,0)
            XCTAssertEqual(report.passed,available)
            XCTAssertEqual(report.canStart(scope,inventory:.found(1,1)),available)
        }
    }

    @MainActor func testStaleAndPendingDashboardSessionsStayOff() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file)
        m.page = .controls
        let current = { SessionScope.dashboard(m,playback:true) }
        let scope = try XCTUnwrap(current())
        let report = try await check(scope)
        let valid = { report.canStart(current(),inventory:.found(1,1)) }
        XCTAssertTrue(valid())
        for inventory: HardwareInventory? in [nil,.missing,.failed,.found(1,0),.found(2,2)] {
            XCTAssertFalse(report.canStart(current(),inventory:inventory))
        }
        m.selected = m.config.profiles[1].id
        XCTAssertTrue(valid())
        m.pinned = m.selected
        XCTAssertFalse(valid())
        m.pinned = nil
        m.light = ScreenLevel(display:42,value:0.6)
        XCTAssertFalse(valid())
        m.light = nil
        m.stabilize = true
        XCTAssertFalse(valid())
        m.stabilize = false
        m.runtime.running = true
        XCTAssertFalse(valid())
        m.runtime.running = false
        m.draft = m.config
        XCTAssertFalse(valid())
        m.draft = nil
        m.page = .audit
        XCTAssertFalse(valid())
        m.page = .controls
        XCTAssertTrue(valid())
        m.config.reverse.toggle()
        XCTAssertFalse(valid())
        XCTAssertFalse(m.live || m.sound.enabled || m.runtime.running || m.stabilize)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }

    @MainActor func testApprovedTurnPlanAndStandardPlanSummariesFit() async throws {
        _ = NSApplication.shared
        let original = Config()
        let turns = try XCTUnwrap(SetupTurns.check(original)?.preview)
        for (config,name) in [(original,"Caution"),(turns,"Clear")] {
            let scope = SessionScope(config:config,pin:nil,sound:nil,display:42,playback:true,stabilize:false)
            let report = try await check(scope)
            XCTAssertTrue(report.passed)
            XCTAssertEqual(report.flagged.isEmpty,name == "Clear")
            XCTAssertEqual(report.unexpected == 0,name == "Clear")
            let root = SessionSummary(report:report).frame(width:535).padding(16)
                .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
            let view = NSHostingView(rootView:root)
            let rect = CGRect(origin:.zero,size:view.fittingSize)
            XCTAssertLessThanOrEqual(rect.width,568)
            XCTAssertLessThanOrEqual(rect.height,235)
            let window = NSWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = rect
            view.layoutSubtreeIfNeeded()
            if let path = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
                view.cacheDisplay(in:view.bounds,to:bitmap)
                let output = URL(fileURLWithPath:path).appendingPathComponent("Session\(name).png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
            }
        }
    }
}
