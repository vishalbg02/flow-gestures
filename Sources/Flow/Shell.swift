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

struct Dashboard: View {
    @EnvironmentObject var m: Workspace
    @Environment(\.openWindow) var openWindow
    @Environment(\.accessibilityReduceMotion) var systemReduce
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
                            } else { Color.primary.opacity(0.09).frame(width:1) }
                        }
                        .transition(still ? .identity:.move(edge:.leading))
                }
                VStack(spacing:0) {
                    if !welcome {
                        header(width:width,visible:visible,narrow:detailWidth < 675)
                            .frame(height:geo.size.height < 690 ? 54:62)
                        if let tour = m.tour, tour.stop.page == m.page, !m.paused {
                            TourBanner(stop:tour.stop)
                                .frame(maxWidth:wide ? 920:780)
                                .padding(.horizontal,wide ? 32:26).padding(.bottom,6)
                        }
                    }
                    if !m.notice.isEmpty {
                        HStack { Text(m.notice); Spacer(); Button("Dismiss") { m.notice = "" }.buttonStyle(.link) }
                            .padding(10).background(.quaternary)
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
                                }.frame(maxWidth:m.page == .controls && wide ? 1230 : wide ? 920 : 780,alignment:.leading)
                                    .padding(.horizontal,wide ? 32 : 26).padding(.top,12).padding(.bottom,26).frame(maxWidth:.infinity)
                            }
                        }
                    }
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                    .id(m.page)
                    .transition(still ? .identity:.opacity.combined(with:.offset(y:4)))
                }.background(Color(rgb:m.dark ? 0x0e141e:0xf3f6fb))
            }
            .onChange(of:width < 840) { _,_ in sidebarState.compactOpen = false }
            .animation(still ? nil:.easeInOut(duration:0.22),value:m.page)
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
            Button { sidebarState.compactOpen = false; m.page = .controls } label: { Wordmark().frame(height:32).fixedSize() }
                .buttonStyle(.plain).accessibilityLabel("FLOW Controls").padding(.top,short ? 38:48).padding(.leading,9).padding(.bottom,short ? 13:24)
            ForEach(Page.sidebar,id:\.self) { item in
                if item == .settings { Divider().opacity(0.65).padding(.horizontal,10).padding(.vertical,short ? 4:10) }
                let current = item == m.page
                Button {
                    sidebarState.compactOpen = false
                    if m.page != item {
                        m.notice = ""; m.page = item
                    }
                } label: {
                    HStack(spacing:12) {
                        Image(systemName:item.icon).font(.system(size:16,weight:current ? .semibold:.regular))
                            .frame(width:21).accessibilityHidden(true)
                        Text(item.rawValue).font(.system(size:15,weight:current ? .semibold:.medium))
                    }.padding(.horizontal,12).frame(maxWidth:.infinity,minHeight:short ? 38:42,alignment:.leading)
                        .contentShape(Rectangle())
                }.buttonStyle(NavStyle(selected:current,dark:m.dark,navigation:navigation,still:still))
                    .accessibilityAddTraits(current ? .isSelected : [])
                    .help(PageHelp.guide(for:item)?.summary ?? item.rawValue)
            }
            Spacer(minLength:10)
            Button {
                sidebarState.compactOpen = false
                m.page = .setup
            } label: {
                Label(m.live ? "Stop & learn" : "Learn FLOW",systemImage:"book")
                    .font(.system(size:14,weight:.medium))
                    .frame(maxWidth:.infinity,minHeight:35,alignment:.leading)
                    .padding(.leading,12).contentShape(Rectangle())
            }.buttonStyle(NavStyle(selected:m.page == .setup,dark:m.dark,navigation:navigation,still:still))
                .accessibilityAddTraits(m.page == .setup ? .isSelected : [])
                .disabled(m.paused || m.runtime.running || m.runtime.capturing)
                .help(m.live ? "Stop gestures and open guided setup" : "See how FLOW works")
            Divider()
            HStack(spacing:8) {
                Circle().fill(m.paused ? Color.orange:m.live ? .mint:.secondary.opacity(0.65)).frame(width:7,height:7)
                    .overlay(Circle().stroke(.primary.opacity(0.08)).padding(-3)).accessibilityHidden(true)
                Text(m.paused ? "Paused":m.live ? "Gestures on":"Gestures off").font(.system(size:13,weight:.medium)).lineLimit(1).minimumScaleFactor(0.85)
                Spacer()
                Button { m.togglePause() } label: {
                    Image(systemName:m.paused ? "play.fill":"pause.fill").font(.system(size:11))
                        .frame(width:26,height:26).overlay(Circle().stroke(.primary.opacity(0.18)))
                }.buttonStyle(.plain).help(m.paused ? "Resume FLOW":"Pause FLOW")
                    .accessibilityLabel(m.paused ? "Resume FLOW":"Pause FLOW")
            }.padding(.horizontal,9).padding(.vertical,11)
        }.padding(.horizontal,13).padding(.bottom,10)
            .background(Color(rgb:m.dark ? 0x141c28:0xeaf0f8))
    }

    private func header(width:CGFloat,visible:Bool,narrow:Bool) -> some View {
        let toggle = visible ? "Hide sidebar" : "Show sidebar"
        return HStack(spacing:9) {
            Button {
                withAnimation(still ? nil:.easeInOut(duration:0.21)) {
                    if let hidden = sidebarState.toggle(width:width), m.canRefreshDevices {
                        UserDefaults.standard.set(hidden,forKey:SidebarState.defaultsKey)
                    }
                }
            } label: {
                Image(systemName:"sidebar.left").font(.system(size:17,weight:.medium))
            }.buttonStyle(FlowIconButton()).accessibilityLabel(toggle)
                .help(toggle + "  ⌃⌘S").keyboardShortcut("s",modifiers:[.control,.command])
            if !visible {
                Button { m.togglePause() } label: {
                    Image(systemName:m.paused ? "play.circle":"pause.circle").font(.system(size:17))
                }.buttonStyle(FlowIconButton()).help(m.paused ? "Resume FLOW":"Pause FLOW")
                    .accessibilityLabel(m.paused ? "Resume FLOW":"Pause FLOW")
            }
            Text(m.page.rawValue).accessibilityAddTraits(.isHeader).font(.system(size:24,weight:.semibold)).tracking(-0.5).lineLimit(1).minimumScaleFactor(0.78)
            if (!m.paused || m.page == .settings), let guide = PageHelp.guide(for:m.page,pane:m.preferencesPane) {
                PageHelpButton(guide:guide).id(guide.title)
            }
            Spacer()
            if m.page == .controls && m.tour == nil && !m.paused {
                Button { m.tour = AppTour() } label: {
                    Label("App tour",systemImage:"map")
                }.buttonStyle(.borderless).help("Show where to find FLOW’s controls")
                    .disabled(!m.canUseTools || m.picker != nil)
            }
            WindowModeButton()
            Button {
                DashboardAction.find.perform(in:m) { commands = true }
            } label: {
                Image(systemName:"magnifyingglass").font(.system(size:17)).frame(width:28,height:30)
            }.buttonStyle(FlowIconButton()).keyboardShortcut("k",modifiers:.command)
                .accessibilityLabel("Search commands").help("Search commands  ⌘K")
                .disabled(!DashboardAction.find.allowed(in:m))
            Button {
                withAnimation(still ? nil:.easeInOut(duration:0.25)) { SetupCoordinator.toggleTheme(m) }
            } label: {
                Image(systemName:m.dark ? "sun.max":"moon").font(.system(size:18)).frame(width:28,height:30)
            }.buttonStyle(FlowIconButton()).help("Switch appearance").accessibilityLabel("Switch appearance").accessibilityValue(m.dark ? "Dark" : "Light")
            if (m.page == .tools || m.page == .gestures) && m.config.profiles.count > 1 {
            Divider().frame(height:19).padding(.horizontal,5)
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
                HStack(spacing:9) {
                    Image(systemName:"square.3.layers.3d").font(.system(size:16))
                    if !narrow {
                        Text(m.selected == "*" ? "Default profile":m.profile.name).lineLimit(1).truncationMode(.middle).frame(maxWidth:126)
                    }
                    Image(systemName:"chevron.down").font(.caption)
                }.font(.system(size:14,weight:.medium)).padding(.horizontal,12).frame(height:35)
                    .background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:10))
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(.primary.opacity(0.1)))
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(m.page == .test && m.runtime.running)
                .accessibilityLabel("Preview profile")
                .accessibilityValue(m.selected == "*" ? "Default profile" : m.profile.name)
                .help("Choose the profile to view or edit. This leaves your active profile and pin unchanged.")
            }
        }.padding(.leading,visible ? 20 : 86).padding(.trailing,24)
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
            Rectangle().fill(hover || changing ? Color.flow.opacity(0.8) : Color.primary.opacity(0.09))
                .frame(width:1)
            Capsule().fill(Color.secondary.opacity(hover || changing ? 0.7:0.3))
                .frame(width:3,height:28).padding(.trailing,3)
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
    var dark: Bool
    let navigation: Namespace.ID
    let still:Bool
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? Color(rgb:dark ? 0xc1eaff:0x064fc2) : Color.primary.opacity(hover ? 1:0.83))
            .background {
                if selected {
                    RoundedRectangle(cornerRadius:9,style:.continuous)
                        .fill(Color(rgb:dark ? 0x233b59:0xdbeaff))
                        .matchedGeometryEffect(id:"selected",in:navigation)
                } else {
                    RoundedRectangle(cornerRadius:12,style:.continuous).fill(.primary.opacity(hover ? 0.055:0))
                }
            }
            .onHover { hover = $0 }.opacity(configuration.isPressed ? 0.72:1)
            .animation(still ? nil:.easeOut(duration:0.14),value:hover)
    }
}
struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size:14,weight:.semibold)).foregroundStyle(.white)
            .padding(.horizontal,17).frame(height:40)
            .background(Color(rgb:0x125fe0),in:RoundedRectangle(cornerRadius:10,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:11,style:.continuous).strokeBorder(.white.opacity(0.13)))
            .brightness(hover && enabled ? 0.05:0)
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
            HStack(spacing:12) {
                Image(systemName:"checkmark.shield").font(.title2).foregroundStyle(Color.flow)
                VStack(alignment:.leading,spacing:4) {
                    Text(m.live ? "Stop and check all gestures" : "Check all gestures").font(.headline)
                    Text("Simulate every app’s rules without touching the trackpad.").foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName:"chevron.right")
            }.padding(15).background(Color.flow.opacity(0.08),in:RoundedRectangle(cornerRadius:14))
        }.buttonStyle(.plain)
        SafariGuide()
        HStack {
            Text("Preview · " + m.profile.name).font(.title2.bold()).lineLimit(1)
            Spacer()
            if session.profile.id != m.profile.id {
                Button("Show " + session.profile.name) { m.selected = session.profile.id }
                    .lineLimit(1).frame(maxWidth:210,alignment:.trailing)
                    .help("Preview the current profile without changing your pin")
            }
        }
        Card {
            ForEach(Studio.edges) { edge in
                let action = m.config.resolve(edge,app:m.selected).action
                Button { m.edge = edge; m.page = .gestures } label: {
                    HStack(spacing:14) {
                        Image(systemName:action.icon).font(.title2).foregroundStyle(action.tint).frame(width:35)
                        VStack(alignment:.leading,spacing:3) {
                            Text(edge.rawValue).font(.headline)
                            Text(action.rawValue + "  ·  " + m.config.tuning(for:edge,app:m.selected).caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName:"chevron.right").foregroundStyle(.secondary)
                    }.frame(height:44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                if edge != .top { Divider() }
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
                        .font(.title2.weight(.semibold)).lineLimit(1).accessibilityAddTraits(.isHeader)
                    Text(m.profile.excluded ? "FLOW is off for this app." :
                        !current ? "Switch to this profile’s app to use its tools." :
                        rule.action != .tools ? "Enable Quick Tools for this profile to open its apps." :
                        m.profile.tools.isEmpty ? "Add an app, website or Shortcut to get started." :
                        "Open a tool here or use the picker while working in another app.")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                Button(m.profile.tools.isEmpty ? "Add tools…" : "Edit tools…",systemImage:"pencil") {
                    m.edit(tools:true)
                }.controlSize(.large)
                    .help("Choose the apps, websites and Apple Shortcuts in this profile’s picker.")
            }
            if !m.profile.tools.isEmpty {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:min(3,m.profile.tools.count)),spacing:12) {
                    ForEach(m.profile.tools) { tool in
                        launcher(tool,enabled:available && rule.tools.contains(tool))
                    }
                }
            }
            HStack(spacing:12) {
                Button {
                    m.preferencesPane = .tools
                    m.page = .settings
                } label: {
                    Label(m.config.shortcut ? "Shortcut  " + m.shortcutChord.label : "Set keyboard shortcut",systemImage:"keyboard")
                }.buttonStyle(.link)
                    .help("Open Settings to choose the keys that bring up Quick Tools.")
                Spacer()
                if current {
                    Button("Open picker") { m.openTools() }.buttonStyle(PrimaryButton())
                        .disabled(!available || m.profile.tools.isEmpty)
                        .help("Show this profile’s tools so you can choose one to open.")
                } else {
                    Button("Show active profile") { m.selected = active.id }.controlSize(.large)
                        .help("View the tools FLOW currently uses without changing your pin.")
                }
            }
            Divider()
            VStack(alignment:.leading,spacing:16) {
                DisclosureGroup(isExpanded:$showWindows) {
                    WindowPairsView().padding(.top,10)
                } label: {
                    Label("Arrange two windows",systemImage:"rectangle.split.2x1").font(.headline)
                        .help("Select a pair of windows and choose how they share the screen.")
                }
                DisclosureGroup {
                    WorkflowRehearsalView().padding(.top,10)
                } label: {
                    Label("Workflows",systemImage:"square.stack.3d.up").font(.headline)
                        .help("Build a sequence of tools and approve each step separately.")
                }
            }.padding(.horizontal,4)
        }
        .onAppear { if m.windowPairs.enabled || m.windowPairs.canRestore { showWindows = true } }
    }

    private func launcher(_ tool:Tool, enabled:Bool) -> some View {
        let url = m.target(tool)
        let detail = url == nil ? "Unavailable" : tool.shortcutName != nil ? "Apple Shortcut" : tool.url?.host ?? "Application"
        return Button { m.openShortcutItem(tool) } label: {
            VStack(alignment:.leading,spacing:12) {
                HStack(alignment:.top) {
                    if let url, tool.url == nil, tool.shortcutName == nil {
                        Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:44,height:44)
                    } else {
                        Image(systemName:tool.shortcutName != nil ? "square.stack.3d.up.fill" : tool.url == nil ? "app.dashed":"globe")
                            .font(.title).foregroundStyle(Color.flow).frame(width:44,height:44)
                    }
                    Spacer()
                    Image(systemName:"arrow.up.right").foregroundStyle(.secondary).font(.callout)
                }
                VStack(alignment:.leading,spacing:3) {
                    Text(tool.title).font(.system(size:15,weight:.semibold)).lineLimit(1)
                    Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
            }.padding(16).frame(maxWidth:.infinity,alignment:.leading)
                .background(FlowSurface()).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!enabled || url == nil).help(tool.target)
            .accessibilityLabel("Open " + tool.title + ", " + detail)
    }
}
