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
    /// One app can have several windows, so a process ID is not enough.
    func isSame(as other: any PairWindow) -> Bool
}
extension PairWindow {
    func isSame(as other: any PairWindow) -> Bool { self === other }
}

@MainActor final class WindowPairLayout {
    private final class Saved {
        let id = UUID()
        let window: any PairWindow
        let original: CGRect
        // Record the expected frame before each AX request since it can
        // succeed and then time out. Replace it with the readback if available.
        var placed: CGRect

        init(window: any PairWindow, original: CGRect) {
            self.window = window
            self.original = original
            self.placed = original
        }
    }
    struct Review {
        fileprivate let id = UUID()
        fileprivate var frames: [UUID:CGRect] = [:]
        fileprivate var names: [String] = []
        var apps: String { names.joined(separator:", ") }
    }
    private(set) var review: Review?
    private var pending: [Saved] = []
    private var displays: [PairDisplay] = []
    private var screen: PairDisplay?
    private let snapshot: () -> [PairDisplay]
    var canRestore: Bool { !pending.isEmpty }

    init(snapshot: @escaping () -> [PairDisplay]) { self.snapshot = snapshot }

    func forget() {
        review = nil
        pending.removeAll()
        displays.removeAll()
        screen = nil
    }

    func arrange(_ left: any PairWindow, _ right: any PairWindow) throws {
        guard !canRestore else { throw PairFailure("Restore or forget the previous layout first.") }
        guard left.pid != right.pid else { throw PairFailure("Select two different apps.") }
        let baseline = snapshot().sorted { $0.id < $1.id }
        guard !baseline.isEmpty, Set(baseline.map(\.id)).count == baseline.count else {
            throw PairFailure("Check the connected displays and try again.")
        }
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
                try move(item,from:current,to:target)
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

    func restore(approved: Review? = nil) throws {
        if let approved, approved.id != review?.id {
            throw PairFailure("The layout changed. Choose Restore to check it again.")
        }
        review = nil
        var changes = Review()
        var failures: [UUID:String] = [:]
        // A confirmation covers only the handles and frames just reviewed.
        // Newly available windows must wait for a separate Restore.
        for item in pending.reversed() {
            let window = item.window
            do {
                let current = try validated(window)
                if current == item.original { continue }
                if let approved {
                    guard let frame = approved.frames[item.id] else {
                        throw PairFailure("Choose Restore to retry \(window.name).")
                    }
                    guard frame == current else {
                        throw PairFailure("\(window.name) moved again. Choose Restore to review its latest position.")
                    }
                } else if current != item.placed {
                    changes.frames[item.id] = current
                    changes.names.append(window.name)
                    continue
                }
                try move(item,from:current,to:item.original)
            } catch {
                failures[item.id] = error.localizedDescription
            }
        }
        // The second write can displace an already restored window. Only
        // retire handles that still match after the entire operation.
        pending = pending.filter { item in
            let window = item.window
            if failures[item.id] != nil || changes.frames[item.id] != nil { return true }
            do {
                if try validated(window) == item.original { return false }
                failures[item.id] = "\(window.name) moved during restoration."
            } catch {
                failures[item.id] = error.localizedDescription
            }
            return true
        }
        if !pending.isEmpty {
            var notes = pending.compactMap { failures[$0.id] }
            if !changes.frames.isEmpty {
                review = changes
                notes.insert("\(changes.apps) moved or resized since pairing. Choose Restore changed windows to replace those positions, or forget to keep them.",at:0)
            }
            let apps = pending.map { $0.window.name }.joined(separator:", ")
            throw PairFailure("Restore pending for \(apps). " + notes.joined(separator:" "))
        }
        forget()
    }

    private func validated(_ window: any PairWindow) throws -> CGRect {
        let frame = try window.checkedFrame()
        guard snapshot().sorted(by:{ $0.id < $1.id }) == displays, let screen else {
            throw PairFailure("Display layout changed. Reconnect the original displays and match the previous layout.")
        }
        guard !frame.isEmpty && screen.frame.contains(frame) else {
            throw PairFailure("Move \(window.name) back onto its original display.")
        }
        return frame
    }

    private func move(_ item: Saved, from start: CGRect, to end: CGRect) throws {
        let window = item.window
        // Shrink before moving to keep intermediate frames inside the original screen.
        let small = CGSize(width:min(start.width,end.width),height:min(start.height,end.height))
        var current = start
        if start.size != small {
            item.placed = CGRect(origin:current.origin,size:small)
            try window.setSize(small)
            current = try validated(window)
            item.placed = current
            guard current.size == small else { throw PairFailure("\(window.name) refused the requested size.") }
        }
        if current.origin != end.origin {
            item.placed = CGRect(origin:end.origin,size:current.size)
            try window.setPosition(end.origin)
            current = try validated(window)
            item.placed = current
            guard current.origin == end.origin else { throw PairFailure("\(window.name) refused the requested position.") }
        }
        if current.size != end.size {
            item.placed = end
            try window.setSize(end.size)
            current = try validated(window)
            item.placed = current
        }
        guard current == end else { throw PairFailure("\(window.name) refused the requested layout.") }
    }
}
