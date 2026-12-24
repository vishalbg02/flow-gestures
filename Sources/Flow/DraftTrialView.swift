import SwiftUI
import FlowCore

/// Receives a proposed configuration only. No edit, save or live action path.
struct DraftTrialView:View {
    let proposal:GestureAudit.Proposal
    @ObservedObject var session:Session
    @EnvironmentObject private var m:Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var selected:Trigger?
    @State private var started:Trigger?
    @State private var saveFailed = false
    private var nextEdge:Trigger? { session.remainingTrialEdge(proposal.changed) }
    private var edge:Trigger { selected ?? proposal.changed.first ?? .right }
    private var positive:Bool { !session.running || session.checks.isEmpty }
    private var direction:String { edge.vertical ? (positive ? "up":"down") : (positive ? "right":"left") }
    private var inward:String { edge.vertical ? (edge == .right ? "left":"right") : (edge == .top ? "down":"up") }
    private var mode:Tuning { proposal.draft.tuning(for:edge,app:"*") }
    private var key:String? { mode.key?.rawValue }
    private var done:Bool { started == edge && !session.running && session.checks.count == 2 && session.trigger == edge }
    private var origin:String {
        if edge == .bottom && key == nil { return "No key. Touch the very bottom center with one finger." }
        let target = edge.rawValue.lowercased()
        if let key, !mode.fresh { return "Hold \(key). Touch the middle of the \(target) when ready." }
        if let key { return "Hover over the middle of the \(target). Press \(key) and touch right away." }
        return "Place one finger at the dot on the \(target)."
    }
    private var hint:String {
        guard session.running else {
            if done {
                if saveFailed { return "Couldn’t save the counts. Try again or close to discard." }
                return nextEdge == nil ? "All edges complete. Save counts on this Mac or close to discard." : "Both directions worked. Take your time before the next edge."
            }
            if started == edge, session.status != "Preview stopped." { return session.status }
            return "Watch the dot, then press Start when you’re ready."
        }
        if session.pausedForReading { return "Take your time. Resume when you’re ready." }
        if let key, session.turnCue == .touch, session.held {
            if !mode.fresh { return "Keep \(key) held. Touch the dot when ready." }
            return session.fresh ? "Touch the dot now. Keep \(key) held." : "Release \(key) before your next turn."
        }
        if !session.turnTip.isEmpty { return session.turnTip }
        switch session.turnCue {
        case .waiting: return "Lift your finger and release any keys."
        case .touch:
            if let key, !mode.fresh { return "Hold \(key) before touching. Take your time." }
            if let key { return "Ready? Press \(key) and touch within half a second." }
            return positive ? "Your turn. Start at the marked edge." : "First turn worked. Try the other direction."
        case .inward: return "Slide \(inward) a little farther."
        case .vertical: return "Turn \(direction) now. Keep touching."
        case .lift: return key == nil ? "Lift now." : "Lift your finger, then release the key."
        case .retry: return key == nil ? "Lift to try again." : "Lift your finger and release the key."
        }
    }
    private var keyCue:String? {
        guard let key, session.running, !session.pausedForReading else { return nil }
        switch session.turnCue {
        case .touch where session.held && !mode.fresh: return "Hold \(key)"
        case .touch where session.held && session.fresh: return "Touch now"
        case .touch where !session.held: return "Press \(key)"
        case .inward, .vertical, .lift: return "Hold \(key)"
        default: return "Release keys"
        }
    }

    private func attempts(_ index:Int) -> String {
        let direction = edge.vertical ? (index == 0 ? "Up":"Down") : (index == 0 ? "Right":"Left")
        let count = session.turnAttempts[index]
        return "\(direction) · \(count) " + (count == 1 ? "try":"tries")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Label("Try without saving",systemImage:"hand.draw").font(.title2.bold())
                if proposal.changed.count > 1 {
                    Text("\(session.trialResults.count) of \(proposal.changed.count) edges").foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                Button("Close") { session.stop(); dismiss() }.keyboardShortcut(.cancelAction)
            }
            Picker("Edge",selection:Binding(get:{edge},set:{selected = $0; started = nil})) {
                ForEach(proposal.changed) { edge in Text((session.trialResults[edge] == nil ? "":"✓ ") + edge.rawValue).tag(edge) }
            }.labelsHidden().pickerStyle(.segmented).disabled(session.running)
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    Text(done ? "Both turns worked" : "Slide \(inward), then \(direction)").font(.title.bold())
                    Spacer()
                    if let keyCue {
                        Label(keyCue,systemImage:"keyboard").font(.callout.bold())
                            .padding(.horizontal,10).padding(.vertical,5)
                            .background(.cyan.opacity(0.20),in:Capsule())
                    }
                    if !done { Text(positive ? "1 of 2":"2 of 2").monospacedDigit() }
                }
                HStack(spacing:18) {
                    DraftPad(edge:edge,positive:positive,config:proposal.draft,session:session)
                        .frame(width:240,height:150)
                    if done {
                        VStack(alignment:.leading,spacing:8) {
                            Label(attempts(0),systemImage:"checkmark")
                            Label(attempts(1),systemImage:"checkmark")
                        }
                    } else {
                        VStack(alignment:.leading,spacing:13) {
                            Text("1. " + origin)
                            Text("2. Move \(inward) \(mode.centerTurn ? "a little" : "about 1–2 cm"). Turn \(direction) at the green ring.")
                            Text(key == nil ? (edge == .bottom ? "3. Slide a fifth of the pad. Lift at the checkmark." : "3. Keep sliding. Lift at the checkmark.") : "3. At the checkmark, lift your finger first. Then release the key.")
                        }
                    }
                }.font(.body.weight(.medium)).fixedSize(horizontal:false,vertical:true)
                Divider().overlay(.white.opacity(0.2))
                HStack {
                    Text(hint).font(.headline).fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    if session.running {
                        if session.pausedForReading { Button("Resume") { session.resumeReading() }.buttonStyle(PrimaryButton()) }
                        Button("Stop") { session.stop() }.controlSize(.large)
                    } else if done {
                        if let nextEdge {
                            Button("Next edge") { selected = nextEdge; started = nil }
                                .buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
                        } else {
                            Button("Save counts & close") {
                                do {
                                    try session.saveTrialCounts(proposal.changed,to:Session.folder)
                                    dismiss()
                                } catch { saveFailed = true }
                            }.buttonStyle(PrimaryButton())
                        }
                    } else {
                        Button("Start") {
                            guard !m.paused, !m.live, m.picker == nil, m.draft == nil, !session.running else { return }
                            saveFailed = false
                            started = edge
                            session.start(config:proposal.draft,app:"*",guided:false,edge:edge,check:true,quick:true,draftPractice:true)
                        }.buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
                    }
                }.frame(minHeight:44)
            }.padding(20).foregroundStyle(.white).background(LinearGradient(colors:[Color(rgb:0x0a1a34),Color(rgb:0x103d65)],
                startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:18))
            Label(done && nextEdge == nil ? "Saved locally with version, date, edges, activation methods, tries and retry reasons. Settings stay the same." :
                  "Practice only. Actions and pointer filtering are off. Close to discard.",systemImage:"checkmark.shield")
                .font(.callout).foregroundStyle(.secondary)
        }.padding(22).frame(width:604)
        .onDisappear { session.dismissDraftPractice() }
    }
}

private struct DraftPad:View {
    let edge:Trigger
    let positive:Bool
    let config:Config
    @ObservedObject var session:Session
    @EnvironmentObject private var m:Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var step = 0
    private var showDemo:Bool { !session.running && !reduced && !m.reduce && session.point == nil && !session.pausedForReading }
    var body:some View {
        let path = Movement.turn.frames(edge:edge,up:positive,config:config)
        let i = showDemo ? min(step,path.count-1) : 0
        let sample = path[i]
        let point = session.point ?? CGPoint(x:sample.x,y:1-sample.y)
        let lift = session.point == nil ? i == path.count-1 : session.turnCue == .lift
        let turn = session.point == nil ? i >= 12 : session.turnCue == .vertical
        let color:Color = lift || turn ? .green : session.turnCue == .retry && session.point != nil ? .orange:.cyan
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let end = path[path.count-1]
            ZStack {
                RoundedRectangle(cornerRadius:15).fill(.white.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius:15).stroke(.white.opacity(0.5)))
                Path { p in
                    p.move(to:CGPoint(x:path[0].x*w,y:(1-path[0].y)*h))
                    for f in path.dropFirst() { p.addLine(to:CGPoint(x:f.x*w,y:(1-f.y)*h)) }
                }.stroke(.white,style:StrokeStyle(lineWidth:3,lineCap:.round))
                Image(systemName:edge.vertical ? (positive ? "chevron.up":"chevron.down") : (positive ? "chevron.right":"chevron.left"))
                    .font(.headline.bold()).position(x:end.x*w,y:(1-end.y)*h)
                let bend = path[12]
                Circle().stroke(.green,lineWidth:2).frame(width:11,height:11)
                    .position(x:bend.x*w,y:(1-bend.y)*h)
                Circle().stroke(.cyan,lineWidth:2).frame(width:14,height:14)
                    .position(x:path[0].x*w,y:(1-path[0].y)*h)
                Circle().fill(color).frame(width:lift ? 25:16,height:lift ? 25:16)
                    .overlay(Circle().stroke(.white,lineWidth:2))
                    .overlay { if lift { Image(systemName:"checkmark").font(.headline.bold()) } }
                    .position(x:w*point.x,y:h*point.y)
            }
        }.accessibilityHidden(true)
        .task(id:"\(edge)-\(positive)-\(showDemo)") {
            step = 0
            guard showDemo else { return }
            while !Task.isCancelled {
                for i in path.indices {
                    guard !Task.isCancelled else { return }
                    step = i
                    do { try await Task.sleep(for:.milliseconds(i == 0 || i == path.count-1 ? 850 : i == 12 ? 350:40)) }
                    catch { return }
                }
            }
        }
    }
}
