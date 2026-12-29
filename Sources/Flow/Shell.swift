import SwiftUI
import FlowCore

/// Narrow windows open navigation temporarily. Only an explicit choice in
/// a wider window is persisted, and resizing never changes that preference.
struct SidebarState {
    static let defaultsKey = "sidebarHidden"
    static let widthKey = "sidebarWidth"
    static let standard:CGFloat = 208
    static let range:ClosedRange<CGFloat> = 176...248
    var preferred:CGFloat = standard

    /// Leave the same minimum usable detail width as a 790-point window
    /// with temporary navigation. Resizing alone never changes the saved width.
    func width(in window:CGFloat,translation:CGFloat = 0) -> CGFloat {
        guard window >= 840 else { return 184 }
        let maxWidth = min(window - 606,Self.range.upperBound)
        let base = Self.range.contains(preferred) ? preferred : Self.standard
        let change = translation.isFinite ? translation : 0
        return min(maxWidth,max(Self.range.lowerBound,(min(maxWidth,base) + change).rounded()))
    }
    var wideHidden = false
    var compactOpen = false

    func shown(width:CGFloat) -> Bool {
        width < 840 ? compactOpen : !wideHidden
    }

    mutating func toggle(width:CGFloat) -> Bool? {
        if width < 840 {
            compactOpen.toggle()
            return nil
        }
        wideHidden.toggle()
        return wideHidden
    }
}

extension Page {
    /// What the page is for, in a few words under its title.
    var purpose: String? {
        switch self {
        case .controls: "Turn gestures on and adjust your Mac"
        case .gestures: "Choose what each trackpad edge does"
        case .profiles: "Give an app its own gestures"
        case .tools: "Open your apps and sites from anywhere"
        case .settings: "Startup, feedback, shortcuts and recovery"
        default: nil
        }
    }
}

struct Dashboard: View {
    @EnvironmentObject var m: Workspace
    @Environment(\.openWindow) var openWindow
    @Environment(\.accessibilityReduceMotion) var systemReduce
    @Environment(\.colorScheme) private var scheme
    var still: Bool { systemReduce || m.reduce }
    @State private var commands = false
    @Namespace private var navigation
    @State var sidebarState = SidebarState()
    @GestureState private var resize:CGFloat = 0
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let welcome = m.page == .setup && !m.paused
            let visible = !welcome && sidebarState.shown(width:width)
            let sidebarWidth = sidebarState.width(in:width,translation:resize)
            let detailWidth = width - (visible ? sidebarWidth : 0)
            let wide = detailWidth >= 1021
            HStack(spacing:0) {
                if visible {
                    sidebar(short:geo.size.height < 630).frame(width:sidebarWidth)
                        .overlay(alignment:.trailing) {
                            if width >= 840 {
                                SidebarHandle(width:sidebarWidth,changing:resize != 0) {
                                    updateWidth($0)
                                }
                                .gesture(DragGesture(minimumDistance:2,coordinateSpace:.global)
                                    .updating($resize) { gesture,delta,_ in delta = gesture.translation.width }
                                    .onEnded { gesture in
                                        updateWidth(sidebarState.width(in:width,translation:gesture.translation.width))
                                    })
                            }
                        }
                        .transition(still ? .identity:.move(edge:.leading))
                }
                VStack(spacing:0) {
                    if !welcome {
                        header(width:width,visible:visible,narrow:detailWidth < 675,margin:wide ? 32:26)
                            .frame(height:geo.size.height < 690 ? 64:80)
                        if let tour = m.tour, tour.stop.page == m.page, !m.paused {
                            TourBanner(stop:tour.stop)
                                .frame(maxWidth:wide ? 920:860)
                                .padding(.horizontal,wide ? 32:26).padding(.bottom,6)
                        }
                    }
                    if !m.notice.isEmpty {
                        HStack(spacing:12) {
                            InkIcon(symbol:"info",size:24)
                            Text(m.notice).font(.system(size:13,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                            Spacer(minLength:8)
                            Button("Dismiss") { m.notice = "" }.buttonStyle(.quietSmall)
                        }.padding(.horizontal,14).padding(.vertical,10).background(FlowSurface())
                            .frame(maxWidth:wide ? 920:860)
                            .padding(.horizontal,wide ? 32:26).padding(.bottom,8)
                            .transition(still ? .identity:.opacity.combined(with:.offset(y:-6)))
                    }
                    Group {
                        if m.paused && m.page != .settings && m.page != .diagnostics {
                            PausedRecoveryView().frame(maxWidth:.infinity,maxHeight:.infinity)
                        } else if welcome {
                            ScrollView {
                                SetupView().frame(maxWidth:826)
                                    .padding(.horizontal,32).padding(.top,38).padding(.bottom,22)
                                    .frame(maxWidth:.infinity,minHeight:geo.size.height)
                            }
                        } else if m.page == .gestures {
                            GestureStudio()
                        } else {
                            ScrollView {
                                VStack(alignment:.leading,spacing:18) {
                                    switch m.page {
                                    #if DEBUG
                                    case .overview: Home()
                                    case .test: Practice(session:m.runtime)
                                    case .compare: Comparison()
                                    case .audit: GestureAuditView()
                                    case .diagnostics: Diagnostics()
                                    #else
                                    case .overview, .test, .compare, .audit, .diagnostics: Controls(wide:wide)
                                    #endif
                                    case .controls: Controls(wide:wide)
                                    case .gestures: EmptyView()
                                    case .profiles: Profiles()
                                    case .setup: EmptyView()
                                    case .settings: Preferences()
                                    case .tools: ToolShelf()
                                    }
                                }.frame(maxWidth:m.page == .controls && wide ? 1230 : wide ? 920 : 860,alignment:.leading)
                                    .padding(.horizontal,wide ? 32 : 26).padding(.top,12).padding(.bottom,26).frame(maxWidth:.infinity)
                            }
                        }
                    }
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                    .id(m.page)
                    .transition(still ? .identity:.asymmetric(insertion:.opacity.combined(with:.offset(y:10)),removal:.opacity))
                }
            }
            .background {
                if welcome {
                    // Learning happens on the inside of the fold.
                    Ink.fold.overlay(alignment:.bottomTrailing) {
                        FlowMark(mono:Color(rgb:0x1212a6)).frame(width:geo.size.width*0.9,height:geo.size.width*0.78).offset(x:geo.size.width*0.16,y:90)
                    }.clipped().accessibilityHidden(true)
                } else { FlowCanvas() }
            }
            .onChange(of:width < 840) { _,_ in sidebarState.compactOpen = false }
            .animation(still ? nil:Ink.glide,value:m.page)
            .animation(still ? nil:Ink.glide,value:m.notice.isEmpty)
            .animation(still ? nil:.easeOut(duration:0.2),value:m.paused)
        }
        .ignoresSafeArea(.container,edges:.top)
        .frame(minWidth:790,minHeight:565)
        .focusedSceneValue(\.dashboardShortcuts, commands || m.tour != nil ? nil : DashboardShortcuts(
            available:Set(DashboardAction.allCases.filter { $0.allowed(in:m) }),
            perform:{ action in
                guard !commands, let window = NSApp.keyWindow, window.attachedSheet == nil, window.sheetParent == nil else { return }
                action.perform(in:m) { commands = true }
            }))
        .onChange(of:m.paused) { _,paused in if paused { m.tour = nil } }
        .onChange(of:m.live) { _,_ in m.tour = nil }
        .onChange(of:m.page) { _,page in
            if m.tour?.stop.page != page { m.tour = nil }
            sidebarState.compactOpen = false
            m.stop()
            if page == .gestures && m.edge.doubleTap { m.edge = .right }
            if page.isPracticePage {
                m.endLive()
                m.lesson = LessonFeedback()
            }
        }
        .onChange(of:m.selected) { _,_ in m.stop() }
        .onAppear {
            if m.canRefreshDevices {
                sidebarState.wideHidden = UserDefaults.standard.bool(forKey:SidebarState.defaultsKey)
                let width = CGFloat(UserDefaults.standard.double(forKey:SidebarState.widthKey))
                if SidebarState.range.contains(width) { sidebarState.preferred = width }
            }
            m.showPicker = { openWindow(id:"picker") }
        }
        #if DEBUG
        .sheet(isPresented:$m.showingEveryday) {
            EverydayView(session:m.everyday).environmentObject(m)
        }
        #endif
        .sheet(isPresented:$commands) { CommandPalette().environmentObject(m) }
        .sheet(item:Binding(get:{m.draft.map { DraftBox(value:$0) }},set:{if $0 == nil { m.draft = nil }})) { box in
            Editor(value:box.value,selected:m.selected,tab:m.editorTab).environmentObject(m)
        }
        .alert("FLOW",isPresented:Binding(get:{m.issue != nil},set:{ if !$0 { m.issue = nil } })) { Button("OK") { m.issue = nil } } message: { Text(m.issue ?? "") }
    }

    private func updateWidth(_ proposed:CGFloat) {
        guard proposed.isFinite else { return }
        let value = max(SidebarState.range.lowerBound,min(SidebarState.range.upperBound,proposed.rounded()))
        sidebarState.preferred = value
        if m.canRefreshDevices { UserDefaults.standard.set(Double(value),forKey:SidebarState.widthKey) }
    }

    func sidebar(short:Bool) -> some View {
        VStack(alignment:.leading,spacing:5) {
            Button { sidebarState.compactOpen = false; m.page = .controls } label: { Wordmark(onFold:true).frame(height:32).fixedSize() }
                .buttonStyle(.plain).accessibilityLabel("FLOW Controls").padding(.top,short ? 38:46).padding(.leading,8).padding(.bottom,short ? 12:22)
            ForEach(Page.sidebar,id:\.self) { item in
                if item == .settings { Ink.foldLight.frame(height:1.5).padding(.horizontal,8).padding(.vertical,short ? 4:9) }
                let current = item == m.page
                Button {
                    sidebarState.compactOpen = false
                    if m.page != item {
                        m.notice = ""; m.page = item
                    }
                } label: {
                    HStack(spacing:12) {
                        Image(systemName:item.icon).font(.system(size:15,weight:.semibold))
                            .frame(width:21).accessibilityHidden(true)
                        Text(item.rawValue).font(.system(size:14,weight:current ? .bold:.medium)).lineLimit(1)
                    }.padding(.leading,20).frame(maxWidth:.infinity,minHeight:short ? 38:42,alignment:.leading)
                        .contentShape(Rectangle())
                }.buttonStyle(NavStyle(selected:current,navigation:navigation,still:still))
                    .accessibilityAddTraits(current ? .isSelected : [])
                    .help(PageHelp.guide(for:item)?.summary ?? item.rawValue)
            }
            Spacer(minLength:10)
            Button {
                sidebarState.compactOpen = false
                m.page = .setup
            } label: {
                HStack(spacing:12) {
                    Image(systemName:"book").font(.system(size:15,weight:.semibold)).frame(width:21).accessibilityHidden(true)
                    Text(m.live ? "Stop & learn" : "Learn FLOW").font(.system(size:14,weight:.medium)).lineLimit(1)
                }.padding(.leading,20).frame(maxWidth:.infinity,minHeight:36,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(NavStyle(selected:m.page == .setup,navigation:navigation,still:still))
                .accessibilityAddTraits(m.page == .setup ? .isSelected : [])
                .disabled(m.paused || m.runtime.running || m.runtime.capturing)
                .help(m.live ? "Stop gestures and open guided setup" : "See how FLOW works")
            status
        }.padding(.leading,12).padding(.bottom,12).foregroundStyle(.white)
            .background {
                // The mark runs off the lower edge, one step lighter than the fold.
                Ink.fold.overlay(alignment:.bottomLeading) {
                    FlowMark(mono:Color(rgb:0x1212a6)).frame(width:430,height:373).offset(x:-34,y:64).allowsHitTesting(false)
                }.clipped()
            }
    }

    /// The live state in one place: the mark is in color only while gestures run.
    private var status: some View {
        HStack(spacing:9) {
            FlowMark(mono:m.live && !m.paused ? .white:Color(rgb:0x8f94e8)).frame(width:22,height:19)
            Text(m.paused ? "Paused":m.live ? "Gestures on":"Gestures off")
                .font(.system(size:13,weight:.bold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength:0)
            Button { m.togglePause() } label: {
                Image(systemName:m.paused ? "play.fill":"pause.fill").font(.system(size:11,weight:.bold))
            }.buttonStyle(CutIconButton(size:28,onFold:true)).help(m.paused ? "Resume FLOW":"Pause FLOW")
                .accessibilityLabel(m.paused ? "Resume FLOW":"Pause FLOW")
        }.padding(.leading,11).padding(.trailing,8).padding(.vertical,8)
            .background(m.live && !m.paused ? Ink.action:Ink.foldDark,in:Cut(radius:11)).padding(.top,6).padding(.trailing,12)
            .animation(still ? nil:Ink.quick,value:m.live)
    }

    private func header(width:CGFloat,visible:Bool,narrow:Bool,margin:CGFloat) -> some View {
        let toggle = visible ? "Hide sidebar" : "Show sidebar"
        return HStack(spacing:9) {
            Button {
                withAnimation(still ? nil:Ink.glide) {
                    if let hidden = sidebarState.toggle(width:width), m.canRefreshDevices {
                        UserDefaults.standard.set(hidden,forKey:SidebarState.defaultsKey)
                    }
                }
            } label: {
                Image(systemName:"sidebar.left").font(.system(size:14,weight:.semibold))
            }.buttonStyle(CutIconButton()).accessibilityLabel(toggle)
                .help(toggle + "  ⌃⌘S").keyboardShortcut("s",modifiers:[.control,.command])
            if !visible {
                Button { m.togglePause() } label: {
                    Image(systemName:m.paused ? "play.fill":"pause.fill").font(.system(size:13,weight:.semibold))
                }.buttonStyle(CutIconButton()).help(m.paused ? "Resume FLOW":"Pause FLOW")
                    .accessibilityLabel(m.paused ? "Resume FLOW":"Pause FLOW")
            }
            VStack(alignment:.leading,spacing:1) {
                Text(m.page.rawValue).accessibilityAddTraits(.isHeader).font(Ink.title(26)).lineLimit(1).minimumScaleFactor(0.6)
                if !narrow, let purpose = m.page.purpose {
                    Text(purpose).font(.system(size:13,weight:.medium)).foregroundStyle(Ink.soft).lineLimit(1).truncationMode(.tail)
                }
            }.padding(.leading,6)
            if (!m.paused || m.page == .settings), let guide = PageHelp.guide(for:m.page,pane:m.preferencesPane) {
                PageHelpButton(guide:guide).id(guide.title)
            }
            Spacer()
            if m.page == .controls && m.tour == nil && !m.paused {
                Button { m.tour = AppTour() } label: {
                    Label("App tour",systemImage:"map")
                }.buttonStyle(.quiet).help("Show where to find FLOW’s controls")
                    .disabled(!m.canUseTools || m.picker != nil)
            }
            WindowModeButton()
            Button {
                DashboardAction.find.perform(in:m) { commands = true }
            } label: {
                Image(systemName:"magnifyingglass").font(.system(size:14,weight:.semibold))
            }.buttonStyle(CutIconButton()).keyboardShortcut("k",modifiers:.command)
                .accessibilityLabel("Search commands").help("Search commands  ⌘K")
                .disabled(!DashboardAction.find.allowed(in:m))
            Button {
                withAnimation(still ? nil:.easeInOut(duration:0.25)) { SetupCoordinator.toggleTheme(m) }
            } label: {
                Image(systemName:m.dark ? "sun.max.fill":"moon.fill").font(.system(size:14,weight:.semibold))
            }.buttonStyle(CutIconButton()).help("Switch appearance").accessibilityLabel("Switch appearance").accessibilityValue(m.dark ? "Dark" : "Light")
            if (m.page == .tools || m.page == .gestures) && m.config.profiles.count > 1 {
            Menu {
                ForEach(m.config.profiles) { profile in
                    Button {
                        m.selected = profile.id
                    } label: {
                        if profile.id == m.selected { Label(profile.name,systemImage:"checkmark") }
                        else { Text(profile.name) }
                    }
                }
            } label: {
                HStack(spacing:8) {
                    Image(systemName:"square.3.layers.3d").font(.system(size:14,weight:.semibold))
                    if !narrow {
                        Text(m.selected == "*" ? "Default profile":m.profile.name).lineLimit(1).truncationMode(.middle).frame(maxWidth:126)
                    }
                    Image(systemName:"chevron.down").font(.system(size:10,weight:.bold))
                }.font(.system(size:13,weight:.semibold)).padding(.leading,11).padding(.trailing,17).frame(height:32)
                    .background(Ink.raised(scheme),in:Cut()).contentShape(Rectangle())
            }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .disabled(m.page == .test && m.runtime.running)
                .accessibilityLabel("Preview profile")
                .accessibilityValue(m.selected == "*" ? "Default profile" : m.profile.name)
                .help("Choose the profile to view or edit. This leaves your active profile and pin unchanged.")
            }
        }.padding(.leading,visible ? margin : 86).padding(.trailing,margin)
    }
}

private struct SidebarHandle:View {
    let width:CGFloat
    let changing:Bool
    let set:(CGFloat) -> Void
    @State private var hover = false

    var body:some View {
        ZStack(alignment:.trailing) {
            Color.clear.frame(width:10)
            Rectangle().fill(Ink.azure).frame(width:3).opacity(hover || changing ? 1:0)
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .help("Drag to resize. Secondary-click for sidebar widths.")
        .contextMenu {
            Button("Narrow sidebar") { set(SidebarState.range.lowerBound) }
            Button("Standard sidebar") { set(SidebarState.standard) }
            Button("Wide sidebar") { set(SidebarState.range.upperBound) }
        }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("Sidebar width")
        .accessibilityValue("\(Int(width)) points")
        .accessibilityAdjustableAction { direction in
            set(width + (direction == .increment ? 8 : -8))
        }
    }
}

private struct NavStyle: ButtonStyle {
    var selected: Bool
    let navigation: Namespace.ID
    let still:Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? AnyShapeStyle(Ink.accent(scheme)):AnyShapeStyle(.white))
            .background {
                if selected {
                    // The chosen item is a slip of the page itself, slid in under the fold.
                    NavPiece().fill(Ink.canvas(scheme)).matchedGeometryEffect(id:"selected",in:navigation)
                } else {
                    NavPiece().fill(Ink.foldLight).opacity(configuration.isPressed ? 1:hover && enabled ? 0.75:0)
                }
            }
            .opacity(enabled ? 1:0.5).onHover { hover = $0 }
            .animation(still ? nil:Ink.quick,value:hover)
    }
}

/// Slanted at the start and square where it meets the page.
private struct NavPiece: Shape {
    func path(in rect: CGRect) -> Path {
        let lean = Block.lean(rect.height), a = CGPoint(x:rect.minX+lean,y:rect.minY), d = CGPoint(x:rect.minX,y:rect.maxY)
        return Path { path in
            path.move(to:CGPoint(x:rect.maxX,y:rect.minY)); path.addLine(to:CGPoint(x:rect.maxX,y:rect.maxY))
            path.addArc(tangent1End:d,tangent2End:a,radius:3)
            path.addArc(tangent1End:a,tangent2End:CGPoint(x:rect.maxX,y:rect.minY),radius:9)
            path.closeSubpath()
        }
    }
}

/// An icon on its own slanted paper tile, for the window bar and card corners.
struct CutIconButton: ButtonStyle {
    var size:CGFloat = 32
    var onFold = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.foregroundStyle(.primary).padding(.trailing,size*0.09).frame(width:size*1.12,height:size)
            .background(onFold ? Ink.foldLight:Ink.raised(scheme),in:Cut(radius:size*0.26))
            .overlay(Cut(radius:size*0.26).fill(.primary.opacity(configuration.isPressed ? 0.14:hover && enabled ? 0.07:0)))
            .overlay { if contrast == .increased { Cut(radius:size*0.26).strokeBorder(.primary.opacity(0.6)) } }
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduced ? 0.95:1)
            .animation(reduced ? nil:Ink.quick,value:configuration.isPressed).animation(reduced ? nil:Ink.quick,value:hover)
            .opacity(enabled ? 1:0.42).onHover { hover = $0 }
    }
}

/// A whole card that acts as one button.
struct PaperTap: ButtonStyle {
    var radius:CGFloat = 14
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
            .overlay(RoundedRectangle(cornerRadius:radius,style:.continuous)
                .fill(.primary.opacity(configuration.isPressed ? 0.09:hover && enabled ? 0.045:0)).allowsHitTesting(false))
            .animation(reduced ? nil:Ink.quick,value:hover)
            .opacity(enabled ? 1:0.42).onHover { hover = $0 }
    }
}

struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size:14,weight:.bold)).foregroundStyle(.white).lineLimit(1)
            .padding(.leading,17).padding(.trailing,22).frame(height:40)
            .background(Ink.action,in:Cut())
            .brightness(hover && enabled ? 0.08:0)
            .scaleEffect(configuration.isPressed && !reduced ? 0.975:1)
            .animation(reduced ? nil:.easeOut(duration:0.14),value:configuration.isPressed)
            .opacity(enabled ? 1:0.45).onHover { hover = $0 }
    }
}

struct Home: View {
    @EnvironmentObject var m: Workspace
    var body: some View {
        let session = OverviewSession(m)
        OverviewBanner(session:session)
        Button { m.page = .audit } label: {
            HStack(spacing:14) {
                InkIcon(symbol:"checkmark.shield.fill")
                VStack(alignment:.leading,spacing:4) {
                    Text(m.live ? "Stop and check all gestures" : "Check all gestures").font(.headline)
                    Text("Simulate every app’s rules without touching the trackpad.").foregroundStyle(Ink.soft)
                }
                Spacer()
                Image(systemName:"chevron.right").fontWeight(.bold)
            }.padding(16).background(FlowSurface())
        }.buttonStyle(PaperTap())
        SafariGuide()
        HStack {
            Text("Preview · " + m.profile.name).font(Ink.title(17)).lineLimit(1)
            Spacer()
            if session.profile.id != m.profile.id {
                Button("Show " + session.profile.name) { m.selected = session.profile.id }
                    .buttonStyle(.quiet).frame(maxWidth:230,alignment:.trailing)
                    .help("Preview the current profile without changing your pin")
            }
        }
        Card {
            ForEach(Studio.edges) { edge in
                let rule = m.config.resolve(edge,app:m.selected), action = rule.action
                Button { m.edge = edge; m.page = .gestures } label: {
                    HStack(spacing:14) {
                        InkIcon(symbol:action.icon,warm:action.warm).opacity(action == .off ? 0.4:1)
                        VStack(alignment:.leading,spacing:3) {
                            Text(edge.rawValue).font(.headline)
                            Text(rule.title + "  ·  " + m.config.tuning(for:edge,app:m.selected).caption).foregroundStyle(Ink.soft)
                        }
                        Spacer()
                        Image(systemName:"chevron.right").fontWeight(.bold).foregroundStyle(Ink.soft)
                    }.padding(.horizontal,8).frame(height:50)
                }.buttonStyle(PaperTap(radius:9))
            }
        }
    }
}

struct ToolShelf: View {
    @EnvironmentObject var m: Workspace
    @State private var showWindows = false

    var body: some View {
        let active = OverviewSession(m).profile
        let rule = m.config.resolve(.shortcut,app:m.front,pinned:m.pinned)
        let current = m.selected == active.id
        let available = current && rule.action == .tools && m.canUseTools && m.picker == nil
        VStack(alignment:.leading,spacing:20) {
            HStack(spacing:16) {
                VStack(alignment:.leading,spacing:5) {
                    Text(m.profile.id == "*" ? "Your tools" : m.profile.name)
                        .font(Ink.title(19)).lineLimit(1).accessibilityAddTraits(.isHeader)
                    Text(m.profile.excluded ? "FLOW is off for this app." :
                        !current ? "Switch to this profile’s app to use its tools." :
                        rule.action != .tools ? "Enable Quick Tools for this profile to open its apps." :
                        m.profile.tools.isEmpty ? "Add an app, website or Shortcut to get started." :
                        "Open a tool here or use the picker while working in another app.")
                        .foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                Button(m.profile.tools.isEmpty ? "Add tools…" : "Edit tools…",systemImage:"pencil") {
                    m.edit(tools:true)
                }.buttonStyle(.quiet)
                    .help("Choose the apps, websites and Apple Shortcuts in this profile’s picker.")
            }
            VStack(alignment:.leading,spacing:20) {
                if !m.profile.tools.isEmpty {
                    // The tools stand on the ribbon, each on its own piece.
                    VStack(spacing:6) {
                        HStack(alignment:.bottom,spacing:0) {
                            ForEach(m.profile.tools) { tool in
                                launcher(tool,enabled:available && rule.tools.contains(tool))
                            }
                        }
                        RibbonPieces(filled:available ? m.profile.tools.count:0,count:m.profile.tools.count).frame(height:20)
                    }.padding(.top,4)
                }
                HStack(spacing:12) {
                    Button {
                        m.preferencesPane = .tools
                        m.page = .settings
                    } label: {
                        Label(m.config.shortcut ? "Shortcut  " + m.shortcutChord.label : "Set keyboard shortcut",systemImage:"keyboard")
                    }.buttonStyle(.quiet)
                        .help("Open Settings to choose the keys that bring up Quick Tools.")
                    Spacer()
                    if current {
                        Button("Open picker") { m.openTools() }.buttonStyle(PrimaryButton())
                            .disabled(!available || m.profile.tools.isEmpty)
                            .help("Show this profile’s tools so you can choose one to open.")
                    } else {
                        Button("Show active profile") { m.selected = active.id }.buttonStyle(.quiet)
                            .help("View the tools FLOW currently uses without changing your pin.")
                    }
                }
            }.padding(22).background(FlowSurface())
            VStack(alignment:.leading,spacing:12) {
                DisclosureGroup(isExpanded:$showWindows) {
                    WindowPairsView().padding(.top,10)
                } label: {
                    Text("Arrange two windows").font(Ink.title(15))
                        .help("Select a pair of windows and choose how they share the screen.")
                }
                PaperLine()
                DisclosureGroup {
                    WorkflowRehearsalView().padding(.top,10)
                } label: {
                    Text("Workflows").font(Ink.title(15))
                        .help("Build a sequence of tools and approve each step separately.")
                }
            }.disclosureGroupStyle(PaperDisclosure()).padding(.horizontal,22).padding(.vertical,16).background(FlowSurface())
        }
        .onAppear { if m.windowPairs.enabled || m.windowPairs.canRestore { showWindows = true } }
    }

    private func launcher(_ tool:Tool, enabled:Bool) -> some View {
        let url = m.target(tool)
        let detail = url == nil ? "Unavailable" : tool.shortcutName != nil ? "Apple Shortcut" : tool.url?.host ?? "Application"
        return Button { m.openShortcutItem(tool) } label: {
            VStack(spacing:9) {
                Group {
                    if let url, tool.url == nil, tool.shortcutName == nil {
                        Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable()
                    } else {
                        Image(systemName:tool.shortcutName != nil ? "square.stack.3d.up.fill" : tool.url == nil ? "app.dashed":"globe")
                            .font(.system(size:38,weight:.medium)).foregroundStyle(.ink)
                    }
                }.frame(width:60,height:60)
                VStack(spacing:1) {
                    Text(tool.title).font(.system(size:14,weight:.bold)).lineLimit(1)
                    Text(detail).font(.system(size:12)).foregroundStyle(.soft).lineLimit(1)
                }
            }.padding(.horizontal,8).padding(.vertical,10).frame(maxWidth:.infinity)
        }.buttonStyle(PaperPress(shape:RoundedRectangle(cornerRadius:12,style:.continuous),lift:true))
            .disabled(!enabled || url == nil).help(tool.target)
            .accessibilityLabel("Open " + tool.title + ", " + detail)
    }
}

/// A card that opens to show more. The arrow turns, the content is laid below.
struct RailSection<Content:View>: View {
    let title:String
    let symbol:String
    var help = ""
    @Binding var open:Bool
    @ViewBuilder let content:() -> Content
    @EnvironmentObject private var m:Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            Button { withAnimation(reduced || m.reduce ? nil:Ink.glide) { open.toggle() } } label: {
                HStack(spacing:12) {
                    Image(systemName:symbol).font(.system(size:15,weight:.semibold)).frame(width:22)
                    Text(title).font(.system(size:14,weight:.bold))
                    Spacer()
                    Image(systemName:"chevron.right").font(.system(size:12,weight:.bold)).rotationEffect(.degrees(open ? 90:0))
                }.padding(.horizontal,16).frame(minHeight:48)
            }.buttonStyle(PaperTap()).help(help)
                .accessibilityValue(open ? "Expanded":"Collapsed")
            if open { content().padding(.horizontal,16).padding(.top,6).padding(.bottom,16) }
        }.background(FlowSurface())
    }
}
