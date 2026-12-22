import SwiftUI
import FlowCore

struct Dashboard: View {
    @EnvironmentObject var m: Workspace
    @Environment(\.openWindow) var openWindow
    @Environment(\.accessibilityReduceMotion) var systemReduce
    var still: Bool { systemReduce || m.reduce }
    @State private var commands = false
    @Namespace private var navigation
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 965
            HStack(spacing:0) {
                sidebar(short:geo.size.height < 630).frame(width:compact ? 184:218)
                Color.primary.opacity(0.09).frame(width:1)
                VStack(spacing:0) {
                    header.frame(height:geo.size.height < 690 ? 57:69)
                    Color.primary.opacity(0.075).frame(height:1)
                    if !m.notice.isEmpty {
                        HStack { Text(m.notice); Spacer(); Button("Dismiss") { m.notice = "" }.buttonStyle(.link) }
                            .padding(10).background(.quaternary)
                    }
                    Group {
                        if m.paused && m.page != .settings && m.page != .diagnostics {
                            PausedRecoveryView().frame(maxWidth:.infinity,maxHeight:.infinity)
                        } else if m.page == .gestures {
                            GestureStudio()
                        } else {
                            ScrollView {
                                VStack(alignment:.leading,spacing:18) {
                                    switch m.page {
                                    case .overview: Home()
                                    case .controls: Controls(wide:geo.size.width >= 1240)
                                    case .gestures: EmptyView()
                                    case .profiles: Profiles()
                                    case .test: Practice(session:m.runtime)
                                    case .compare: Comparison()
                                    case .audit: GestureAuditView()
                                    case .setup: SetupView()
                                    case .settings: Preferences()
                                    case .diagnostics: Diagnostics()
                                    case .tools: ToolShelf()
                                    }
                                }.frame(maxWidth:m.page == .controls && geo.size.width >= 1240 ? 1230 : geo.size.width >= 1240 ? 920 : 780,alignment:.leading)
                                    .padding(geo.size.width >= 1240 ? 32 : 28).frame(maxWidth:.infinity)
                            }
                        }
                    }
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                    .id(m.page)
                    .transition(still ? .identity:.opacity.combined(with:.offset(y:4)))
                }.background(Color(rgb:m.dark ? 0x0e141e:0xf3f6fb))
            }
            .animation(still ? nil:.easeInOut(duration:0.22),value:m.page)
            .animation(still ? nil:.easeOut(duration:0.2),value:m.paused)
        }
        .ignoresSafeArea(.container,edges:.top)
        .frame(minWidth:790,minHeight:565)
        .focusedSceneValue(\.dashboardShortcuts, commands ? nil : DashboardShortcuts(
            available:Set(DashboardAction.allCases.filter { $0.allowed(in:m) }),
            perform:{ action in
                guard !commands, let window = NSApp.keyWindow, window.attachedSheet == nil, window.sheetParent == nil else { return }
                action.perform(in:m) { commands = true }
            }))
        .onChange(of:m.page) { _,page in
            m.stop()
            if page == .gestures && m.edge.doubleTap { m.edge = .right }
            if page == .test || page == .compare || page == .audit || page == .setup { m.endLive("Stopped for practice") }
        }
        .onChange(of:m.selected) { _,_ in m.stop() }
        .onAppear { m.showPicker = { openWindow(id:"picker") } }
        .sheet(isPresented:$m.showingEveryday) {
            EverydayView(session:m.everyday).environmentObject(m)
        }
        .sheet(isPresented:$commands) { CommandPalette().environmentObject(m) }
        .sheet(item:Binding(get:{m.draft.map { DraftBox(value:$0) }},set:{if $0 == nil { m.draft = nil }})) { box in
            Editor(value:box.value,selected:m.selected,tab:m.editorTab).environmentObject(m)
        }
        .alert("FLOW",isPresented:Binding(get:{m.issue != nil},set:{ if !$0 { m.issue = nil } })) { Button("OK") { m.issue = nil } } message: { Text(m.issue ?? "") }
    }

    func sidebar(short:Bool) -> some View {
        VStack(alignment:.leading,spacing:5) {
            Button { m.page = .overview } label: { Wordmark().frame(height:40).fixedSize() }
                .buttonStyle(.plain).accessibilityLabel("FLOW overview").padding(.top,short ? 33:43).padding(.leading,7).padding(.bottom,short ? 6:22)
            ForEach([Page.controls,.overview,.gestures,.test,.profiles,.tools,.settings],id:\.self) { item in
                if item == .profiles || item == .settings { Divider().opacity(0.65).padding(.horizontal,10).padding(.vertical,short ? 4:10) }
                let current = item == m.page || (m.page == .compare && item == .gestures) || (m.page == .audit && item == .test) || (m.page == .diagnostics && item == .settings)
                Button {
                    if m.page != item {
                        if item == .test { m.guided = false; if m.edge.doubleTap { m.edge = .right } }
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
            }
            GeometryReader { gap in
                if gap.size.height > 70 {
                    FlowStrands().frame(height:min(155,gap.size.height - 10))
                        .frame(maxHeight:.infinity,alignment:.bottom)
                }
            }.padding(.horizontal,-13)
            Button {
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
            .background(LinearGradient(colors:m.dark ? [Color(rgb:0x161e2c),Color(rgb:0x101929)]:[Color(rgb:0xfafcff),Color(rgb:0xe8effa)],startPoint:.top,endPoint:.bottom))
    }

    var header: some View {
        HStack(spacing:9) {
            if m.page == .test || m.page == .compare || m.page == .audit || m.page == .diagnostics {
                Button { m.page = m.page == .diagnostics ? .settings : m.page == .audit ? .overview:.gestures } label: {
                    Image(systemName:"chevron.left").font(.title3).padding(5)
                }.buttonStyle(.plain).accessibilityLabel("Back")
            }
            Text(m.page.rawValue).accessibilityAddTraits(.isHeader).font(.system(size:24,weight:.semibold)).tracking(-0.5).lineLimit(1).minimumScaleFactor(0.78)
            Spacer()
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
                    Text(m.selected == "*" ? "Default profile":m.profile.name).lineLimit(1).truncationMode(.middle).frame(maxWidth:126)
                    Image(systemName:"chevron.down").font(.caption)
                }.font(.system(size:14,weight:.medium)).padding(.horizontal,12).frame(height:35)
                    .background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:10))
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(.primary.opacity(0.1)))
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(m.page == .test && m.runtime.running)
                .accessibilityLabel("Preview profile")
                .accessibilityValue(m.selected == "*" ? "Default profile" : m.profile.name)
        }.padding(.horizontal,28)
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
                    let shape = RoundedRectangle(cornerRadius:12,style:.continuous)
                    shape.fill(LinearGradient(colors:dark ? [Color(rgb:0x1b4266),Color(rgb:0x1d3051)] :
                        [Color(rgb:0xd2e7ff),Color(rgb:0xe1edff)],startPoint:.leading,endPoint:.trailing))
                        .overlay(shape.strokeBorder(Color.flow.opacity(0.17)))
                        .overlay(alignment:.leading) {
                            Capsule().fill(Color(rgb:dark ? 0x42dbff:0x1165ec)).frame(width:3,height:17)
                        }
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
            .background(LinearGradient(colors:[Color(rgb:0x1469e6),Color(rgb:0x204dde)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:11,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:11,style:.continuous).strokeBorder(.white.opacity(0.13)))
            .shadow(color:Color(rgb:0x125ace).opacity(enabled ? 0.19:0),radius:4,y:2)
            .brightness(hover && enabled ? 0.05:0)
            .scaleEffect(configuration.isPressed && !reduced ? 0.975:1)
            .animation(reduced ? nil:.easeOut(duration:0.14),value:configuration.isPressed)
            .opacity(enabled ? 1:0.45).onHover { hover = $0 }
    }
}

struct Home: View {
    @EnvironmentObject var m: Workspace
    var body: some View {
        HStack(spacing:12) {
            VStack(alignment:.leading,spacing:10) {
                Text("Make your Mac flow.").font(.system(size:29,weight:.semibold)).tracking(-0.8)
                    .accessibilityAddTraits(.isHeader)
                Text("Try the same movement on different edges.").font(.system(size:14))
                    .foregroundStyle(Color(rgb:0xc7def5)).fixedSize(horizontal:false,vertical:true)
                Button { if !m.edge.vertical { m.edge = .right }; m.page = .compare } label: {
                    Label("Compare gestures",systemImage:"play.fill")
                }.buttonStyle(PrimaryButton()).padding(.top,7)
            }.layoutPriority(1)
            Spacer(minLength:0)
            Image(nsImage:Brand.logo).resizable().scaledToFit().frame(minWidth:74,maxWidth:114,maxHeight:102)
                .shadow(color:Color.cyan.opacity(0.16),radius:22).padding(.trailing,12).accessibilityHidden(true)
        }.padding(25).foregroundStyle(.white)
            .background(alignment:.trailing) {
                GeometryReader { proxy in
                    FlowStrands().frame(width:proxy.size.width * 0.58,height:proxy.size.height)
                        .mask(LinearGradient(colors:[.clear,.white],startPoint:.leading,endPoint:.trailing))
                        .frame(maxWidth:.infinity,alignment:.trailing)
                }
            }
            .background(LinearGradient(colors:[Color(rgb:0x112038),Color(rgb:0x0e2748),Color(rgb:0x12375c)],
                                       startPoint:.leading,endPoint:.trailing))
            .clipShape(RoundedRectangle(cornerRadius:21,style:.continuous))
        Button { m.page = .audit } label: {
            HStack(spacing:12) {
                Image(systemName:"checkmark.shield").font(.title2).foregroundStyle(Color.flow)
                VStack(alignment:.leading,spacing:4) {
                    Text("Check all gestures").font(.headline)
                    Text("Simulate every app’s rules without touching the trackpad.").foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName:"chevron.right")
            }.padding(15).background(Color.flow.opacity(0.08),in:RoundedRectangle(cornerRadius:14))
        }.buttonStyle(.plain)
        SafariGuide()
        Text(m.profile.name + " profile").font(.title2.bold())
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
    @State private var preview:Tool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack {
            Heading(m.profile.name + " tools","Select a tool to preview it without opening it.")
            Spacer()
            Button("Edit tools…") { m.edit(tools:true) }.controlSize(.large)
        }
        LazyVGrid(columns:[GridItem(.adaptive(minimum:135,maximum:220),spacing:12)],alignment:.leading,spacing:12) {
            ForEach(m.profile.tools) { tool in
                let chosen = preview == tool
                Button {
                    withAnimation(reduceMotion || m.reduce ? nil:.easeOut(duration:0.17)) { preview = tool }
                } label: {
                    VStack(spacing:10) {
                        if let url = m.target(tool), tool.url == nil, tool.shortcutName == nil {
                            Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:54,height:54)
                        } else { Image(systemName:tool.shortcutName != nil ? "square.stack.3d.up.fill" : "globe").font(.largeTitle).frame(height:54) }
                        Text(tool.title).font(.headline).lineLimit(1)
                    }.frame(maxWidth:.infinity,minHeight:115).background { FlowSurface() }
                        .overlay {
                            if chosen {
                                RoundedRectangle(cornerRadius:17,style:.continuous).strokeBorder(Color.flow,lineWidth:2)
                                Image(systemName:"checkmark.circle.fill").foregroundStyle(Color.flow)
                                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                                    .padding(11).accessibilityHidden(true)
                            }
                        }
                }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected:[]).help(tool.target).disabled(m.target(tool) == nil || m.profile.excluded)
            }
        }
        Card {
            if let preview {
                Label("Would open " + preview.title,systemImage:"eye").font(.headline)
                Text(preview.target).textSelection(.enabled).lineLimit(2).foregroundStyle(.secondary)
            } else {
                Label("Live picker",systemImage:"square.grid.2x2.fill").font(.headline)
            }
            Divider()
            Picker("Live profile",selection:$m.pinned) {
                Text("Automatic").tag(nil as String?)
                ForEach(m.config.profiles.filter { !$0.excluded }) { Text($0.name).tag(Optional($0.id)) }
            }
            HStack {
                Text("Choose a tool in the picker to launch it.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Spacer()
                Button("Open live picker") { m.openTools() }.buttonStyle(PrimaryButton())
            }
        }.onChange(of:m.selected) { _,_ in preview = nil }
            .onChange(of:m.config) { _,_ in preview = nil }
        WindowPairsView()
        WorkflowRehearsalView()
    }
}
