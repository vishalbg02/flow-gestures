import XCTest
@testable import FlowCore

final class WorkflowPreviewClockTests:XCTestCase {
    private func clock(_ delays:[Int]) -> WorkflowPreviewClock? {
        let steps = delays.map { WorkflowStep(app:"*",trigger:.right,delay:$0) }
        return WorkflowPreviewClock(Workflow(steps:steps,config:Config(),capabilities:WorkflowCapabilities()))
    }
    func testSimultaneousStepsAndRepeatedDelay() throws {
        var player = try XCTUnwrap(clock([0,2,0]))
        player.setRounds(2)
        player.play()
        let token = try XCTUnwrap(player.timerID)
        XCTAssertEqual(player.history.map(\.time),[0])
        player.tick(token)
        XCTAssertEqual(player.history.count,1)
        player.tick(token)
        XCTAssertEqual(player.history.map(\.time),[0,2,2,2])
        XCTAssertEqual(player.next?.round,2)
        player.tick(token)
        player.tick(token)
        player.tick(token)
        XCTAssertEqual(player.phase,.finished)
        XCTAssertNil(player.timerID)
        XCTAssertEqual(player.history.map(\.number),[1,2,3,1,2,3])
        XCTAssertEqual(player.history.map(\.id),Array(0..<6))
        XCTAssertEqual(player.elapsed,4)
    }
    func testManualStepSkipsDelayAndDoesNotRunOtherSteps() throws {
        var player = try XCTUnwrap(clock([23,0,0]))
        player.step()
        XCTAssertEqual(player.elapsed,23)
        XCTAssertEqual(player.phase,.paused)
        XCTAssertNil(player.timerID)
        XCTAssertEqual(player.history.count,1)
        player.step()
        XCTAssertEqual(player.history.count,2)
        player.play()
        XCTAssertEqual(player.phase,.finished)
        XCTAssertNil(player.timerID)
        XCTAssertEqual(player.history.count,3)
        player.step()
        XCTAssertEqual(player.history.count,3)
    }
    func testCancelResumeAndStaleTimerCannotAdvanceNextRun() throws {
        var player = try XCTUnwrap(clock([0,4]))
        player.play()
        let token = try XCTUnwrap(player.timerID)
        player.tick(token)
        player.pause()
        player.tick(token)
        XCTAssertEqual(player.elapsed,1)
        player.play()
        let fresh = try XCTUnwrap(player.timerID)
        player.tick(token)
        player.step()
        XCTAssertEqual(player.elapsed,1)
        player.tick(fresh)
        XCTAssertEqual(player.elapsed,2)
        player.cancel()
        player.tick(fresh)
        player.step()
        player.play()
        XCTAssertEqual(player.phase,.cancelled)
        XCTAssertEqual(player.history.count,1)
        XCTAssertNil(player.next)
        player.reset()
        XCTAssertEqual(player.phase,.ready)
        XCTAssertEqual(player.elapsed,0)
        XCTAssertTrue(player.history.isEmpty)
        player.play()
        player.tick(fresh)
        XCTAssertEqual(player.elapsed,0)
    }
    func testBoundedClockRespectsRecipeLimits() throws {
        for bad in [[],[-1],[61],Array(repeating:0,count:33)] { XCTAssertNil(clock(bad)) }
        var player = try XCTUnwrap(clock(Array(repeating:60,count:32)))
        player.setRounds(0)
        player.setRounds(Int.max)
        XCTAssertEqual(player.rounds,1)
        player.setRounds(3)
        player.play()
        player.setRounds(2)
        XCTAssertEqual(player.count,96)
        XCTAssertEqual(player.duration,5760)
        let token = try XCTUnwrap(player.timerID)
        for _ in 1...5760 { player.tick(token) }
        XCTAssertEqual(player.history.count,96)
        XCTAssertEqual(player.history.last?.time,5760)
        XCTAssertNil(player.next)
        XCTAssertNil(player.timerID)
    }
    func testStatusesReflectExclusionsAndWarnings() throws {
        let steps = ["*","com.apple.Safari","com.apple.finder"].map { WorkflowStep(app:$0,trigger:.right) }
        var config = Config()
        config.profiles[3].excluded = true
        var hardware = WorkflowCapabilities()
        hardware.trackpad = true
        var player = try XCTUnwrap(WorkflowPreviewClock(Workflow(steps:steps,config:config,capabilities:hardware)))
        player.play()
        XCTAssertEqual(player.phase,.finished)
        XCTAssertEqual(player.history.map(\.status),["Review","Preview","Blocked"])
        XCTAssertEqual(player.history.last?.result.match.action,.off)
    }
}
