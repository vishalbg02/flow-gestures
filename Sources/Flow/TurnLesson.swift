import SwiftUI
import FlowCore

struct TurnLesson: View {
    @EnvironmentObject private var m: Workspace
    @ObservedObject var session: Session
    let edge: Trigger
    @Binding var more: Bool
    @State private var showApps = false
    private var right: Bool { edge == .right }
    private var up: Bool { !session.running || session.checks.isEmpty }
    private var across: String { right ? "left":"right" }
    private var direction: String { up ? "up":"down" }
    private var complete: Bool {
        session.quickTurn && !session.running && session.checks.count == 2 && session.trigger == edge
    }
    private var active: Bool { session.running && !session.pausedForReading }
    private var cue: Session.TurnCue { active ? session.turnCue : .waiting }
    private var startY: Double {
        let c = m.config
        let margin = c.excludeCorners == true ? c.width : 0.04
        let lower = max(c.start,margin+0.006)
        let upper = min(c.end,1-(right ? c.width : margin)-0.006)
        return 1 - min(upper,max(lower,0.5))
    }
    private var first: String {
        let spot = abs(startY-0.5) < 0.03 ? "halfway up the" : "at the dot on the"
        return "Touch \(spot) \(right ? "right" : "left") edge."
    }
    private var hint: String {
        if !session.running {
            return session.quickTurn && !complete && session.status != "Preview stopped." ? session.status :
                "Watch the dot first. Press Start when you’re ready."
        }
        if session.pausedForReading { return "Take your time. Resume when you’re ready." }
        if !session.turnTip.isEmpty { return session.turnTip }
        switch cue {
        case .waiting: return "Lift your finger for a moment…"
        case .touch: return up ? "Your turn. Start where the blue dot is." : "Up worked! Start at the same spot and turn down."
        case .inward: return "Keep touching. Slide \(across) a little."
        case .vertical: return "Green means turn now. Slide \(direction)."
        case .lift: return "That’s it. Lift your finger now."
        case .retry: return "Lift your finger. You can try again."
        }
    }

    var body: some View {
        if showApps && !session.running {
            AppTurnPreview(edge:edge,visible:$showApps)
        } else {
            lesson
        }
    }

    @ViewBuilder private var lesson: some View {
        if complete {
            Card {
                VStack(spacing:16) {
                    Image(systemName:"checkmark.circle.fill").font(.system(size:50)).foregroundStyle(.green)
                    Text("Both turns worked").font(.largeTitle.bold())
                    Text("Up and down recognized. You’re done.").foregroundStyle(.secondary)
                    if session.status.contains("Couldn’t save") { Text(session.status).font(.callout) }
                    Button("Try again") { start() }.buttonStyle(PrimaryButton())
                }.frame(maxWidth:.infinity).padding(.vertical,36)
            }
        } else {
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Label("Use your Mac’s trackpad",systemImage:"hand.point.up.left.fill")
                        .font(.headline).foregroundStyle(.cyan)
                    Spacer()
                    Text(up ? "1 of 2" : "2 of 2").font(.subheadline.bold()).monospacedDigit()
                }
                Text("Slide \(across), then \(direction)").font(.system(size:30,weight:.bold))
                HStack(spacing:20) {
                    LessonPad(right:right,up:up,originY:startY,live:session.point,
                              cue:cue,still:m.reduce || session.pausedForReading)
                        .aspectRatio(1.62,contentMode:.fit).frame(minWidth:175,maxWidth:348)
                    VStack(alignment:.leading,spacing:15) {
                        step(1,first,lit:cue == .touch)
                        step(2,"Slide \(across) about 1–2 cm. The dot turns green.",lit:cue == .inward)
                        step(3,"Go \(direction) without lifting. Lift at the checkmark.",lit:cue == .vertical || cue == .lift)
                    }.frame(minWidth:200,maxWidth:.infinity,alignment:.leading)
                }
                Text("One finger. No clicking or keys.").font(.body.weight(.medium))
                    .foregroundStyle(.white.opacity(0.82))
                Divider().overlay(.white.opacity(0.2))
                HStack(spacing:15) {
                    Text(hint).font(.system(size:15,weight:.semibold))
                        .foregroundStyle(cue == .lift ? Color.mint : Color.white)
                        .fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                    if session.running {
                        if session.pausedForReading {
                            Button("Resume") { session.resumeReading() }.buttonStyle(PrimaryButton())
                        }
                        Button("Stop") { session.stop() }.keyboardShortcut(.cancelAction).controlSize(.large)
                    } else {
                        Button { start() } label: { Label("Start",systemImage:"play.fill") }
                            .buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
                    }
                }.frame(minHeight:44)
            }
            .padding(22).frame(maxWidth:.infinity,alignment:.leading)
            .background(LinearGradient(colors:[Color(rgb:0x0a1a34),Color(rgb:0x103d65)],
                       startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:22))
            .foregroundStyle(.white)
        }
        HStack {
            Label("Practice only. Volume and pointer filtering stay off.",systemImage:"checkmark.shield")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Spacer()
            if !session.running {
                Button("More options") { more = true }.buttonStyle(.link)
            }
        }
        if !session.running {
            HStack(spacing:12) {
                if let summary = session.lastTurns, summary.edge == edge.rawValue {
                    VStack(alignment:.leading,spacing:4) {
                        Text("Last practice · \(summary.edge)").font(.headline)
                        Text("Up in \(tries(summary.upAttempts))  ·  Down in \(tries(summary.downAttempts))")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Explore your app rules").font(.headline)
                }
                Spacer()
                Button("Preview apps",systemImage:"square.grid.2x2") { showApps = true }
                    .controlSize(.large)
            }.padding(14).background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:14))
        }
        if !session.running && !complete {
            Button("Check all gestures automatically",systemImage:"checkmark.shield") { m.page = .audit }.buttonStyle(.link)
            Text("FLOW saves tries and retry reasons on this Mac. Finger positions aren’t saved.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func tries(_ value:Int) -> String { value == 1 ? "1 try" : "\(value) tries" }
    private func step(_ index:Int,_ title:String,lit:Bool) -> some View {
        HStack(alignment:.center,spacing:10) {
            Text("\(index)").font(.system(size:14,weight:.bold))
                .foregroundStyle(lit ? Color(rgb:0x10223c) : Color.white)
                .frame(width:26,height:26).background(lit ? Color.cyan : Color.white.opacity(0.14),in:Circle())
            Text(title).font(.system(size:16,weight:.medium)).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func start() {
        session.start(config:m.config,app:m.selected,guided:false,edge:edge,check:true,quick:true)
    }
}

private struct LessonPad: View {
    let right,up: Bool
    let originY: Double
    let live: CGPoint?
    let cue: Session.TurnCue
    let still: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @State private var progress = 0.0
    private func marker(turned:Bool,lift:Bool,invalid:Bool) -> some View {
        let color:Color = invalid ? .orange : turned ? .green : .cyan
        return Circle().fill(color).frame(width:lift ? 25 : 17,height:lift ? 25 : 17)
            .overlay(Circle().stroke(.white,lineWidth:2))
            .overlay {
                if lift { Image(systemName:"checkmark").font(.system(size:14,weight:.bold)).foregroundStyle(.white) }
            }.shadow(color:color.opacity(0.6),radius:5)
    }
    private var animate: Bool { !still && !reduce && phase == .active && live == nil && cue != .retry }
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let x = w * (right ? 0.947:0.053)
            let y = max(13,min(h-13,h*originY))
            let bend = x + (right ? -1:1)*w*0.08
            let end = max(10,min(h-10,y + (up ? -1:1)*h*0.20))
            let labelY = y + (up ? 1 : -1) * min(h*0.26, max(0,(up ? h-y : y)-12))
            let t = animate ? progress : 0
            let dotX = x+(bend-x)*min(t,1)
            let dotY = y+(end-y)*max(0,t-1)
            let shape = RoundedRectangle(cornerRadius:15)
            ZStack {
                shape.fill(LinearGradient(colors:[Color(rgb:0x425b75),Color(rgb:0x233951)],
                                           startPoint:.topLeading,endPoint:.bottomTrailing))
                shape.stroke(.white.opacity(0.5),lineWidth:1.4)
                Capsule().fill(.cyan.opacity(0.27)).frame(width:w*0.092,height:h*0.86)
                    .position(x:x,y:h/2)
                Path { path in
                    path.move(to:CGPoint(x:x,y:y))
                    path.addLine(to:CGPoint(x:bend,y:y))
                    path.addLine(to:CGPoint(x:bend,y:end))
                }.stroke(.white,style:StrokeStyle(lineWidth:3.5,lineCap:.round,lineJoin:.round))
                Image(systemName:up ? "chevron.up":"chevron.down").font(.system(size:16,weight:.bold))
                    .position(x:bend,y:end)
                Text(live == nil ? "Start here" : cue == .lift ? "Lift now" : cue == .retry ? "Lift to retry" : cue == .vertical ? (up ? "Go up ↑" : "Go down ↓") : (right ? "← Left" : "Right →"))
                    .font(.system(size:13,weight:.bold)).foregroundStyle(.white)
                    .position(x:w*(right ? 0.40:0.60),y:labelY)
                Path { p in
                    p.move(to:CGPoint(x:w*(right ? 0.40:0.60)+(right ? 39 : -39),y:labelY))
                    p.addLine(to:CGPoint(x:x+(right ? -10:10),y:y + (labelY-y)*0.24))
                }.stroke(.white.opacity(0.5),style:StrokeStyle(lineWidth:1.5,dash:[2,3]))
                Circle().fill(.blue).frame(width:15,height:15)
                    .overlay(Circle().stroke(.white,lineWidth:2)).position(x:x,y:y)
                if let live {
                    marker(turned:cue == .vertical || cue == .lift,lift:cue == .lift,invalid:cue == .retry)
                        .position(x:max(12,min(w-12,w*live.x)),y:max(12,min(h-12,h*live.y)))
                } else if animate {
                    marker(turned:t >= 1,lift:t >= 2,invalid:false).position(x:dotX,y:dotY)
                }
            }
        }
        .accessibilityHidden(true).allowsHitTesting(false)
        .task(id:"\(right)-\(up)-\(animate)") {
            progress = 0
            guard animate else { return }
            while !Task.isCancelled {
                for i in 0...60 {
                    guard !Task.isCancelled else { return }
                    progress = Double(i)/30
                    do { try await Task.sleep(for:.milliseconds(i == 0 ? 900 : i == 30 ? 400 : i == 60 ? 700 : 30)) }
                    catch { return }
                }
            }
        }
    }
}
