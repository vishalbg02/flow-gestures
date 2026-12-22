import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class EverydayHistoryTests:XCTestCase {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let time = Date(timeIntervalSince1970:1_700_000_000)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath:folder.path) {
            try FileManager.default.removeItem(at:folder)
        }
    }

    private func example(complete:Bool = true) throws -> EverydayReport {
        var config = Config()
        config.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        var run = EverydayRun(config:config,now:0,wall:time)
        XCTAssertTrue(run.ready(at:0))
        for (i,body) in ["1 1 4 0.96 0.55 8","1 1 4 0.88 0.55 8","1 1 4 0.88 0.75 8","0 0 0 0 0 0"].enumerated() {
            let now = 1 + Double(i)*0.02
            XCTAssertTrue(run.consume("F \(i+1) \(now) " + body,now:now,app:"example",key:.clear,button:false))
        }
        return run.report(now:complete ? 1800:90,finished:time.addingTimeInterval(complete ? 0:100),complete:complete)
    }

    func testNewerPartialKeepsCompleteAndBothSurviveRestart() throws {
        XCTAssertEqual(EverydayHistory.load(from:folder),EverydayHistory())
        let full = try example()
        var partial = try example(complete:false)
        try full.save(to:folder)
        try partial.save(to:folder)
        let old = EverydayHistory.load(from:folder)
        XCTAssertFalse(old.unreadable)
        XCTAssertEqual(old.reports,[partial,full])
        XCTAssertTrue(partial.summary.contains("Stopped early"))
        XCTAssertEqual(full.counts.matches,1)
        XCTAssertTrue(full.coverage.contains("bottom edge"))
        XCTAssertFalse(full.coverage.contains("right edge"))
        XCTAssertTrue(full.changedDefaults(Config()))
        for reason in EverydayStop.allCases {
            partial.stopped = reason
            try partial.save(to:folder)
            let history = EverydayHistory.load(from:folder)
            XCTAssertEqual(history.reports,[partial,full])
            XCTAssertTrue(partial.summary.contains(reason.message))
        }
    }

    func testRejectsWrongSlotSymlinksOversizeAndInvalidFieldsWithoutHidingHealthyReport() throws {
        let partial = try example(complete:false)
        let full = try example()
        try partial.save(to:folder)
        let good = EverydayReport.file(in:folder,complete:false)
        let bad = EverydayReport.file(in:folder,complete:true)
        func expectRejected(file:StaticString = #filePath,line:UInt = #line) {
            let result = EverydayHistory.load(from:folder)
            XCTAssertTrue(result.unreadable,file:file,line:line)
            XCTAssertEqual(result.reports,[partial],file:file,line:line)
        }
        try FileManager.default.copyItem(at:good,to:bad)
        expectRejected()
        try FileManager.default.removeItem(at:bad)
        let other = folder.appendingPathComponent("test")
        try full.save(to:folder)
        try FileManager.default.moveItem(at:bad,to:other)
        try FileManager.default.createSymbolicLink(at:bad,withDestinationURL:other)
        expectRejected()
        try FileManager.default.removeItem(at:bad)
        let data = try Data(contentsOf:other)
        try (data + Data(repeating:32,count:8193)).write(to:bad)
        expectRejected()
        try Data("{".utf8).write(to:bad)
        expectRejected()
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
        var methods = try XCTUnwrap(json["methods"] as? [String:String])
        methods["Right edge"] = "untrusted text"
        let counters = try XCTUnwrap(json["counts"] as? [String:Any])
        var mutations:[[String:Any]] = [["version":"something"],["seconds":110],["methods":methods],
            ["stopped":"user"],["rotations":-1],["interrupted":-1]]
        for change:[String:Any] in [["multi":-1],["activeMinutes":31],["previews":2],
            ["starts":["private":1]],["proposals":["Top edge":Int.max,"Left edge":Int.max]],
            ["starts":["Top edge":1,"Left edge":1]]] {
            mutations.append(["counts":counters.merging(change) { _,new in new }])
        }
        for change in mutations {
            let mutated = json.merging(change) { _,new in new }
            try JSONSerialization.data(withJSONObject:mutated).write(to:bad)
            expectRejected()
        }
    }

    @MainActor func testSearchFindsResultsWithoutStartingAndProtectsAnOpenSheet() async throws {
        let m = Workspace(file:folder.appendingPathComponent("settings.json"),appearance:true)
        let command = try XCTUnwrap(FlowCommand.results("everyday test",in:m).first)
        XCTAssertEqual(command.id,.page(.audit))
        command.perform(in:m)
        XCTAssertEqual(m.page,.audit)
        XCTAssertEqual(m.everyday.folder.path,folder.appendingPathComponent("Practice").path)
        XCTAssertFalse(m.everyday.running || m.showingEveryday)
        m.showEveryday()
        try XCTUnwrap(FlowCommand.results("Practice right",in:m).first).perform(in:m)
        XCTAssertEqual(m.page,.audit)
        XCTAssertFalse(m.live || m.everyday.running || m.sound.enabled || m.stabilize)
    }

    @MainActor func testResultsRenderInCompactSheet() async throws {
        _ = NSApplication.shared
        let report = try example()
        let root = EverydayResultView(report:report).padding(24).frame(width:540)
            .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
        let view = NSHostingView(rootView:root)
        let frame = CGRect(origin:.zero,size:view.fittingSize)
        let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = view
        defer { window.contentView = nil }
        view.frame = frame
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(frame.width,540)
        XCTAssertLessThanOrEqual(frame.height,460)
        if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            let out = URL(fileURLWithPath:dir).appendingPathComponent("EverydayResults.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:out)
        }
    }
}
