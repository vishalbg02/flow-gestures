import SwiftUI
import FlowCore

/// A number refers to the same row throughout the picker. Missing apps leave
/// gaps, so a disabled number can never select the next available action.
struct FlowPadSelection {
    private(set) var index: Int?
    private(set) var dragging = false
    var confirmedIndex: Int? { dragging ? nil : index }

    enum Input: Equatable {
        case step(forward:Bool), number(Int), begin(CGFloat), drag(CGFloat), release(CGFloat?), cancel
    }

    mutating func apply(_ input:Input, available:[Bool]) {
        switch input {
        case .step(let forward):
            if !dragging { index = ToolSelection.next(index,forward:forward,available:available) }
        case .number(let n):
            guard !dragging else { return }
            index = (1...5).contains(n) && n <= available.count && available[n-1] ? n-1 : nil
        case .begin(let x):
            dragging = true
            index = slot(x,available)
        case .drag(let x):
            guard dragging else { return }
            index = slot(x,available)
        case .release(let x):
            guard dragging else { return }
            dragging = false
            index = x.flatMap { slot($0,available) }
        case .cancel:
            self = Self()
        }
    }

    private func slot(_ x:CGFloat,_ available:[Bool]) -> Int? {
        guard (0..<1).contains(x), !available.isEmpty else { return nil }
        let n = Int(x * CGFloat(available.count))
        return available.indices.contains(n) && available[n] ? n : nil
    }

    static func key(_ key:KeyEquivalent, modifiers:EventModifiers) -> Input? {
        guard modifiers.isDisjoint(with:[.control,.option,.command,.shift]) else { return nil }
        switch key {
        case .leftArrow,.upArrow: return .step(forward:false)
        case .rightArrow,.downArrow: return .step(forward:true)
        default: return key.character.wholeNumberValue.map { .number($0) }
        }
    }
}

extension Workspace {
    func cancelPicker(_ session:UUID) {
        guard pickerID == session else { return }
        picker = nil
    }

    func choosePicker(_ item:Tool, session:UUID) {
        guard pickerID == session, toolReview == nil else { return }
        open(item)
    }
}

/// One move per precise scroll gesture. A gesture that started outside the
/// pad, inertia from the original app and held modifiers cannot select a row.
struct FlowPadWheel {
    private var wheel = StripWheel()
    private var stepped = false

    mutating func step(dx:Double, dy:Double, phase:NSEvent.Phase, momentum:Bool,
                       precise:Bool, inside:Bool) -> FlowPadSelection.Input? {
        if phase.contains(.cancelled) {
            let clear = stepped
            self = Self()
            return clear ? .cancel : nil
        }
        guard inside, !momentum, !precise || !phase.isEmpty else {
            self = Self()
            return nil
        }
        if phase.contains(.began) || phase.isEmpty { stepped = false }
        let delta = wheel.step(dx:dx,dy:dy,phase:phase,momentum:momentum,precise:precise,inside:inside)
        guard !stepped, delta != 0 else { return nil }
        stepped = true
        return .step(forward:delta < 0)
    }
}

/// Only this small, visible view receives pointer events. Its callback can
/// change the highlight but cannot confirm a selection.
struct FlowPadSurface: NSViewRepresentable {
    let select: (FlowPadSelection.Input) -> Void

    final class Surface: NSView {
        var select: ((FlowPadSelection.Input) -> Void)?
        private var wheel = FlowPadWheel()
        private func position(_ event:NSEvent) -> CGFloat? {
            guard let window, event.window === window, window.isKeyWindow,
                  event.modifierFlags.isDisjoint(with:[.control,.option,.command,.shift]) else { return nil }
            let point = convert(event.locationInWindow,from:nil)
            guard bounds.contains(point), bounds.width > 0 else { return nil }
            return (point.x - bounds.minX) / bounds.width
        }
        override func mouseDown(with event:NSEvent) {
            wheel = FlowPadWheel()
            if let x = position(event) { select?(.begin(x)) }
            else { select?(.cancel) }
        }
        override func mouseDragged(with event:NSEvent) {
            if let x = position(event) { select?(.drag(x)) }
            else { select?(.cancel) }
        }
        override func mouseUp(with event:NSEvent) {
            select?(.release(position(event)))
        }
        override func scrollWheel(with event:NSEvent) {
            let inside = position(event) != nil && NSEvent.pressedMouseButtons == 0
            if let step = wheel.step(dx:event.scrollingDeltaX,dy:event.scrollingDeltaY,phase:event.phase,
                                     momentum:!event.momentumPhase.isEmpty,
                                     precise:event.hasPreciseScrollingDeltas,inside:inside) {
                select?(step)
            }
        }
    }

    func makeNSView(context:Context) -> Surface { Surface() }
    func updateNSView(_ view:Surface, context:Context) { view.select = select }
}
