import XCTest
@testable import Flow
@testable import FlowCore

final class GuidedLessonTests: XCTestCase {
    private let strokes: [(Trigger,[(Double,Double)])] = [
        (.right,[(0.96,0.5),(0.88,0.5),(0.88,0.70)]),
        (.left,[(0.04,0.5),(0.12,0.5),(0.12,0.30)]),
        (.top,[(0.5,0.96),(0.5,0.87),(0.72,0.87)]),
        (.bottom,[(0.5,0.04),(0.5,0.13),(0.72,0.13)]),
        (.corner,[(0.97,0.96)]),
        (.media,[(0.5,0.04)])
    ]

    func testSixLessonsRequireTheirOwnGestureAndLift() throws {
        for (target,_) in strokes {
            for (source,path) in strokes {
                var run = GuidedLesson(edge:target,config:.personal,app:"*",pin:nil)
                let key: Press = source.vertical ? .clear : .one(.option)
                run.sample(.clear,time:0.95,button:false)
                var feedback: LessonFeedback?
                for attempt in 0..<(source.doubleTap ? 2:1) {
                    let now = 1.0 + Double(attempt)*0.18
                    for (i,p) in path.enumerated() {
                        let contact = Frame(now+Double(i)*0.02,p.0,p.1)
                        let moving = try XCTUnwrap(run.receive(contact,keys:key,button:false))
                        XCTAssertNotEqual(moving.phase,.success)
                        XCTAssertNotNil(moving.point)
                    }
                    feedback = run.receive(Frame(now+0.08,0,0,count:0),keys:key,button:false)
                    if attempt == 0 && source.doubleTap { XCTAssertNotEqual(feedback?.phase,.success) }
                }
                XCTAssertEqual(feedback?.phase == .success,source == target,"\(source) tested for \(target): \(feedback?.text ?? "-")")
                XCTAssertNil(feedback?.point)
            }
        }
    }

    func testOldOptionLessonsGiveUntimedGuidanceAndAcceptALongHold() throws {
        for (edge,path) in strokes where edge == .top || edge == .bottom {
            var config = Config.personal
            config.profiles[0].tuning?[edge] = Tuning(key:.option,fresh:true,gain:1,inward:true)
            var lesson = GuidedLesson(edge:edge,config:config,app:"*",pin:nil)
            XCTAssertTrue(lesson.start.contains("Hold Option"))
            XCTAssertTrue(lesson.start.contains("when ready"))
            lesson.sample(.clear,time:0,button:false)
            lesson.sample(.one(.option),time:1,button:false)
            for (i,point) in path.enumerated() {
                let frame = Frame(11+Double(i)*0.02,point.0,point.1)
                let feedback = try XCTUnwrap(lesson.receive(frame,keys:.one(.option),button:false))
                XCTAssertNotEqual(feedback.phase,.success)
            }
            let end = lesson.receive(Frame(11.08,0,0,count:0),keys:.one(.option),button:false)
            XCTAssertEqual(end?.phase,.success)
        }
    }

    func testExpiredFirstTapCannotCompleteLesson() throws {
        var run = GuidedLesson(edge:.corner,config:.personal,app:"*",pin:nil)
        run.sample(.clear,time:0.95,button:false)
        _ = run.receive(Frame(1,0.97,0.96),keys:.one(.option),button:false)
        let first = try XCTUnwrap(run.receive(Frame(1.04,0,0,count:0),keys:.one(.option),button:false))
        XCTAssertEqual(first.phase,.ready)
        XCTAssertTrue(run.sample(.one(.option),time:1.6,button:false))
        run.sample(.clear,time:1.7,button:false)
        _ = run.receive(Frame(1.75,0.97,0.96),keys:.one(.option),button:false)
        XCTAssertNotEqual(run.receive(Frame(1.8,0,0,count:0),keys:.one(.option),button:false)?.phase,.success)
    }

    func testMissExplainsTheNextMoveAndInterruptionDropsOldContact() throws {
        var run = GuidedLesson(edge:.right,config:.personal,app:"*",pin:nil)
        _ = run.receive(Frame(1,0.96,0.5),keys:.clear,button:false)
        let miss = try XCTUnwrap(run.receive(Frame(1.04,0.96,0.7),keys:.clear,button:false))
        XCTAssertEqual(miss.phase,.retry)
        XCTAssertTrue(miss.text.contains("left"))
        run.interrupt()
        XCTAssertNil(run.receive(Frame(1.08,0,0,count:0),keys:.clear,button:false))
        let click = try XCTUnwrap(run.receive(Frame(2,0.96,0.5),keys:.clear,button:true))
        XCTAssertTrue(click.text.contains("without clicking"))
        run.interrupt()
        let missKey = GuidedLesson(edge:.bottom,config:.personal,app:"*",pin:nil)
        XCTAssertTrue(missKey.start.contains("Option"))
    }

    @MainActor func testCannotStartLessonFromControlsOrWhenExcluded() {
        var c = Config.factory
        c.profiles[1].excluded = true
        let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),initialConfig:c)
        m.startLesson()
        XCTAssertFalse(m.lesson.running)
        XCTAssertFalse(m.sound.enabled || m.live || m.stabilize)
        XCTAssertFalse(GuidedLesson(edge:.right,config:c,app:c.profiles[1].id,pin:nil).route.supported)
    }
}
