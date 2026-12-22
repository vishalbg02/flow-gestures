import Foundation

struct PairDisplay: Equatable {
    let id: UInt32
    let frame: CGRect
    let work: CGRect

    // AppKit's origin is at the bottom left of the primary display.
    // Accessibility uses the top left of that same display.
    static func accessibilityRect(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x:rect.minX,y:primaryHeight-rect.maxY,width:rect.width,height:rect.height)
    }

    var halves: [CGRect] {
        let midpoint = floor(work.midX)
        return [
            CGRect(x:work.minX,y:work.minY,width:midpoint-work.minX,height:work.height),
            CGRect(x:midpoint,y:work.minY,width:work.maxX-midpoint,height:work.height)
        ]
    }
}

struct PairFailure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

@MainActor protocol PairWindow: AnyObject {
    var pid: Int32 { get }
    var name: String { get }
    func checkedFrame() throws -> CGRect
    func setSize(_ size: CGSize) throws
    func setPosition(_ point: CGPoint) throws
}

@MainActor final class WindowPairLayout {
    private struct Saved {
        let window: any PairWindow
        let original: CGRect
    }
    private var pending: [Saved] = []
    private var displays: [PairDisplay] = []
    private var screen: PairDisplay?
    private let snapshot: () -> [PairDisplay]
    var canRestore: Bool { !pending.isEmpty }

    init(snapshot: @escaping () -> [PairDisplay]) { self.snapshot = snapshot }

    func forget() {
        pending.removeAll()
        displays.removeAll()
        screen = nil
    }

    func arrange(_ left: any PairWindow, _ right: any PairWindow) throws {
        guard !canRestore else { throw PairFailure("Restore or forget the previous layout first.") }
        guard left.pid != right.pid else { throw PairFailure("Select two different apps.") }
        let baseline = snapshot()
        let windows = try [left,right].map { Saved(window:$0,original:try $0.checkedFrame()) }
        let possible = baseline.filter { display in
            display.work.width >= 2 && display.work.height > 0 && display.frame.contains(display.work) &&
                windows.allSatisfy { !$0.original.isEmpty && display.frame.contains($0.original) }
        }
        guard possible.count == 1, let display = possible.first else {
            throw PairFailure("Place both main windows completely on the same display.")
        }
        screen = display
        displays = baseline
        do {
            for (index,item) in windows.enumerated() {
                let current = try validated(item.window)
                guard current == item.original else { throw PairFailure("\(item.window.name) moved during setup.") }
                let target = display.halves[index]
                if target == current { continue }
                // A failed operation can change geometry before reporting failure.
                pending.append(item)
                try move(item.window,from:current,to:target)
            }
            for (index,item) in windows.enumerated() {
                guard try validated(item.window) == display.halves[index] else {
                    throw PairFailure("\(item.window.name) did not accept its layout.")
                }
            }
        } catch {
            let reason = error.localizedDescription
            guard canRestore else { forget(); throw error }
            do { try restore() }
            catch { throw PairFailure("\(reason) \(error.localizedDescription)") }
            throw PairFailure("\(reason) Previous positions restored.")
        }
    }

    func restore() throws {
        // Restore original handles only. A reopened app may have different windows.
        var failed: [Saved] = []
        var firstIssue: String?
        for item in pending.reversed() {
            do {
                let current = try validated(item.window)
                if current != item.original { try move(item.window,from:current,to:item.original) }
            } catch {
                failed.append(item)
                firstIssue = firstIssue ?? error.localizedDescription
            }
        }
        pending = failed.reversed()
        if let firstIssue {
            let apps = pending.map { $0.window.name }.joined(separator:", ")
            throw PairFailure("Restore pending for \(apps). \(firstIssue) Retry Restore or forget the saved positions.")
        }
        forget()
    }

    private func validated(_ window: any PairWindow) throws -> CGRect {
        let frame = try window.checkedFrame()
        guard snapshot() == displays, let screen else {
            throw PairFailure("Display layout changed. Reconnect the original displays and match the previous layout.")
        }
        guard !frame.isEmpty && screen.frame.contains(frame) else {
            throw PairFailure("Move \(window.name) back onto its original display.")
        }
        return frame
    }

    private func move(_ window: any PairWindow, from start: CGRect, to end: CGRect) throws {
        // Shrink before moving to keep intermediate frames inside the original screen.
        let small = CGSize(width:min(start.width,end.width),height:min(start.height,end.height))
        var current = start
        if start.size != small {
            try window.setSize(small)
            current = try validated(window)
            guard current.size == small else { throw PairFailure("\(window.name) refused the requested size.") }
        }
        if current.origin != end.origin {
            try window.setPosition(end.origin)
            current = try validated(window)
            guard current.origin == end.origin else { throw PairFailure("\(window.name) refused the requested position.") }
        }
        if current.size != end.size {
            try window.setSize(end.size)
            current = try validated(window)
        }
        guard current == end else { throw PairFailure("\(window.name) refused the requested layout.") }
    }
}
