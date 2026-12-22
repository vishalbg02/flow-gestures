import SwiftUI
import FlowCore

/// The dotted guide is an illustration only. It never feeds the live input helper.
struct TurnGuide: View {
    let edge: Trigger
    var up: Bool? = nil
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @State private var progress = 1.0
    private var still: Bool { reduce || m.reduce || phase != .active }
    var body: some View {
        let upward = up ?? (m.config.start + m.config.end <= 1.0)
        let points = Movement.turn.frames(edge:edge,up:upward,config:m.config)
        let index = min(points.count-1,Int(progress * Double(points.count-1)))
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let first = CGPoint(x:points[0].x*w,y:(1-points[0].y)*h)
            let last = CGPoint(x:points[points.count-1].x*w,y:(1-points[points.count-1].y)*h)
            let p = CGPoint(x:points[index].x*w,y:(1-points[index].y)*h)
            let color = scheme == .light ? Color(rgb:0x164eab) : Color.white
            ZStack {
                Path { path in
                    path.move(to:first)
                    path.addLine(to:edge.vertical ? CGPoint(x:last.x,y:first.y) : CGPoint(x:first.x,y:last.y))
                    path.addLine(to:last)
                }.stroke(color.opacity(0.78),style:StrokeStyle(lineWidth:2.6,lineCap:.round,lineJoin:.round,dash:[2,5]))
                Circle().stroke(color,lineWidth:2).frame(width:8,height:8).position(first)
                Circle().fill(Color.cyan).frame(width:12,height:12)
                    .overlay(Circle().stroke(.white,lineWidth:2)).shadow(color:.blue,radius:4).position(p)
                Image(systemName:edge.vertical ? (upward ? "chevron.up":"chevron.down") : (upward ? "chevron.right":"chevron.left")).font(.system(size:14,weight:.bold))
                    .foregroundStyle(color).position(x:last.x + (edge.vertical ? 0 : upward ? 10:-10),y:last.y + (edge.vertical ? (upward ? -10:10):0))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id:"\(edge.rawValue)-\(upward)-\(still)") {
            progress = 1
            guard !still else { return }
            for _ in 0..<2 {
                for step in 0...40 {
                    guard !Task.isCancelled else { return }
                    progress = Double(step)/40
                    do { try await Task.sleep(for:.milliseconds(step == 12 ? 240:32)) } catch { return }
                }
                do { try await Task.sleep(for:.milliseconds(420)) } catch { return }
            }
        }
    }
}
