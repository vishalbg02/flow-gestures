import SwiftUI
import FlowCore

/// Keyboard and accessibility actions move one meaningful preview step.
struct PadPreview {
    let match: Match
    let precise: Bool

    var adjustable: Bool {
        switch match.action {
        case .volume, .brightness, .zoom, .tracks: true
        case .tools: match.tools.count > 1
        case .off, .play, .mute: false
        }
    }

    func step(from level: Double, increasing: Bool) -> Double? {
        guard adjustable else { return nil }
        let direction = increasing ? 1 : -1
        switch match.action {
        case .volume, .brightness:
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
        case .zoom:
            return max(0,min(1,level + Double(direction) * 0.02))
        case .off, .play, .mute: return nil
        }
    }
}

struct GestureStudio: View {
    @EnvironmentObject var m: Workspace
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @State private var levels: [Action:Double] = [.volume:0.68,.brightness:0.82]
    @State private var start: Double?
    @State private var impulse = 0.0
    @State private var testing = false
    @State private var expanded = false
    @State private var showActivationHelp = false
    @State private var replay: Task<Void,Never>?
    @State private var demo: Double?
    @State private var slider: Double?
    @State private var enabledActions = [String:Action]()
    @FocusState private var focused: Bool

    var edge: Trigger { m.edge }
    var match: Match { m.config.resolve(edge,app:m.selected) }
    var action: Action { match.action }
    var tuning: Tuning { m.config.tuning(for:edge,app:m.selected) }
    var value: Double { demo ?? levels[action] ?? 0.5 }
    var label: String { Studio.readout(match,level:value,reverse:m.config.reverse) }
    var levelSlide: Bool { action == .volume || action == .brightness }
    var preview: PadPreview { PadPreview(match:match,precise:m.config.precise) }
    var interactive: Bool { enabled && !m.paused && !m.profile.excluded }
    var instruction: String {
        if m.profile.excluded { return "This app is excluded. Choose another app to try a gesture." }
        if action == .off { return "Use the switch below to enable this edge." }
        let drag = tuning.usesTurn ? "Drag along the dots" : "Drag on the pad"
        return drag + ", or click the pad and use the arrow keys."
    }
    var still: Bool { reduce || m.reduce }
    var animation: Animation? { still ? nil:.smooth(duration:0.26) }
    var gain: Double { slider ?? tuning.gain }
    var edgeKey: String { m.selected + edge.rawValue }
    var overridden: Bool { m.selected != "*" && (m.profile.bindings[edge] != nil || m.profile.tuning?[edge] != nil) }

    var body: some View {
        GeometryReader { area in
            let short = area.size.height < 630
            let inset: CGFloat = area.size.width < 710 ? 22:40
            let room = max(190,area.size.height - (testing ? (expanded ? 320:246) : short ? 308:376))
            let spacious = area.size.width >= 970 && area.size.height >= 735
            let width = min(spacious ? 850 : testing ? 604:566,area.size.width-222,room*1.69)
            ScrollView {
                VStack(spacing:0) {
                    if spacious && !testing {
                        HStack {
                            Label("Try an edge",systemImage:"hand.draw").font(.title2.bold())
                            Spacer()
                            Text("Preview only  ·  " + m.profile.name).foregroundStyle(.secondary).lineLimit(1)
                        }.padding(.bottom,20)
                    }
                    pad(width).padding(.top,short ? 10:20).padding(.bottom,short ? 7:14)
                    if testing {
                        testDetail
                            .transition(still ? .identity:.opacity.combined(with:.move(edge:.bottom)))
                    } else {
                        Label(instruction,systemImage:"hand.raised")
                            .foregroundStyle(.secondary).font(.system(size:14))
                            .padding(.vertical,short ? 8:15)
                        inspector(short)
                            .transition(still ? .identity:.opacity.combined(with:.offset(y:9)))
                    }
                }
                .frame(maxWidth:920)
                .padding(.horizontal,inset)
                .padding(.bottom,short ? 14:25)
                .frame(maxWidth:.infinity,minHeight:area.size.height)
            }.scrollBounceBehavior(.basedOnSize)
        }
        .onChange(of:m.selected) { _,_ in reset() }
        .onChange(of:still) { _,_ in cancelReplay() }
        .onChange(of:phase) { _,phase in if phase != .active { cancelReplay(); start = nil; impulse = 0 } }
        .onDisappear { cancelReplay() }
    }
    private func pad(_ width: CGFloat) -> some View {
        GlassPad(edge:edge,action:action,value:value,label:label,active:start != nil || replay != nil,
                 impulse:impulse,showMeter:m.config.hud,onSelect:interactive ? select : nil,
                 onAdjust:interactive && preview.adjustable ? adjust : nil)
            .overlay { if tuning.usesTurn && action != .off && start == nil { TurnGuide(edge:edge) } }
            .frame(width:width,height:width/1.69)
            .focusable(interactive).focused($focused)
            .onKeyPress(keys:[.upArrow,.downArrow,.leftArrow,.rightArrow]) { key in
                guard interactive, preview.adjustable, start == nil else { return .ignored }
                adjust(key.key == .upArrow || key.key == .rightArrow)
                return .handled
            }
            .gesture(DragGesture(minimumDistance:0,coordinateSpace:.local)
                .onChanged { drag in
                    guard interactive else { return }
                    if start == nil {
                        let side = Studio.select(x:drag.startLocation.x/width,y:drag.startLocation.y*1.69/width,current:edge)
                        if side != edge { select(side) }
                        focused = true
                        if let demo { levels[action] = demo }
                        cancelReplay()
                        start = value
                    }
                    guard action != .off, let start else { return }
                    var delta = edge.vertical ? -drag.translation.height*1.69/width:drag.translation.width/width
                    if edge.vertical && m.config.flip { delta = -delta }
                    let next = Studio.preview(start,delta:delta,gain:gain,action:action,precise:m.config.precise)
                    impulse = max(-0.28,min(0.28,(value-next)*2))
                    setLevel(next)
                }
                .onEnded { _ in
                    start = nil
                    withAnimation(still ? nil:.spring(duration:0.35,bounce:0.2)) { impulse = 0 }
                })
            .contextMenu {
                if interactive {
                    ForEach(Studio.edges) { item in Button(item.rawValue) { select(item) } }
                }
            }
    }
    private func setLevel(_ n: Double) {
        let v = max(action == .brightness ? 0.05 : 0,min(1,n))
        let changed = levelSlide ? abs(value-v) > 0.0001 : Int(value*16) != Int(v*16)
        if changed { Feedback.tick(m.config) }
        levels[action] = v
    }
    private func adjust(_ increasing: Bool) {
        guard interactive, start == nil, let next = preview.step(from:value,increasing:increasing) else { return }
        cancelReplay(); setLevel(next)
    }
    private func select(_ e: Trigger) {
        guard interactive else { return }
        cancelReplay()
        slider = nil
        withAnimation(animation) {
            m.edge = e
            if action == .off { testing = false }
        }
    }
    private func reset() {
        cancelReplay(); expanded = false; start = nil; slider = nil
        if action == .off { testing = false }
    }
    private func save(_ change: Action? = nil, _ tune: Tuning? = nil, inherit: Bool = false) {
        var next = m.config
        next.update(edge,app:m.selected,action:change,tuning:tune,inherit:inherit)
        slider = nil
        if next != m.config {
            m.stop(); m.picker = nil
            m.editorTab = 3; m.draft = next
        }
    }
    private func cancelReplay() {
        replay?.cancel(); replay = nil; demo = nil
    }
    private func play() {
        cancelReplay()
        guard !still, action != .off else { return }
        let original = value
        let time = ProcessInfo.processInfo.systemUptime
        replay = Task { @MainActor in
            while !Task.isCancelled {
                let t = ProcessInfo.processInfo.systemUptime-time
                if t >= 3.15 { break }
                demo = Studio.replay(t,base:original)
                do { try await Task.sleep(for:.milliseconds(16)) } catch { return }
            }
            if !Task.isCancelled { demo = nil; replay = nil }
        }
    }
    private func inspector(_ short: Bool) -> some View {
        let height: CGFloat = short ? 40:46
        return VStack(spacing:0) {
            HStack(spacing:14) {
                Menu {
                    ForEach(Studio.edges) { item in Button(item.rawValue) { select(item) } }
                } label: {
                    HStack(spacing:8) {
                        Text(edge.rawValue).font(.system(size:18,weight:.semibold))
                        Image(systemName:"chevron.down").font(.caption2).foregroundStyle(.secondary)
                    }
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Choose edge")
                    .accessibilityValue(edge.rawValue)
                Spacer()
                if overridden { Button("Use default") { save(inherit:true) }.buttonStyle(.link) }
                Toggle("Enable edge",isOn:Binding(get:{action != .off},set:{ on in
                    if !on { enabledActions[edgeKey] = action }
                    save(on ? (enabledActions[edgeKey] ?? .volume):.off)
                })).toggleStyle(.switch).tint(.blue)
            }.frame(height:short ? 43:54).disabled(m.profile.excluded)
            Divider()
            row(action.icon,"Action",height) {
                Picker("Action",selection:Binding(get:{action},set:{save($0)})) {
                    ForEach(edge.choices,id:\.self) { item in Text(item.rawValue).tag(item) }
                }.labelsHidden().pickerStyle(.menu).buttonStyle(.borderless).fixedSize()
            }
            Divider()
            row("key","Activation",height) {
                Button { showActivationHelp = true } label: {
                    Image(systemName:"questionmark.circle")
                }.buttonStyle(.plain).foregroundStyle(.secondary)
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
                    ForEach(Key.allCases,id:\.self) { key in
                        Button(key.rawValue+" + Slide") { save(nil,Tuning(key:key,fresh:false,gain:gain)) }
                        Button("Fresh "+key.rawValue+" + Slide") { save(nil,Tuning(key:key,fresh:true,gain:gain)) }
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
                        Button("Fresh " + key.rawValue + " + Turn") {
                            save(nil,Tuning(key:key,fresh:true,gain:gain,inward:true))
                        }
                    }
                } label: { Text(tuning.caption) }.menuStyle(.borderlessButton).fixedSize()
            }
            Divider()
            row("slider.horizontal.3","Sensitivity",height) {
                Text("\(Int((gain*60).rounded()))%").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                Slider(value:Binding(get:{gain},set:{ newValue in
                    slider = (newValue*60).rounded()/60
                }),in:0.5...2,onEditingChanged:{ editing in
                    if !editing, let slider {
                        var tune = tuning; tune.gain = slider
                        save(nil,tune)
                    }
                }) { Text("Sensitivity") }.labelsHidden().frame(width:176).tint(.blue)
            }
            Divider()
            HStack(spacing:9) {
                Image(systemName:"checkmark.shield")
                Text("Preview only").font(.system(size:13))
                Spacer()
                if edge.vertical {
                    Button("Compare") { m.page = .compare }.buttonStyle(.link)
                }
                Button("Guided test") { m.guided = true; m.page = .test }
                    .buttonStyle(.link).font(.system(size:14,weight:.medium)).padding(.trailing,10)
                Button {
                    withAnimation(animation) { testing = true; expanded = false }
                    play()
                } label: { Label("Test gesture",systemImage:"play") }.buttonStyle(PrimaryButton()).disabled(action == .off)
            }.foregroundStyle(.secondary).frame(height:short ? 58:70)
        }
        .padding(.horizontal,20)
        .background(.primary.opacity(0.032),in:RoundedRectangle(cornerRadius:18))
        .overlay(RoundedRectangle(cornerRadius:18).stroke(.primary.opacity(0.10)))
    }
    private func row<V:View>(_ symbol:String,_ name:String,_ height: CGFloat,@ViewBuilder control:()->V) -> some View {
        HStack(spacing:12) {
            Image(systemName:symbol).frame(width:21)
            Text(name)
            Spacer()
            control()
        }.font(.system(size:15)).frame(height:height).disabled(m.profile.excluded)
    }
    private var testDetail: some View {
        VStack(spacing:13) {
            Text(tuning.usesTurn ? (edge.vertical ? "Move inward, then slide up or down" : "Move inward, then slide left or right") : edge.vertical ? "Drag up or down on the picture":"Drag left or right on the picture").font(.title2.bold())
            Text("Or click the pad and use the arrow keys. This preview won’t change your Mac.").foregroundStyle(.secondary)
            HStack(spacing:13) {
                if tuning.usesTurn { Label(tuning.caption,systemImage:edge == .right ? "arrow.left":edge == .top ? "arrow.down":edge == .bottom ? "arrow.up":"arrow.right") }
                if let key = tuning.key {
                    Text(key.rawValue).padding(.horizontal,10).padding(.vertical,5).background(.quaternary,in:RoundedRectangle(cornerRadius:7))
                    Text("+")
                }
                Label(edge.rawValue,systemImage:edge.vertical ? "arrow.up.and.down":"arrow.left.and.right")
                Image(systemName:"arrow.right")
                Label(action.rawValue,systemImage:action.icon).foregroundStyle(Color.blue).fontWeight(.medium)
            }.font(.system(size:17))
            if tuning.centerTurn {
                Text("Start at the very bottom center. Slide up a little, then left or right by a fifth of the pad. No key. Double taps still need a fresh \(tuning.bottomTapKey?.rawValue ?? "Option") press.").foregroundStyle(.secondary)
            } else if tuning.usesTurn { Text("Follow the dotted line. Choose Try physical trackpad to check your movement.").foregroundStyle(.secondary) }
            HStack(spacing:14) {
                Text(match.reason).foregroundStyle(.secondary)
                Button(expanded ? "Hide details":"Why?") { withAnimation(animation) { expanded.toggle() } }
                if !still {
                    Button(replay == nil ? "Replay":"Stop replay",systemImage:replay == nil ? "play":"pause") {
                        if replay != nil { cancelReplay() } else { play() }
                    }
                }
            }.buttonStyle(.link).font(.system(size:14))
            if expanded {
                Text("\(m.profile.name) uses \(tuning.caption) on the \(edge.rawValue.lowercased()). This on-screen demo simulates the key. Use physical practice to check your actual movement.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            Divider()
            HStack(spacing:12) {
                Label("Simulation only",systemImage:"checkmark.shield").foregroundStyle(.secondary)
                Spacer()
                Button("Try physical trackpad") { cancelReplay(); m.guided = false; m.page = .test }.controlSize(.large)
                Button("End preview") { cancelReplay(); withAnimation(animation) { testing = false } }
                    .buttonStyle(PrimaryButton()).keyboardShortcut(.cancelAction)
            }
        }
    }
}
