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
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var showActivationHelp = false
    @State private var moreOptions = false
    @State private var confirmPractice = false
    @State private var slider:Double?
    @State private var enabledActions = [String:Action]()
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
                VStack(alignment:.leading,spacing:short ? 14 : 22) {
                    HStack(alignment:.center,spacing:short ? 16 : 26) {
                        VStack(alignment:.leading,spacing:4) {
                            Text("Choose an edge")
                                .font(.headline).accessibilityAddTraits(.isHeader)
                                .padding(.leading,12).padding(.bottom,short ? 2 : 7)
                            ForEach(Studio.edges) { item in
                                let active = edge == item
                                let choice = m.config.resolve(item,app:m.selected).action
                                Button {
                                    withAnimation(reduce || m.reduce ? nil : .easeOut(duration:0.18)) {
                                        slider = nil
                                        m.edge = item
                                    }
                                } label: {
                                    HStack(spacing:12) {
                                        Image(systemName:choice.icon).font(.title3).frame(width:26)
                                            .foregroundStyle(active ? Color.flow : .secondary)
                                        VStack(alignment:.leading,spacing:2) {
                                            Text(item.rawValue).font(.headline)
                                            Text(choice.rawValue).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                        Spacer()
                                        if active { Image(systemName:"chevron.right").foregroundStyle(Color.flow) }
                                    }.padding(.horizontal,12).frame(height:short ? 47:56)
                                        .background(Color.flow.opacity(active ? 0.14:0),in:RoundedRectangle(cornerRadius:10))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
                                    .accessibilityLabel(item.rawValue + ", " + choice.rawValue)
                                    .help("See the movement and choose what this edge controls.")
                            }
                        }.frame(width:min(240,area.size.width*0.34))
                        VStack(spacing:short ? 8:12) {
                            WelcomeTrackpad(config:m.config,edge:edge,action:action,forward:m.config.start + m.config.end <= 1 || !edge.vertical,turn:tuning.usesTurn)
                                .id(edgeKey + tuning.caption).aspectRatio(1.62,contentMode:.fit)
                                .frame(maxHeight:short ? 116:165).accessibilityHidden(true)
                            Text(action == .off ? "Turn on this edge below to use it." : LiveRoute(edge,config:m.config,app:m.selected,pinned:nil,soundEnabled:true).movementHint)
                                .font(.system(size:14,weight:.medium)).multilineTextAlignment(.center)
                                .fixedSize(horizontal:false,vertical:true)
                            if !m.profile.excluded, action != .off, action != .zoom {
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
                                        .font(.callout).foregroundStyle(.secondary)
                                        .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                                }
                            }
                        }.frame(maxWidth:.infinity)
                    }
                    inspector(short)
                    HStack(spacing:20) {
                        Button("Double taps…",systemImage:"hand.tap") { m.edit() }
                            .help("Choose actions for two taps in the top-right corner or at the bottom center.")
                        Button("Trackpad area…",systemImage:"rectangle.dashed") { m.edit(); m.editorTab = 2 }
                            .help("Change where gestures can begin on the physical trackpad.")
                        Spacer()
                        if m.profile.excluded { Text("This app is excluded.").foregroundStyle(.secondary) }
                    }.buttonStyle(.link).padding(.horizontal,4)
                }.frame(maxWidth:790).padding(.horizontal,26).padding(.top,12)
                    .padding(.bottom,24).frame(maxWidth:.infinity)
            }
        }.onChange(of:edgeKey) { _,_ in slider = nil; moreOptions = false }
        .alert("Stop gestures to practice?",isPresented:$confirmPractice) {
            Button("Cancel",role:.cancel) {}
            Button("Stop and practice") { practice() }
        } message: {
            Text("You can try this gesture without changing anything on your Mac. Turn gestures back on when you finish.")
        }
    }

    private func practice() {
        guard m.canUseTools, !m.sound.pending, m.picker == nil,
              OverviewSession(m).profile.id == m.selected, !m.profile.excluded else { return }
        m.lessonEdge = edge
        m.page = .setup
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
    private func inspector(_ short: Bool) -> some View {
        let height: CGFloat = short ? 40:46
        return VStack(spacing:0) {
            HStack(spacing:14) {
                Text(edge.rawValue).font(.system(size:17,weight:.semibold))
                Spacer()
                if overridden { Button("Use default") { save(inherit:true) }.buttonStyle(.link).help("Use the Default action and movement for this edge again.") }
                Toggle("Enabled",isOn:Binding(get:{action != .off},set:{ on in
                    if !on { enabledActions[edgeKey] = action }
                    save(on ? (enabledActions[edgeKey] ?? Config.personal.resolve(edge,app:"*").action):.off)
                })).toggleStyle(.switch).tint(.blue).accessibilityLabel("Enable " + edge.rawValue.lowercased())
                    .help("Turn this edge on or off for the selected profile.")
            }.frame(height:short ? 43:54).disabled(m.profile.excluded)
            Divider()
            row(action.icon,"What it does",height) {
                Picker("Action",selection:Binding(get:{action},set:{save($0)})) {
                    ForEach(edge.choices.filter { $0 != .zoom || action == .zoom },id:\.self) { item in Text(item.rawValue).tag(item) }
                }.labelsHidden().pickerStyle(.menu).buttonStyle(.borderless).fixedSize()
                    .help("Choose what happens when FLOW recognizes this gesture.")
            }
            Divider()
            row("hand.draw","How to start",height) {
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
                } label: { Text(tuning.caption.replacingOccurrences(of:"Fresh ",with:"Press ")) }.menuStyle(.borderlessButton).fixedSize()
                    .help("Choose the movement and any key you need to hold. Inward turns help prevent accidental actions while pointing.")
            }
            if action == .volume || action == .brightness {
                Divider()
                DisclosureGroup(isExpanded:$moreOptions) {
                    sensitivity(height)
                } label: {
                    HStack {
                        Text("Sensitivity")
                        Spacer()
                        Text("\(Int((gain*100).rounded()))%").monospacedDigit().foregroundStyle(.secondary)
                    }.frame(minHeight:height)
                        .help("Adjust how far you slide to change the level.")
                }.disabled(m.profile.excluded)
            }
        }
        .padding(.horizontal,20)
        .background { FlowSurface(radius:16) }
    }

    private func sensitivity(_ height:CGFloat) -> some View {
        HStack(spacing:14) {
            Text("Higher sensitivity changes the level with a shorter slide.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Spacer()
            Slider(value:Binding(get:{gain},set:{ newValue in
                slider = (newValue*60).rounded()/60
            }),in:0.5...2,onEditingChanged:{ editing in
                if !editing, let slider {
                    var tune = tuning
                    tune.gain = slider
                    save(nil,tune)
                }
            }) { Text("Sensitivity") }.labelsHidden().frame(width:176).tint(.blue)
        }.frame(minHeight:height).padding(.bottom,8)
    }

    private func row<V:View>(_ symbol:String,_ name:String,_ height: CGFloat,@ViewBuilder control:()->V) -> some View {
        HStack(spacing:12) {
            Image(systemName:symbol).frame(width:21)
            Text(name)
            Spacer()
            control()
        }.font(.system(size:15)).frame(height:height).disabled(m.profile.excluded)
    }
}
