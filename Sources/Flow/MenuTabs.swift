import AppKit
import SwiftUI
import FlowCore

enum MenuTab: String, CaseIterable {
    case controls = "Controls", gestures = "Gestures", feel = "Feel", haptics = "Haptics"
}

/// Change what each edge and corner does without leaving the menu bar.
struct MenuGestures: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.colorScheme) private var scheme
    let profile: Profile
    let still: Bool
    let allowed: () -> Bool
    /// Actions with keys or a Shortcut to choose need the full editor.
    let edit: (Trigger) -> Void
    @State private var last: Trigger?
    @State private var taps: Bool
    init(profile: Profile, still: Bool, taps: Bool = false, allowed: @escaping () -> Bool, edit: @escaping (Trigger) -> Void) {
        self.profile = profile; self.still = still; self.allowed = allowed; self.edit = edit
        _taps = State(initialValue:taps)
    }

    private func route(_ trigger: Trigger) -> LiveRoute {
        LiveRoute(trigger,config:m.config,app:profile.id,pinned:nil,soundEnabled:true)
    }
    private func assign(_ action: Action, to trigger: Trigger) {
        guard allowed() else { return }
        var next = m.config
        next.update(trigger,app:profile.id,action:action)
        m.commit(next,quietly:true)
        last = trigger
    }

    var body: some View {
        VStack(spacing:8) {
            CutTabs("Gesture type",[(false,"Slides"),(true,"Double taps")],selection:$taps,wide:true)
            if taps {
                TapGrid { trigger in picker(trigger).frame(width:100) }
                    .padding(9).frame(height:154).background(PadSlab(radius:14))
            } else { VStack(spacing:0) {
                picker(.top).frame(width:150)
                Spacer(minLength:8)
                HStack(spacing:6) {
                    picker(.left)
                    Text(profile.id == "*" ? "All apps":profile.name).font(.system(size:12,weight:.semibold)).foregroundStyle(Ink.soft)
                        .lineLimit(2).multilineTextAlignment(.center).frame(width:72)
                    picker(.right)
                }
                Spacer(minLength:8)
                picker(.bottom).frame(width:150)
            }
            .padding(9).frame(height:154).background(PadSlab(radius:14)) }
            Text(hint).font(.system(size:12)).foregroundStyle(Ink.soft).lineLimit(2)
                .frame(maxWidth:.infinity,minHeight:30,alignment:.topLeading).padding(.horizontal,4)
            VStack(spacing:8) {
                if taps {
                    if m.config.suggestingTaps() != m.config {
                        HStack {
                            Text("Empty spots").font(.system(size:13,weight:.medium))
                            Spacer()
                            Button { if allowed() { m.commit(m.config.suggestingTaps(),quietly:true); last = nil } } label: {
                                Label("Use suggestions",systemImage:"wand.and.rays")
                            }.buttonStyle(.quietSmall).help("Copy, paste, new tab, Spotlight, Mission Control, screenshot and show desktop. Taps you already set stay the same.")
                        }
                    }
                    PaperSwitch(title:"Hold \(m.config.key.rawValue) for corner taps",value:Binding(get:{ needsKey },set:setKey))
                    .help(needsKey ? "Keeps ordinary taps in a corner from doing anything.":"Tap twice for the corner, or slide from it for the edge.")
                } else { HStack {
                    Text("Left and right edges").font(.system(size:13,weight:.medium))
                    Spacer()
                    Button { if allowed() { m.commit(m.config.swappingSides(),quietly:true); last = .right } } label: {
                        Label("Swap sides",systemImage:"arrow.left.arrow.right")
                    }.buttonStyle(.quietSmall).help("Trade the left and right edges in every profile.")
                } }
            }.font(.system(size:13,weight:.medium)).padding(12).background(FlowSurface(radius:12))
        }
    }

    private var needsKey: Bool { m.config.tuning(for:.corner,app:"*").key != nil }
    private func setKey(_ on: Bool) {
        guard allowed() else { return }
        var next = m.config
        for corner in Trigger.corners {
            next.update(corner,app:"*",tuning:Tuning(key:on ? next.key:nil,fresh:false,gain:1))
            for index in next.profiles.indices.dropFirst() { next.profiles[index].tuning?[corner] = nil }
        }
        m.commit(next,quietly:true)
    }

    private var hint: String {
        guard let last else { return taps ? "Choose a spot to give it a double tap. The middle and center always use \(m.config.key.rawValue).":"Choose an edge: volume, brightness, keyboard, microphone, screen warmth, tabs and more." }
        let route = route(last), action = route.match.action
        if action == .off { return "\(last.rawValue) is off." }
        if let issue = MenuSession.issue(action,sound:m.sound.enabled,display:m.light != nil,playback:Playback.available) {
            return "\(action.rawValue): \(issue)."
        }
        return "\(last.rawValue): " + route.movementHint
    }

    private func choices(_ trigger: Trigger, _ current: Action) -> some View {
        Group {
            ForEach(trigger.groups) { group in
                Section(group.title) {
                    ForEach(group.actions.filter { !$0.needsDetail || $0 == current },id:\.self) { action in
                        Button { assign(action,to:trigger) } label: {
                            Label(action.rawValue,systemImage:action == current ? "checkmark":action.icon)
                        }
                    }
                }
            }
            Divider()
            Button("More choices…") { edit(trigger) }
        }
    }
    private func name(_ action: Action) -> String {
        switch action { case .play: "Play"; case .screenshot: "Capture"; case .windows: "Windows"; case .lock: "Lock"; default: action.shortName }
    }
    private func chip(_ trigger: Trigger) -> some View {
        let action = route(trigger).match.action, off = action == .off
        return Menu { choices(trigger,action) } label: {
            HStack(spacing:6) {
                Image(systemName:off ? "plus":action.icon).font(.system(size:12,weight:.bold)).frame(width:16)
                Text(off ? "Off":name(action)).font(.system(size:13,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(off ? Ink.soft:action.warm ? LevelTone.ink:Color.white)
            .padding(.leading,9).padding(.trailing,14).frame(height:32).frame(maxWidth:.infinity)
            .background(off ? Ink.card(scheme):action.warm ? Ink.amber:Ink.action,in:Cut(radius:8))
            .overlay(Cut(radius:8).strokeBorder(off ? Ink.line(scheme):.clear,lineWidth:1))
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .help(trigger.rawValue + " · " + action.rawValue)
        .accessibilityLabel(trigger.rawValue).accessibilityValue(action.rawValue)
    }
    private func picker(_ trigger: Trigger) -> some View { chip(trigger) }
}

/// How firmly the trackpad taps back. Each choice plays itself.
struct MenuHaptics: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.colorScheme) private var scheme
    let allowed: () -> Bool
    static let choices = [("off","Off","No taps from the trackpad."),("light","Light","A soft tap, firmer at the ends."),
                          ("standard","Medium","A clear click, stronger at the ends."),("strong","Strong","The strongest click, twice at the ends.")]
    private var current: String { m.config.haptics ? m.config.effectiveHapticStyle:"off" }
    func choose(_ style: String) {
        guard allowed() else { return }
        var next = m.config
        next.haptics = style != "off"
        if style != "off" { next.hapticStyle = style }
        m.commit(next,quietly:true)
        if style == "off" { m.feedback.cancelTicks() } else { m.feedback.sample(m.config) }
    }

    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Text("Feel a tap when a slide starts, at every 2%, and when any other gesture is ready.")
                .font(.system(size:12,weight:.medium)).foregroundStyle(Ink.soft).padding(.leading,4).fixedSize(horizontal:false,vertical:true)
            ForEach(Array(Self.choices.enumerated()),id:\.offset) { index,choice in
                let on = choice.0 == current
                Button { choose(choice.0) } label: {
                    HStack(spacing:12) {
                        HStack(alignment:.bottom,spacing:3) {
                            ForEach(1..<4,id:\.self) { bar in
                                Cut(radius:2).fill(bar <= index ? (on ? Color.white:Ink.amber):(on ? Color.white.opacity(0.35):Ink.line(scheme)))
                                    .frame(width:8,height:CGFloat(6 + bar*5))
                            }
                        }.accessibilityHidden(true)
                        VStack(alignment:.leading,spacing:1) {
                            Text(choice.1).font(.system(size:14,weight:.bold))
                            Text(choice.2).font(.system(size:12)).foregroundStyle(on ? Color.white:Ink.soft)
                        }
                        Spacer()
                        if on { Image(systemName:"checkmark").font(.system(size:13,weight:.bold)).accessibilityHidden(true) }
                    }.foregroundStyle(on ? Color.white:.primary).padding(.horizontal,14).frame(height:48)
                        .background(on ? Ink.action:Ink.card(scheme),in:Cut(radius:10)).contentShape(Rectangle())
                }.accessibilityLabel(choice.1 + ". " + choice.2).accessibilityAddTraits(on ? .isSelected:[])
            }
            HStack {
                Text("Your levels stay the same.").font(.system(size:12)).foregroundStyle(Ink.soft)
                Spacer()
                Button { m.feedback.sample(m.config) } label: { Label("Feel it again",systemImage:"hand.tap.fill") }
                    .buttonStyle(.quietSmall).disabled(!m.config.haptics)
            }.padding(.leading,4)
        }
    }
}

/// The settings people change by feel, next to the gestures they affect.
struct MenuFeel: View {
    @EnvironmentObject private var m: Workspace
    let allowed: () -> Bool
    @State private var login = false
    @State private var problem = ""
    var item = LoginItem()

    private func change(_ edit: (inout Config) -> Void) {
        guard allowed() else { return }
        var next = m.config
        edit(&next)
        m.commit(next,quietly:true)
    }
    private func flag(_ key: WritableKeyPath<Config,Bool>) -> Binding<Bool> {
        Binding(get:{ m.config[keyPath:key] },set:{ on in change { $0[keyPath:key] = on } })
    }
    /// Only the four offered speeds light up. A custom one selects none.
    static let speeds = [0.7,1,1.5,2]
    private var speed: Binding<Double> {
        Binding(get:{ m.config.speed(app:"*") ?? 0 },set:{ gain in
            guard allowed() else { return }
            m.commit(m.config.settingSpeed(gain),quietly:true)
        })
    }
    private var corners: Binding<Bool> {
        Binding(get:{ m.config.excludeCorners != true },set:{ on in change { $0.excludeCorners = on ? nil:true } })
    }
    private var reach: Binding<Double> {
        Binding(get:{ m.config.start == 0 ? m.config.end:0 },set:{ end in change { $0.start = 0; $0.end = end } })
    }

    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            tabs("Slide speed",CutTabs("Slide speed",zip(Self.speeds,["Slow","Normal","Fast","Fastest"]).map { ($0,$1) },selection:speed,wide:true))
            tabs("Slides can start",CutTabs("Slides can start",[(true,"Anywhere on an edge"),(false,"Not in corners")],selection:corners,wide:true))
            tabs("Part of the side edges in use, from the bottom",CutTabs("Active part of the side edges",[(1.0,"All"),(0.75,"¾"),(0.5,"½"),(0.25,"¼")],selection:reach,wide:true))
            VStack(spacing:9) {
                PaperSwitch(title:"Easy slides without a key",value:Binding(get:{ m.config.usesEasy },set:{ on in
                    guard allowed() else { return }
                    m.commit(m.config.settingEasy(on),quietly:true)
                }))
                PaperSwitch(title:"Keep the pointer still",value:Binding(get:{ m.keepsPointerStill },set:{ on in
                    guard allowed() else { return }
                    m.setPointerStill(on)
                })).help("Hold the cursor in place while a slide changes a level.")
                PaperSwitch(title:"Show levels on screen",value:flag(\.hud))
                PaperSwitch(title:"Open at login",value:Binding(get:{ login },set:{ on in
                    problem = ""
                    do { try item.set(on) } catch { problem = "Couldn’t change Open at login." }
                    login = item.on
                }))
                if !problem.isEmpty {
                    Text(problem).font(.system(size:12)).foregroundStyle(.warning).frame(maxWidth:.infinity,alignment:.leading)
                        .fixedSize(horizontal:false,vertical:true)
                }
            }.font(.system(size:13,weight:.medium)).padding(12).background(FlowSurface(radius:12))
        }.onAppear { login = item.on }
    }
    private func tabs(_ title: String, _ control: some View) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).font(.system(size:12,weight:.semibold)).foregroundStyle(Ink.soft).padding(.leading,4).accessibilityHidden(true)
            control
        }
    }
}
