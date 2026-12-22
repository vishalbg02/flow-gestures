#if DEBUG
import XCTest
@testable import Flow

/// Exercise the actual pipe reader, timer, token and Process termination callbacks.
/// Only the monotonic clock and helper executable are replaced. No contact data.
@MainActor final class LiveProcessTests: XCTestCase {
    @MainActor private final class Harness {
        let owner = Workspace(file: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        var now = 100.0
        var processes: [Process] = []
        var control: FileHandle?
        init(ready: Bool = true) {
            owner.input.simulatedClock = { [unowned self] in self.now }
            owner.input.configureTestProcess = { [unowned self] process, pipe in
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = ["-c", (ready ? "echo READY\n" : "") + """
                    while IFS= read -r command; do
                        case "$command" in
                            rotate) exit 0 ;;
                            failure) exit 7 ;;
                            malformed) echo invalid ;;
                        esac
                    done
                    """]
                processes.append(process)
                control = pipe.fileHandleForWriting
            }
            owner.live = true
            owner.input.begin(owner)
        }
        func send(_ command: String) throws {
            try XCTUnwrap(control).write(contentsOf: Data((command + "\n").utf8))
        }
        func wait(_ condition: () -> Bool, line: UInt = #line) async throws {
            for _ in 0..<300 {
                if condition() { return }
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            XCTAssertTrue(condition(), owner.liveNote, line: line)
            throw CocoaError(.fileReadUnknown)
        }
        func connected(_ count: Int) async throws {
            try await wait { self.processes.count == count && self.owner.liveNote == "Ready in other apps" }
            XCTAssertTrue(owner.live)
            XCTAssertFalse(owner.sound.enabled)
            XCTAssertFalse(owner.stabilize)
        }
    }

    func testSuccessiveRealPipeHandoffsAndStop() async throws {
        let h = Harness()
        defer { h.owner.endLive() }
        try await h.connected(1)
        for index in 1...3 {
            h.now += 615
            try h.send("rotate")
            try await h.connected(index + 1)
            XCTAssertFalse(h.processes[index - 1].isRunning)
            XCTAssertEqual(h.processes[index - 1].terminationStatus, 0)
        }
        h.owner.endLive()
        try await h.wait { h.processes.allSatisfy { !$0.isRunning } }
        XCTAssertEqual(h.processes.count, 4)
        XCTAssertEqual(h.owner.liveNote, "Off")
    }

    func testUnexpectedExitAndBadInputCannotReconnect() async throws {
        for command in ["rotate", "failure", "malformed"] {
            let h = Harness()
            defer { h.owner.endLive() }
            try await h.connected(1)
            h.now += command == "failure" ? 615 : 1
            try h.send(command)
            try await h.wait { !h.owner.live && !h.processes[0].isRunning }
            XCTAssertEqual(h.processes.count, 1)
            XCTAssertTrue(h.owner.liveNote.hasPrefix(command == "malformed" ? "Incomplete" : "Gesture input ended"))
        }
    }

    func testNoHandshakeClosesControlPipe() async throws {
        let h = Harness(ready: false)
        defer { h.owner.endLive() }
        h.now += 4
        try await h.wait { !h.owner.live && !h.processes[0].isRunning }
        XCTAssertTrue(h.owner.liveNote.hasPrefix("Trackpad did not respond"))
        XCTAssertEqual(h.processes.count, 1)
    }

    func testStoppingAndRestartingDropsLateEOF() async throws {
        let h = Harness()
        defer { h.owner.endLive() }
        try await h.connected(1)
        h.owner.endLive()
        h.owner.live = true
        h.owner.input.begin(h.owner)
        try await h.connected(2)
        try await h.wait { !h.processes[0].isRunning }
        XCTAssertTrue(h.owner.live)
        XCTAssertTrue(h.processes[1].isRunning)
    }
}
#endif
