import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class EverydayRunTests:XCTestCase {
    private let wall = Date(timeIntervalSince1970:100)
    private let app = "org.example.private"

    private func turns() throws -> Config {
        let c = Config()
        return try XCTUnwrap(GestureAudit.compareDefaults(c,reports:c.profiles.map { GestureAudit($0,config:c) })).draft
    }

    func testThirtyMinutesWithoutRestartAndAggregateOnlySave() throws {
        var run = EverydayRun(config:try turns(),now:0,wall:wall)
        var serial = 0
        var complete = 0
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        XCTAssertTrue(run.ready(at:0.05))
        for second in 1...1800 {
            let t = Double(second)
            let date = wall.addingTimeInterval(t)
            XCTAssertEqual(run.health(now:t,wall:date,status:nil),.reading)
            if second.isMultiple(of:5) {
                let hasMatch = second.isMultiple(of:60)
                var packets = ["1 5 4 0.96 0.50 8","1 5 4 0.96 0.72 8"]
                if hasMatch {
                    packets = ["1 5 4 0.96 0.50 8","1 5 4 0.88 0.50 8","1 5 4 0.88 0.72 8"]
                    complete += 1
                } else if second.isMultiple(of:10) { packets = ["2 0 0 0 0 0"] }
                for (i,payload) in (packets+["0 0 0 0 0 0"]).enumerated() {
                    serial += 1
                    let stamp = t+Double(i)*0.01
                    XCTAssertTrue(run.consume("F \(serial) \(stamp) " + payload,now:stamp,app:app,key:.clear,button:false))
                }
            }
        }
        let result = run.report(now:1800.1,finished:wall,complete:true)
        XCTAssertEqual(result.rotations,0)
        XCTAssertEqual(result.seconds,1800)
        XCTAssertEqual(result.counts.episodes,360)
        XCTAssertEqual(result.counts.matches,complete)
        XCTAssertEqual(result.counts.activeMinutes,30)
        XCTAssertEqual(result.counts.previews,complete)
        XCTAssertTrue(result.summary.contains("Possible"))
        XCTAssertTrue(result.complete)
        try result.save(to:folder)
        let file = folder.appendingPathComponent("everyday-latest.json")
        let raw = try Data(contentsOf:file)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with:raw) as? [String:Any])
        XCTAssertEqual(Set(object.keys),["version","finished","complete","seconds","rotations","interrupted","counts","methods"])
        let counters = try XCTUnwrap(object["counts"] as? [String:Any])
        XCTAssertEqual(Set(counters.keys),["episodes","multi","activeMinutes","starts","proposals","previews"])
        XCTAssertFalse(String(decoding:raw,as:UTF8.self).contains(app))
        let partial = run.report(now:1801,finished:wall,complete:false)
        XCTAssertFalse(partial.complete)
        try partial.save(to:folder)
        XCTAssertEqual(try Data(contentsOf:file),raw)
        XCTAssertTrue(FileManager.default.fileExists(atPath:folder.appendingPathComponent("everyday-partial.json").path))
    }

    func testPassiveDisconnectCannotRotateOrCountAsCompletion() throws {
        for time in [369,615,1230,1799] {
            var run = EverydayRun(config:Config(),now:0,wall:wall)
            XCTAssertTrue(run.ready(at:0))
            for second in 1...time {
                let t = Double(second)
                XCTAssertEqual(run.health(now:t,wall:wall.addingTimeInterval(t),status:nil),.reading)
            }
            let t = Double(time)
            let end = wall.addingTimeInterval(t)
            var eof = run
            eof.eof(at:t)
            XCTAssertEqual(eof.health(now:t,wall:end,status:nil),.disconnected)
            XCTAssertEqual(run.health(now:t,wall:end,status:0),.disconnected)
            XCTAssertEqual(run.health(now:t,wall:end,status:7),.disconnected)
            XCTAssertFalse(run.report(now:t,finished:end,complete:true).complete)
            XCTAssertEqual(run.health(now:t+4,wall:end.addingTimeInterval(4),status:nil),.interrupted)
        }
    }

    func testForegroundStaleAndInterruptedPathsCannotCountAsMatches() throws {
        var run = EverydayRun(config:try turns(),now:0,wall:wall)
        XCTAssertTrue(run.ready(at:0))
        var serial = 0
        for i in 0...5 {
            let packets = ["1 7 4 0.96 0.50 8","1 7 4 0.88 0.50 8","1 7 4 0.88 0.72 8","0 0 0 0 0 0"]
            for (position,packet) in packets.enumerated() {
                let t = 1+Double(i)+Double(position)*0.02
                if i == 1 && position == 2 { run.interrupt(at:t-0.01) }
                serial += 1
                let target:String? = i == 0 ? nil : (i == 2 && position == 3 ? "switched":app)
                let delayed = i == 3 && position == 3
                XCTAssertTrue(run.consume("F \(serial) \(t) " + packet,now:t+(delayed ? 0.2:0),app:target,key:.clear,button:i == 4))
            }
            XCTAssertEqual(run.counts.matches,i == 5 ? 1:0)
        }
        XCTAssertEqual(run.counts.episodes,5)
        XCTAssertFalse(run.report(now:65,finished:wall,complete:true).complete)
        XCTAssertFalse(run.consume("F 100 9 0 0 0 0 0 0",now:9,app:app,key:.clear,button:false))
    }

    @MainActor func testOpeningGuideDoesNotLaunchHelperOrChangeSettings() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = Workspace(file:path,appearance:true)
        model.page = .audit
        let before = model.config
        model.showEveryday()
        XCTAssertTrue(model.showingEveryday && model.canStartEveryday)
        XCTAssertFalse(model.everyday.running || model.live || model.stabilize || model.sound.enabled)
        XCTAssertFalse(model.acceptsBackgroundGestures || model.canTryAuditDraft)
        model.enableLive()
        model.openTools()
        XCTAssertFalse(model.live || model.runtime.capturing)
        XCTAssertNil(model.picker)
        XCTAssertEqual(model.config,before)
        model.paused = true
        model.everyday.start(model)
        XCTAssertFalse(model.everyday.running)
        XCTAssertNil(model.everyday.report)
        XCTAssertFalse(FileManager.default.fileExists(atPath:path.path))
    }

    @MainActor func testGuideRendersAtCompactSize() async throws {
        _ = NSApplication.shared
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,appearance:true)
        m.page = .audit
        m.showEveryday()
        let root = EverydayView(session:m.everyday).environmentObject(m)
            .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
        let view = NSHostingView(rootView:root)
        let frame = CGRect(origin:.zero,size:view.fittingSize)
        let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = view
        defer { window.contentView = nil }
        view.frame = frame
        view.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(frame.height,540)
        XCTAssertEqual(frame.width,540)
        if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            let out = URL(fileURLWithPath:dir).appendingPathComponent("EverydayGuide.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:out)
        }
        XCTAssertFalse(m.everyday.running)
    }
}
