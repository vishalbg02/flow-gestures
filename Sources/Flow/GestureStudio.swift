import SwiftUI
import FlowCore

/// Keyboard and accessibility actions move one meaningful preview step.
struct PadPreview {
    let match: Match
    let precise: Bool

    var adjustable: Bool {
        switch match.action {
        case .volume, .brightness, .keylight, .micLevel, .warmth, .zoom, .tabs, .history, .tracks, .seek, .apps, .desktops, .window: true
        case .keys: match.detail?.backward != nil
        case .tools: match.tools.count > 1
        case .off, .play, .mute, .mic, .shortcut, .overview, .windows, .reveal, .screenshot, .lock, .next, .previous, .launcher, .fullScreen, .minimize,
             .copy, .paste, .undo, .redo, .newTab, .closeTab, .reopenTab, .spotlight, .awake, .displayOff: false
        }
    }

    func step(from level: Double, increasing: Bool) -> Double? {
        guard adjustable else { return nil }
        let direction = increasing ? 1 : -1
        switch match.action {
        case .volume, .brightness, .keylight, .micLevel, .warmth:
            return LiveRoute.level(base:level,change:Double(direction) / (precise ? 64 : 16),
                                   precise:precise,minimum:match.action == .brightness ? 0.05 : 0)
        case .tools:
            let count = match.tools.count
            let index = max(0,min(count-1,Int(level * Double(count))))
            let next = index + direction
            guard match.tools.indices.contains(next) else { return level }
            return (Double(next) + 0.5) / Double(count)
        case .tracks:
            // The middle band represents "Now playing" in Studio.readout.
            let current = level < 0.38 ? 0.0 : level > 0.62 ? 1.0 : 0.5
            return max(0,min(1,current + Double(direction) * 0.5))
        // One of two results. There is no level between them.
        case .zoom, .tabs, .history, .seek, .apps, .desktops, .window, .keys: return increasing ? 1 : 0
        case .off, .play, .mute, .mic, .shortcut, .overview, .windows, .reveal, .screenshot, .lock, .next, .previous, .launcher, .fullScreen, .minimize,
             .copy, .paste, .undo, .redo, .newTab, .closeTab, .reopenTab, .spotlight, .awake, .displayOff: return nil
        }
    }
}

/// Easy or Precise, for every profile. Actions stay the same.
struct GestureStyle: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    var compact = false
    var changed: () -> Void = {}
    var body: some View {
        Seam(height:compact ? 74:104) {
            slab(true,"Easy","One slide along the edge. Quickest, but pointing there can also react.")
        } right: {
            slab(false,"Precise","Move in, then turn. Hard to start by accident.")
        }.disabled(m.lesson.running)
            .accessibilityElement(children:.contain).accessibilityLabel("Gesture style")
    }
    private func slab(_ easy: Bool, _ name: String, _ detail: String) -> some View {
        let on = m.config.usesEasy == easy
        let shape = Block(leading:!easy,trailing:easy,radius:16)
        return Button {
            guard !on else { return }
            withAnimation(reduced || m.reduce ? nil:Ink.glide) { m.setEasy(easy) }
            if m.config.usesEasy == easy { changed() }
        } label: {
            HStack(spacing:compact ? 12:16) {
                StylePath(easy:easy,selected:on).frame(height:compact ? 42:62)
                VStack(alignment:.leading,spacing:compact ? 2:4) {
                    HStack(spacing:7) {
                        Text(name).font(Ink.title(compact ? 15:18))
                        if on { Image(systemName:"checkmark").font(.system(size:compact ? 11:13,weight:.heavy)).accessibilityHidden(true) }
                    }
                    Text(detail).font(.system(size:12,weight:.medium)).lineLimit(2).multilineTextAlignment(.leading)
                        .foregroundStyle(on ? AnyShapeStyle(.white):AnyShapeStyle(.soft)).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
            }.foregroundStyle(on ? Color.white:.primary)
                .padding(.leading,easy ? (compact ? 14:20):(compact ? 32:46)).padding(.trailing,easy ? (compact ? 24:34):16)
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                .background(on ? Ink.action:Ink.card(scheme),in:shape)
        }.buttonStyle(PaperPress(shape:shape))
            .accessibilityLabel(name + ". " + detail).accessibilityAddTraits(on ? .isSelected:[])
            .help("Choose how edge gestures start in every app. Your actions stay the same.")
    }
}

struct GestureStudio: View {
    @EnvironmentObject var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @Namespace private var picked
    @State private var showActivationHelp = false
    @State private var moreOptions = false
    @State private var confirmPractice = false
    @State private var slider:Double?
    @State private var enabledRules = [String:Match]()
    /// Keys and shortcuts stay here until they are complete enough to review.
    @State private var choosing: Action?
    @State private var pending: ActionDetail?
    var edge: Trigger { m.edge }
    var match: Match { m.config.resolve(edge,app:m.selected) }
    var action: Action { match.action }
    var tuning: Tuning { m.config.tuning(for:edge,app:m.selected) }
    var gain: Double { slider ?? tuning.gain }
    var edgeKey: String { m.selected + edge.rawValue }
    var overridden: Bool { m.selected != "*" && (m.profile.bindings[edge] != nil || m.profile.tuning?[edge] != nil) }

    var body: some View {
        GeometryReader { area in
            let short = area.size.height < 610
            let current = OverviewSession(m).profile
            ScrollView {
                VStack(alignment:.leading,spacing:Block.gap) {
                    GestureStyle(compact:short)
                    Seam(height:short ? 292:364,share:0.4) {
                        VStack(alignment:.leading,spacing:2) {
                            ForEach(Studio.edges) { edgeRow($0,short:short) }
                        }.padding(.leading,10).padding(.trailing,Block.limit-14).padding(.vertical,10)
                            .frame(maxWidth:.infinity,maxHeight:.infinity)
                            .background(Ink.card(scheme),in:Block(trailing:true))
                            .accessibilityElement(children:.contain).accessibilityLabel("Choose an edge")
                    } right: {
                        VStack(spacing:short ? 8:12) {
                            WelcomeTrackpad(config:m.config,edge:edge,action:action,forward:m.config.start + m.config.end <= 1 || !edge.vertical,tuning:tuning)
                                .id(edgeKey + tuning.caption).aspectRatio(1.62,contentMode:.fit)
                                .frame(maxHeight:short ? 104:158).accessibilityHidden(true)
                            let route = LiveRoute(edge,config:m.config,app:m.selected,pinned:nil,soundEnabled:true)
                            if action == .off { Text("Turn on this edge below to use it.").font(.system(size:14,weight:.semibold)) }
                            else { StepList(steps:route.steps(flipped:m.config.flip),label:route.movementHint) }
                            if !m.profile.excluded, LiveRoute(edge,config:m.config,app:m.selected,pinned:nil,soundEnabled:true).supported {
                                if current.id == m.selected {
                                    Button {
                                        if m.live { confirmPractice = true } else { practice() }
                                    } label: {
                                        Label("Try this edge",systemImage:"hand.point.up.left")
                                    }.buttonStyle(PrimaryButton())
                                        .disabled(!m.canUseTools || m.picker != nil || m.sound.pending)
                                        .help(m.live ? "Stop gestures to practice on your trackpad." : "Practice on your trackpad without changing anything.")
                                } else {
                                    Text(m.pinned == nil ? "Practice is available for the active profile." : "Choose the pinned profile to practice.")
                                        .font(.callout).opacity(0.86)
                                        .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                                }
                            }
                        }.foregroundStyle(.white).padding(.leading,Block.limit+8).padding(.trailing,20).padding(.vertical,14)
                            .frame(maxWidth:.infinity,maxHeight:.infinity)
                            .background(Ink.slab,in:Block(leading:true))
                            .environment(\.colorScheme,.dark)
                    }
                    inspector(short)
                    HStack(spacing:10) {
                        Button("Double taps…",systemImage:"hand.tap") { m.edit() }
                            .help("Choose actions for two taps in a corner or at the bottom center.")
                        Button("Trackpad area…",systemImage:"rectangle.dashed") { m.edit(); m.editorTab = 2 }
                            .help("Change where gestures can begin on the physical trackpad.")
                        Spacer()
                        if m.profile.excluded { Text("This app is excluded.").foregroundStyle(.soft) }
                    }.buttonStyle(.quiet)
                }.frame(maxWidth:900).padding(.horizontal,26).padding(.top,12)
                    .padding(.bottom,24).frame(maxWidth:.infinity)
            }
        }.onChange(of:edgeKey) { _,_ in slider = nil; moreOptions = false; choosing = nil; pending = nil }
        .onChange(of:m.draft == nil) { _,closed in if closed { choosing = nil; pending = nil } }
        .alert("Stop gestures to practice?",isPresented:$confirmPractice) {
            Button("Cancel",role:.cancel) {}
            Button("Stop and practice") { practice() }
        } message: {
            Text("You can try this gesture without changing anything on your Mac. Turn gestures back on when you finish.")
        }
    }

    private func edgeRow(_ item: Trigger, short: Bool) -> some View {
        let active = edge == item
        let rule = m.config.resolve(item,app:m.selected)
        return Button {
            withAnimation(reduce || m.reduce ? nil:Ink.glide) {
                slider = nil
                m.edge = item
            }
        } label: {
            HStack(spacing:13) {
                EdgeGlyph(edge:item,action:rule.action,width:36,raised:active)
                VStack(alignment:.leading,spacing:1) {
                    Text(rule.title).font(.system(size:15,weight:.bold)).lineLimit(1)
                    Text(item.rawValue).font(.system(size:12,weight:.medium))
                        .foregroundStyle(.soft)
                }
                Spacer(minLength:0)
            }.padding(.leading,16).padding(.trailing,20).frame(height:short ? 60:78)
                .background { if active { PickedRow().matchedGeometryEffect(id:"edge",in:picked) } }
        }.buttonStyle(PaperPress(shape:Cut(radius:10))).accessibilityAddTraits(active ? .isSelected:[])
            .accessibilityLabel(item.rawValue + ", " + rule.title)
            .help("See the movement and choose what this edge controls.")
    }

    private func practice() {
        guard m.canUseTools, !m.sound.pending, m.picker == nil,
              OverviewSession(m).profile.id == m.selected, !m.profile.excluded else { return }
        m.lessonEdge = edge
        m.page = .setup
    }

    private func choose(_ change: Action) {
        guard change.needsDetail else { choosing = nil; pending = nil; save(change); return }
        choosing = change
        pending = change == action ? match.detail : nil
    }
    private func save(_ change: Action? = nil, _ tune: Tuning? = nil, detail: ActionDetail? = nil, inherit: Bool = false) {
        var next = m.config
        next.update(edge,app:m.selected,action:change,detail:detail,tuning:tune,inherit:inherit)
        slider = nil
        if next != m.config {
            m.stop(); m.picker = nil
            m.editorTab = 3; m.draft = next
        }
    }
    private func inspector(_ short: Bool) -> some View {
        let height: CGFloat = short ? 40:46
        let shown = choosing ?? action
        let detail = choosing == nil ? match.detail : pending
        return VStack(spacing:0) {
            HStack(spacing:14) {
                Text(edge.rawValue).font(Ink.title(17)).accessibilityAddTraits(.isHeader)
                Spacer()
                if overridden { Button("Use default") { save(inherit:true) }.buttonStyle(.quietSmall).help("Use the Default action and movement for this edge again.") }
                Toggle(action == .off ? "Off":"On",isOn:Binding(get:{action != .off},set:{ on in
                    if !on { enabledRules[edgeKey] = match }
                    choosing = nil; pending = nil
                    let earlier = enabledRules[edgeKey] ?? Config.personal.resolve(edge,app:"*")
                    save(on ? earlier.action:.off,detail:on ? earlier.detail:nil)
                })).toggleStyle(CutToggle()).accessibilityLabel("Enable " + edge.rawValue.lowercased())
                    .help("Turn this edge on or off for the selected profile.")
            }.frame(height:short ? 43:54).disabled(m.profile.excluded)
            PaperLine()
            row(shown.icon,"What this edge does",height) {
                Picker("Action",selection:Binding(get:{shown},set:{choose($0)})) {
                    ActionChoices(trigger:edge) { $0 }
                }.labelsHidden().pickerStyle(.menu).fixedSize().paperMenu()
                    .help("Choose what happens when FLOW recognizes this gesture.")
            }
            if shown.needsDetail || shown.needsAccess {
                VStack(alignment:.leading,spacing:10) {
                    ActionDetailEditor(action:shown,trigger:edge,flipped:m.config.flip,detail:Binding(get:{ detail },set:{ value in
                        choosing = shown; pending = value
                    })).id(edgeKey + shown.rawValue)
                    if choosing != nil {
                        HStack {
                            Button("Cancel") { choosing = nil; pending = nil }.buttonStyle(.quiet)
                                .help("Keep the action saved for this edge.")
                            Spacer()
                            Button("Review changes") { save(shown,detail:pending) }.buttonStyle(PrimaryButton())
                                .disabled(pending?.used(by:shown) == nil || (shown == action && pending == match.detail))
                                .help("Check this gesture before saving it.")
                        }
                    }
                }.padding(.leading,33).padding(.bottom,shown.needsDetail || choosing != nil ? 14:0).disabled(m.profile.excluded)
            }
            PaperLine()
            row("hand.draw","How the gesture starts",height) {
                Button { showActivationHelp = true } label: {
                    Image(systemName:"questionmark.circle")
                }.buttonStyle(FlowIconButton())
                    .accessibilityLabel("Activation tips and possible shortcut conflicts")
                    .help("Activation tips and possible shortcut conflicts")
                    .popover(isPresented:$showActivationHelp) {
                        VStack(alignment:.leading,spacing:10) {
                            Text(tuning.caption).font(.headline)
                            Text(LiveRoute(edge,config:m.config,app:m.selected,pinned:nil,soundEnabled:true)
                                .activationGuidance(config:m.config)).fixedSize(horizontal:false,vertical:true)
                        }.frame(width:260,alignment:.leading).padding(18)
                    }
                Menu {
                    Menu("Hold a key and slide") {
                        ForEach(Key.allCases,id:\.self) { key in
                            Button(key.rawValue) { save(nil,Tuning(key:key,fresh:false,gain:gain)) }
                        }
                    }
                    Menu("Timed slide (0.5 s)") {
                        ForEach(Key.allCases,id:\.self) { key in
                            Button(key.rawValue) { save(nil,Tuning(key:key,fresh:true,gain:gain)) }
                        }
                    }
                    Divider()
                    Button("Slide only") { save(nil,Tuning(key:nil,fresh:false,gain:gain)) }
                    if edge.vertical {
                        ForEach([150,300,500],id:\.self) { delay in
                            Button("Hold \(delay) ms + Slide") {
                                var mode = Tuning(key:nil,fresh:false,gain:gain)
                                mode.holdMS = delay; save(nil,mode)
                            }
                        }
                        Button("Inward turn") { save(nil,Tuning(key:nil,fresh:false,gain:gain,inward:true)) }
                    } else {
                        let key = tuning.bottomTapKey ?? tuning.key ?? .option
                        if edge == .bottom {
                            Button("Center turn · No key") { save(nil,.bottomCenter(from:tuning)) }
                        }
                        Button("Hold " + key.rawValue + " and turn inward") {
                            save(nil,Tuning(key:key,fresh:false,gain:gain,inward:true))
                        }
                        if key != .option {
                            Button("Timed " + key.rawValue + " turn (0.5 s)") {
                                save(nil,Tuning(key:key,fresh:true,gain:gain,inward:true))
                            }
                        }
                    }
                } label: { Text(tuning.caption.replacingOccurrences(of:"Fresh ",with:"Press ")) }.menuStyle(.borderlessButton).fixedSize().paperMenu()
                    .help("Choose the movement and any key you need to hold. Inward turns help prevent accidental actions while pointing.")
            }
            if action.isLevel {
                PaperLine()
                DisclosureGroup(isExpanded:$moreOptions) {
                    sensitivity(height)
                } label: {
                    HStack {
                        Text("Sensitivity")
                        Spacer()
                        Text("\(Int((gain*100).rounded()))%").monospacedDigit().foregroundStyle(.soft)
                    }.frame(minHeight:height-8)
                        .help("Adjust how far you slide to change the level.")
                }.disclosureGroupStyle(PaperDisclosure()).font(.system(size:15)).padding(.vertical,4).disabled(m.profile.excluded)
            }
        }
        .padding(.horizontal,20)
        .background { FlowSurface(radius:16) }
    }

    private func sensitivity(_ height:CGFloat) -> some View {
        HStack(spacing:14) {
            Text("Higher sensitivity changes the level with a shorter slide.")
                .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
            Spacer()
            Button("Calibrate…") { if m.live { confirmPractice = true } else { practice() } }.buttonStyle(.quiet)
                .disabled(!m.canUseTools || m.picker != nil || m.sound.pending)
                .help("Open Learn FLOW, where a few practice slides suggest a sensitivity.")
            Slider(value:Binding(get:{gain},set:{ newValue in
                slider = (newValue*60).rounded()/60
            }),in:0.5...2,onEditingChanged:{ editing in
                if !editing, let slider {
                    var tune = tuning
                    tune.gain = slider
                    save(nil,tune)
                }
            }) { Text("Sensitivity") }.labelsHidden().frame(width:176).tint(Ink.action)
        }.frame(minHeight:height).padding(.bottom,8)
    }

    private func row<V:View>(_ symbol:String,_ name:String,_ height: CGFloat,@ViewBuilder control:()->V) -> some View {
        HStack(spacing:12) {
            Image(systemName:symbol).fontWeight(.semibold).foregroundStyle(.soft).frame(width:21).accessibilityHidden(true)
            Text(name)
            Spacer()
            control()
        }.font(.system(size:15)).frame(height:height).disabled(m.profile.excluded)
    }
}
