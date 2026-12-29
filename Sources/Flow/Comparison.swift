import SwiftUI
import FlowCore

struct Comparison: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var path = Movement.turn
    @State private var up = true
    @State private var replay = 0
    @State private var position = 40
    private var edge: Trigger { m.edge == .left ? .left : .right }
    private var match: Match { m.config.resolve(edge,app:m.selected) }
    private var tune: Tuning { m.config.tuning(for:edge,app:m.selected) }
    private var still: Bool { reduce || m.reduce }
    private var blocked: Bool { match.action == .off }
    var body: some View {
        let frames = path.frames(edge:edge,up:up,config:m.config)
        let straight = Movement.match(frames,edge:edge,config:m.config,turn:false)
        let turn = Movement.match(frames,edge:edge,config:m.config,turn:true)
        VStack(alignment:.leading,spacing:17) {
            HStack {
                CutTabs("Movement",Movement.allCases.map { ($0,$0.rawValue) },selection:$path)
                Spacer()
                Picker("Edge",selection:$m.edge) {
                    Text("Left edge").tag(Trigger.left)
                    Text("Right edge").tag(Trigger.right)
                }.labelsHidden().fixedSize().paperMenu()
                Button(up ? "Up ↑" : "Down ↓") { up.toggle() }.buttonStyle(.quiet)
            }
            HStack(spacing:24) {
                diagram(frames).aspectRatio(1.69,contentMode:.fit).frame(minWidth:200,maxWidth:345)
                VStack(alignment:.leading,spacing:12) {
                    Label("Simulation",systemImage:"play.circle").font(.callout.weight(.semibold)).foregroundStyle(.ink)
                    Text(path.rawValue).font(Ink.title(21))
                    Text(path.explanation).fixedSize(horizontal:false,vertical:true).foregroundStyle(.soft)
                    if !still {
                        Button("Replay",systemImage:"arrow.clockwise") { replay += 1 }.buttonStyle(PrimaryButton())
                    }
                }.frame(minWidth:185,maxWidth:.infinity,alignment:.leading)
            }
            .padding(23).background(FlowSurface(radius:16))
            Text("Same movement, two rules").font(Ink.title(15))
            HStack(spacing:12) {
                result("Slide only",straight)
                result("Inward turn",turn)
            }
            Text("Both rules use the same simulated path without a modifier. No input is captured and no system action runs.")
                .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
            PaperLine()
            HStack(spacing:12) {
                VStack(alignment:.leading,spacing:4) {
                    Text(m.profile.name+" • "+match.title).font(.headline)
                    Text(blocked ? match.reason : "Current activation • "+tune.caption).foregroundStyle(.soft)
                }.fixedSize(horizontal:false,vertical:true)
                Spacer()
                if tune.usesTurn && !blocked {
                    Button("Free practice") { m.guided = false; m.page = .test }.buttonStyle(PrimaryButton())
                } else if !blocked {
                    Button("Use inward turn") {
                        var next = m.config
                        next.update(edge,app:m.selected,tuning:Tuning(key:nil,fresh:false,gain:tune.gain,inward:true))
                        m.editorTab = 3; m.draft = next
                    }.buttonStyle(PrimaryButton())
                }
                Button("Edit edge") { m.page = .gestures }.buttonStyle(.quiet)
            }
            Text(blocked ? "Enable the edge in Gestures to practice." :
                 (m.selected == "*" ? "Default also applies to profiles that inherit this activation." : "Changing activation here affects only this profile.") +
                 " This comparison never sends a system command.").font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
        }
        .task(id:"\(edge.rawValue)-\(path.rawValue)-\(up)-\(replay)-\(still)") {
            guard !still else { position = 40; return }
            for i in 0...40 {
                guard !Task.isCancelled else { return }
                position = i
                do { try await Task.sleep(for:.milliseconds(35)) } catch { return }
            }
        }
    }
    private func diagram(_ frames: [Frame]) -> some View {
        let point = frames[position]
        return GlassPad(edge:edge,action:match.action,value:point.y,label:"",active:position < 40,showMeter:false)
            .overlay {
                GeometryReader { g in
                    ZStack {
                        ForEach(0..<frames.count,id:\.self) { i in
                            let f = frames[i]
                            Circle().fill(.white.opacity(i <= position ? 0.95 : 0.38))
                                .frame(width:i == 0 ? 9:4,height:i == 0 ? 9:4)
                                .position(x:f.x*g.size.width,y:(1-f.y)*g.size.height)
                        }
                        Circle().fill(Ink.azure).frame(width:14,height:14)
                            .overlay(Circle().stroke(.white,lineWidth:2))
                            .position(x:point.x*g.size.width,y:(1-point.y)*g.size.height)
                    }
                }
            }
            .environment(\.colorScheme,.dark)
            .accessibilityHidden(true)
    }
    private func result(_ label: String, _ detection: Detection?) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Text(label).font(.headline)
            HStack(spacing:7) {
                Image(systemName:detection == nil ? "minus.circle":"checkmark.circle.fill")
                    .foregroundStyle(detection == nil ? PaperInk.soft:.ink)
                Text(detection == nil ? "Ignored" : "Recognized").font(.body.weight(.medium))
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(16)
            .background(FlowSurface(radius:12))
    }
}
