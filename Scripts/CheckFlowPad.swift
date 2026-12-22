import SwiftUI

/// A hidden test window with controllable focus. No events leave this process.
@MainActor private final class PadWindow:NSWindow {
    var focused = true
    override var isKeyWindow:Bool { focused }
}

@main private enum CheckFlowPad {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let bounds = NSRect(x:0,y:0,width:420,height:150)
        let window = PadWindow(contentRect:bounds,styleMask:[.borderless],backing:.buffered,defer:false)
        let container = NSView(frame:bounds)
        let pad = FlowPadSurface.Surface(frame:NSRect(x:54,y:41,width:300,height:60))
        window.contentView = container
        container.addSubview(pad)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.setFrameOrigin(NSPoint(x:-9000,y:-9000))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        var choice = FlowPadSelection()
        var available = [true,false,true]
        pad.select = { choice.apply($0,available:available) }

        func input(_ type:NSEvent.EventType, _ x:CGFloat, _ flags:NSEvent.ModifierFlags = []) {
            let location = pad.convert(NSPoint(x:x,y:25),to:nil)
            let e = NSEvent.mouseEvent(with:type,location:location,modifierFlags:flags,
                                       timestamp:ProcessInfo.processInfo.systemUptime,
                                       windowNumber:window.windowNumber,context:nil,eventNumber:1,
                                       clickCount:1,pressure:1)!
            switch type {
            case .leftMouseDown: pad.mouseDown(with:e)
            case .leftMouseDragged: pad.mouseDragged(with:e)
            case .leftMouseUp: pad.mouseUp(with:e)
            default: preconditionFailure()
            }
        }

        input(.leftMouseDown,50)
        precondition(choice.index == 0 && choice.confirmedIndex == nil)
        input(.leftMouseDragged,250)
        precondition(choice.index == 2 && choice.confirmedIndex == nil)
        input(.leftMouseUp,250)
        precondition(choice.confirmedIndex == 2)
        for scenario in 0..<5 {
            window.focused = true
            available[2] = true
            input(.leftMouseDown,50)
            switch scenario {
            case 0: window.focused = false
            case 1: input(.leftMouseDragged,301)
            case 2: input(.leftMouseDragged,140,.option)
            case 3: available[2] = false
            default: input(.leftMouseDragged,-1)
            }
            input(.leftMouseUp,250)
            precondition(choice.index == nil && !choice.dragging)
        }
        input(.leftMouseDown,50)
        input(.leftMouseUp,50)
        precondition(choice.confirmedIndex == 0)
        print("PASS offscreen Flow Pad selection, drag, focus, bounds, modifiers, availability and recovery")
    }
}
