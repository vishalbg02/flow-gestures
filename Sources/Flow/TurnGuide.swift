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
    @State private var began: Date?
    private var still: Bool { reduce || m.reduce || phase != .active }
    /// Move in, wait at the bend, slide, rest.
    private static let pass = 1.94
    private static func progress(_ elapsed:Double) -> Double {
        guard elapsed < pass*2 else { return 1 }
        let t = max(0,elapsed).truncatingRemainder(dividingBy:pass), bend = 0.40
        return min(1,t < bend ? t/1.31 : max(bend,t-0.21)/1.31)
    }
    var body: some View {
        let upward = up ?? (m.config.start + m.config.end <= 1.0)
        let points = Movement.turn.frames(edge:edge,up:upward,config:m.config)
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let first = CGPoint(x:points[0].x*w,y:(1-points[0].y)*h)
            let last = CGPoint(x:points[points.count-1].x*w,y:(1-points[points.count-1].y)*h)
            let color = Color(rgb:scheme == .light ? 0x0c0d2b:0xffffff)
            let paper = Color(rgb:scheme == .light ? 0xe9ecfb:0x1d2047)
            let line = Path { path in
                path.move(to:first)
                path.addLine(to:edge.vertical ? CGPoint(x:last.x,y:first.y) : CGPoint(x:first.x,y:last.y))
                path.addLine(to:last)
            }
            ZStack {
                line.stroke(paper,style:StrokeStyle(lineWidth:9,lineCap:.round,lineJoin:.round))
                line.stroke(color,style:StrokeStyle(lineWidth:3,lineCap:.round,lineJoin:.round,dash:[2,6]))
                Circle().fill(paper).overlay(Circle().strokeBorder(color,lineWidth:2.5)).frame(width:12,height:12).position(first)
                Image(systemName:edge.vertical ? (upward ? "chevron.up":"chevron.down") : (upward ? "chevron.right":"chevron.left")).font(.system(size:14,weight:.heavy))
                    .foregroundStyle(color).position(x:last.x + (edge.vertical ? 0 : upward ? 10:-10),y:last.y + (edge.vertical ? (upward ? -10:10):0))
                TimelineView(.animation(paused:began == nil)) { time in
                    let progress = began.map { Self.progress(time.date.timeIntervalSince($0)) } ?? 1
                    // Between samples, so the finger moves at display rate.
                    let place = progress*Double(points.count-1), low = min(points.count-1,Int(place)), next = min(points.count-1,low+1)
                    let part = place-Double(low)
                    Circle().fill(Ink.cyan).overlay(Circle().strokeBorder(color,lineWidth:2.5)).frame(width:16,height:16)
                        .position(x:(points[low].x+(points[next].x-points[low].x)*part)*w,
                                  y:(1-points[low].y-(points[next].y-points[low].y)*part)*h)
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id:"\(edge.rawValue)-\(upward)-\(still)") {
            began = nil
            guard !still else { return }
            began = Date()
            do { try await Task.sleep(for:.seconds(Self.pass*2)) } catch { return }
            began = nil
        }
    }
}
