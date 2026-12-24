import SwiftUI

enum LevelPosition:String,CaseIterable {
    case top = "Top", bottom = "Bottom"
    static let key = "feedback.levelPosition"
}

/// AppKit coordinates. Keep the pointer clear of launch targets when space
/// allows. Never bridge a gap between displays or partially cover the Dock.
enum PanelPlacement {
    static func picker(size:CGSize,at point:CGPoint,visible:CGRect) -> CGPoint? {
        guard point.x.isFinite,point.y.isFinite else { return nil }
        let gap:CGFloat = 14
        let right = point.x + gap
        let left = point.x - gap - size.width
        let x = right + size.width <= visible.maxX - 8 ? right :
            left >= visible.minX + 8 ? left : point.x - size.width / 2
        let y:CGFloat
        if x < point.x && x + size.width > point.x && point.y - gap - size.height >= visible.minY + 8 {
            y = point.y - gap - size.height
        } else if x < point.x && x + size.width > point.x && point.y + gap + size.height <= visible.maxY - 8 {
            y = point.y + gap
        } else { y = point.y - size.height * 0.77 }
        return fit(CGPoint(x:x,y:y),size:size,visible:visible)
    }

    static func level(size:CGSize,position:LevelPosition,visible:CGRect) -> CGPoint? {
        let y = position == .top ? visible.maxY - 38 - size.height : visible.minY + 38
        return fit(CGPoint(x:visible.midX - size.width/2,y:y),size:size,visible:visible)
    }

    private static func fit(_ proposed:CGPoint,size:CGSize,visible:CGRect) -> CGPoint? {
        guard proposed.x.isFinite, proposed.y.isFinite, visible.minX.isFinite, visible.minY.isFinite,
              visible.maxX.isFinite, visible.maxY.isFinite, size.width > 0, size.height > 0,
              size.width <= visible.width, size.height <= visible.height else { return nil }
        let padX = min(8,(visible.width - size.width)/2)
        let padY = min(8,(visible.height - size.height)/2)
        return CGPoint(x:max(visible.minX + padX,min(proposed.x,visible.maxX - size.width - padX)),
                       y:max(visible.minY + padY,min(proposed.y,visible.maxY - size.height - padY)))
    }
}

/// Place once at the opening pointer location. SwiftUI may reuse the same
/// window, so a delayed layout must still belong to the original picker.
struct PickerPlacement:NSViewRepresentable {
    let session:UUID
    let point:CGPoint

    final class Probe:NSView {
        var session:UUID?
        var point:CGPoint?
        var placed:UUID?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { placed = nil } else { schedule() }
        }
        func schedule() {
            guard let session, placed != session, window != nil else { return }
            Task { @MainActor [weak self] in
                guard let self, self.session == session, self.placed != session, let window = self.window,
                      let point = self.point,
                      let screen = NSScreen.screens.first(where:{ $0.frame.contains(point) }) ?? window.screen,
                      let origin = PanelPlacement.picker(size:window.frame.size,at:point,visible:screen.visibleFrame) else { return }
                self.placed = session
                window.setFrameOrigin(origin)
            }
        }
    }
    func makeNSView(context:Context) -> Probe { Probe() }
    func updateNSView(_ view:Probe,context:Context) {
        view.point = point
        view.session = session
        view.schedule()
    }
    static func dismantleNSView(_ view:Probe,coordinator:()) { view.session = nil }
}
