import SwiftUI
import AppKit
import XCTest
@testable import Flow
@testable import FlowCore

final class CalibrationLessonTests: XCTestCase {
    private func path(_ edge: Trigger, turn: Bool, travel: Double) -> [(Double,Double)] {
        let inset = turn ? 0.04 : 0.03
        let start = edge == .right || edge == .top ? 1-inset : inset
        let bend = !turn ? start : edge == .right || edge == .top ? start-0.085 : start+0.085
        let points = [(start,0.4),(bend,0.4),(bend,0.4+travel/2),(bend,0.4+travel)]
        return points.map { edge.vertical ? ($0.0,$0.1) : ($0.1,$0.0) }
    }

    private func stroke(_ lesson: inout GuidedLesson, _ points: [(Double,Double)], at time: Double,
                        keys: Press = .clear, fault: Int? = nil) -> LessonFeedback? {
        for (i,point) in points.enumerated() {
            let moving = lesson.receive(Frame(time+Double(i)*0.02,point.0,point.1,count:fault == i ? 2:1),keys:keys,button:false)
            XCTAssertNotEqual(moving?.phase,.success)
            XCTAssertNil(moving?.calibration)
        }
        return lesson.receive(Frame(time+0.09,0,0,count:0),keys:keys,button:false)
    }

    func testThreeSlidesProduceASuggestionInBothStyles() throws {
        for easy in [false,true] {
            let config = Config.personal.settingEasy(easy)
            for edge in [Trigger.right,.left] {
                var lesson = GuidedLesson(edge:edge,config:config,app:"*",pin:nil,calibrating:true)
                XCTAssertTrue(lesson.start.contains("Slide 1 of 3"))
                for i in 0..<3 {
                    let end = try XCTUnwrap(stroke(&lesson,path(edge,turn:!easy,travel:0.25),at:1+Double(i)))
                    XCTAssertEqual(end.phase,i < 2 ? .ready:.success,end.text)
                    XCTAssertEqual(end.calibration != nil,i == 2)
                    if i < 2 { XCTAssertTrue(end.text.contains("Slide \(i+2) of 3")) }
                    else {
                        XCTAssertEqual(end.calibration?.suggestion,1.5)
                        XCTAssertTrue(end.text.contains("33%") && end.text.contains("150%") && end.text.contains("50%"),end.text)
                    }
                }
            }
        }
    }

    func testMissedShortWrongAndInterruptedStrokesNeverCount() {
        let config = Config.personal.settingEasy(true)
        var lesson = GuidedLesson(edge:.right,config:config,app:"*",pin:nil,calibrating:true)
        var time = 1.0
        func none(_ points: [(Double,Double)], keys: Press = .clear, fault: Int? = nil) {
            XCTAssertEqual(stroke(&lesson,points,at:time,keys:keys,fault:fault)?.phase,.retry)
            XCTAssertEqual(lesson.calibration?.count,0)
            time += 1
        }
        let good = path(.right,turn:false,travel:0.25)
        none(path(.right,turn:false,travel:0.09))
        none(path(.right,turn:false,travel:0))
        none(path(.left,turn:false,travel:0.25))
        none([(0.90,0.4),(0.90,0.5),(0.90,0.7)])
        none([(0.97,0.4),(0.85,0.45),(0.70,0.5)])
        none(good,keys:.one(.option))
        for step in good.indices { none(good,fault:step) }
        // The helper dropped out during contact, then delivered the old lift.
        for (i,point) in good.enumerated() {
            _ = lesson.receive(Frame(time+Double(i)*0.02,point.0,point.1),keys:.clear,button:false)
        }
        lesson.interrupt()
        XCTAssertNil(lesson.receive(Frame(time+0.09,0,0,count:0),keys:.clear,button:false))
        XCTAssertEqual(lesson.calibration?.count,0)
        time += 1
        XCTAssertEqual(stroke(&lesson,good,at:time)?.phase,.ready)
        XCTAssertEqual(lesson.calibration?.count,1)
        // An interruption keeps slides that were already finished.
        lesson.interrupt()
        XCTAssertEqual(lesson.calibration?.count,1)
    }

    func testEasyPracticeAndTapHintFollowTheNewMovement() throws {
        let config = Config.personal.settingEasy(true)
        for edge in Studio.edges {
            var lesson = GuidedLesson(edge:edge,config:config,app:"*",pin:nil)
            XCTAssertFalse(lesson.start.contains("Hold"))
            XCTAssertEqual(stroke(&lesson,path(edge,turn:false,travel:0.25),at:1)?.phase,.success)
        }
        var tap = GuidedLesson(edge:.media,config:config,app:"*",pin:nil)
        let bare = try XCTUnwrap(tap.receive(Frame(1,0.5,0.04),keys:.clear,button:false))
        XCTAssertEqual(bare.phase,.retry)
        XCTAssertTrue(bare.text.contains("Option"))
    }

    @MainActor private func workspace(_ config: Config = .personal) -> Workspace {
        let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
                          appearance:true,initialConfig:config)
        m.simulatedFront = "*"
        m.page = .setup
        return m
    }

    @MainActor private func result(_ config: Config) -> LessonFeedback? {
        var lesson = GuidedLesson(edge:.right,config:config,app:"*",pin:nil,calibrating:true)
        var end: LessonFeedback?
        for i in 0..<3 { end = stroke(&lesson,path(.right,turn:!config.usesEasy,travel:0.25),at:1+Double(i)) }
        return end
    }

    @MainActor func testSuggestionIsSavedOnlyWhenAcceptedAndCanBeUndone() throws {
        let m = workspace()
        defer { try? FileManager.default.removeItem(at:m.store.file); try? FileManager.default.removeItem(at:m.store.backup) }
        let before = m.config
        m.lesson = try XCTUnwrap(result(before))
        XCTAssertEqual(m.config,before)
        XCTAssertFalse(FileManager.default.fileExists(atPath:m.store.file.path))
        m.undoCalibration()
        XCTAssertEqual(m.config,before)
        m.applyCalibration()
        XCTAssertTrue(m.lesson.applied)
        XCTAssertEqual(m.config.tuning(for:.right,app:"*").gain,1.5)
        XCTAssertEqual(try Storage.load(m.store.file),m.config)
        XCTAssertEqual(try Storage.load(m.store.backup),before)
        XCTAssertTrue(m.canUndo)
        m.undoCalibration()
        XCTAssertEqual(m.config,before)
        XCTAssertFalse(m.lesson.applied)
        // A changed gesture makes the measurement stale.
        m.lesson = try XCTUnwrap(result(before))
        m.setEasy(true)
        XCTAssertNil(m.lesson.calibration)
        m.lesson = try XCTUnwrap(result(before))
        let easy = m.config
        m.applyCalibration()
        XCTAssertEqual(m.config,easy)
        XCTAssertFalse(m.lesson.applied)
        XCTAssertFalse(m.live || m.sound.enabled || m.stabilize)
    }

    @MainActor func testFailedSaveKeepsTheSuggestionAndSettings() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("fixture".utf8).write(to:root)
        defer { try? FileManager.default.removeItem(at:root) }
        let m = Workspace(file:root.appendingPathComponent("child"),initialConfig:.personal)
        m.lesson = try XCTUnwrap(result(.personal))
        m.applyCalibration()
        XCTAssertEqual(m.config,.personal)
        XCTAssertNotNil(m.issue)
        XCTAssertFalse(m.lesson.applied)
        XCTAssertNotNil(m.lesson.calibration)
        m.setEasy(true)
        XCTAssertFalse(m.config.usesEasy)
    }

    @MainActor func testEasyChoiceCommitsReversesAndKeepsGesturesOn() throws {
        let m = workspace()
        defer { try? FileManager.default.removeItem(at:m.store.file); try? FileManager.default.removeItem(at:m.store.backup) }
        let before = m.config
        m.live = true
        m.setEasy(true)
        XCTAssertTrue(m.live && m.config.usesEasy)
        XCTAssertEqual(try Storage.load(m.store.file),m.config)
        m.setEasy(false)
        XCTAssertTrue(m.live)
        XCTAssertEqual(m.config,before)
        m.live = false
        m.lesson = LessonFeedback(phase:.moving)
        m.setEasy(true)
        XCTAssertEqual(m.config,before)
    }

    @MainActor func testSetupFitsEveryCalibrationState() throws {
        _ = NSApplication.shared
        for easy in [true,false] {
            let m = workspace(Config.personal.settingEasy(easy))
            m.reduce = true
            m.isFirstLesson = true
            let measured = try XCTUnwrap(result(m.config))
            let applied = LessonFeedback(text:"Sensitivity set to 150%.",calibration:measured.calibration,applied:true)
            for (name,state) in [("Idle",LessonFeedback()),("Result",measured),("Applied",applied)] {
                m.lesson = state
                m.dark = easy
                let view = NSHostingView(rootView:SetupView().environmentObject(m).frame(width:712).padding(14)
                    .environment(\.colorScheme,easy ? .dark:.light).background(Color(rgb:easy ? 0x121620:0xf8faff)))
                let frame = CGRect(origin:.zero,size:view.fittingSize)
                let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
                window.contentView = view
                defer { window.contentView = nil }
                view.frame = frame
                view.layoutSubtreeIfNeeded()
                XCTAssertEqual(frame.width,740)
                XCTAssertLessThanOrEqual(frame.height,540)
                if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
                    view.cacheDisplay(in:view.bounds,to:bitmap)
                    let out = URL(fileURLWithPath:dir).appendingPathComponent("Calibration\(name)\(easy ? "Easy":"Precise").png")
                    try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:out)
                }
            }
        }
    }
}
