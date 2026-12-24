import SwiftUI
import FlowCore

extension LiveRoute {
    var inwardDirection: String {
        switch trigger {
        case .left: "right"
        case .right: "left"
        case .bottom: "up"
        default: "down"
        }
    }

    /// Approximate physical cue. The keyless center turn keeps its shorter start.
    var inwardMove: String {
        tuning.centerTurn ? "Move up a little" : "Move \(inwardDirection) about 1–2 cm"
    }

    /// Short instructions for the selected physical edge, independent of the
    /// temporary availability of the player or sound device.
    var movementHint: String {
        if match.action == .off { return match.reason }
        if match.action == .zoom { return "Zoom is unavailable. Choose another action." }
        let hold = tuning.key.map { tuning.fresh ? "Hold \($0.rawValue), then touch the edge right away. " : "Hold \($0.rawValue). " } ?? ""
        if trigger.doubleTap { return hold + "Tap twice in one spot." + (tuning.key == nil ? "" : " Then release.") }
        if tuning.centerTurn { return "From bottom center, move up a little, then left or right. Lift." }
        let along = trigger.vertical ? "up or down" : "left or right"
        if tuning.usesTurn {
            return hold + "\(inwardMove), then slide \(along) about 2 cm and lift."
        }
        let delay = tuning.holdMS.map { "Hold still for \($0) ms. " } ?? ""
        return hold + delay + "Slide \(along) along the edge. Lift."
    }
}

/// Selecting a location only changes this illustration. The surrounding
/// surface decides whether to allow editing. This view has no action driver.
struct EdgeMap: View {
    let config: Config
    let app: String
    let pin: String?
    @Binding var edge: Trigger
    let still: Bool
    let compact: Bool
    let canEdit: Bool
    var embedded = false
    let edit: () -> Void
    @State private var hover: Trigger?
    private var route: LiveRoute { LiveRoute(edge,config:config,app:app,pinned:pin,soundEnabled:true) }

    var body: some View {
        if embedded {
            dashboardMap
        } else {
            menuMap
        }
    }

    // The physical edge is also the hit target. Only the selected edge shows
    // a motion path, leaving the other assignments available for a single click.
    private var dashboardMap: some View {
        VStack(spacing:13) {
            ZStack {
                WelcomeTrackpad(config:config,edge:edge,action:route.match.action,
                                forward:true,tuning:route.tuning)
                    .id(edge)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                if edge.doubleTap {
                    VStack(spacing:0) {
                        HStack { Spacer(); padButton(.corner) }
                        Spacer(minLength:0)
                        padButton(.media)
                    }
                } else {
                    VStack(spacing:0) {
                        padButton(.top)
                        Spacer(minLength:0)
                        padButton(.bottom)
                    }
                    HStack(spacing:0) {
                        padButton(.left)
                        Spacer(minLength:0)
                        padButton(.right)
                    }
                }
            }
            .aspectRatio(1.72,contentMode:.fit)
            .frame(maxWidth:.infinity)
            .animation(still ? nil:.easeInOut(duration:0.18),value:edge)
            Picker("Gesture type",selection:Binding(get:{ edge.doubleTap },set:{ taps in
                edge = taps ? .corner : .right
            })) {
                Text("Slides").tag(false)
                Text("Double taps").tag(true)
            }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:224)
        }
    }

    private func padButton(_ item:Trigger) -> some View {
        let active = edge == item
        let choice = LiveRoute(item,config:config,app:app,pinned:pin,soundEnabled:true)
        let action = choice.match.action
        let name:String = switch action {
        case .tracks: "Tracks"
        case .tools: "Tools"
        case .play: "Playback"
        default: action.rawValue
        }
        return Button { edge = item } label: {
            HStack(spacing:5) {
                Image(systemName:action.icon).frame(width:15)
                if !active { Text(name).lineLimit(1) }
            }
            .font(.system(size:compact ? 12:13,weight:.medium))
            .foregroundStyle(active ? Color.white:Color.primary)
            .padding(.horizontal,active ? 7:9).frame(height:29)
            .background {
                Capsule().fill(active ? Color(rgb:0x135fcf) : Color.primary.opacity(hover == item ? 0.13:0.045))
            }
            .padding(7)
            .padding(.top,active && item.vertical ? 68:0)
            .padding(.trailing,active && !item.vertical ? (item == .corner ? 72:104):0)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
        .onHover { over in hover = over ? item:nil }
        .help(item.rawValue + " · " + action.rawValue)
        .accessibilityLabel(item.rawValue + " · " + action.rawValue)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityHint(choice.movementHint)
    }

    private var menuMap: some View {
        VStack(spacing:compact ? 8 : 16) {
            HStack {
                Text("Trackpad").font(.headline)
                Spacer()
                ForEach([false,true],id:\.self) { taps in
                    Button {
                        edge = taps ? .corner : .right
                    } label: {
                        Text(taps ? "Double taps":"Slides")
                            .font(.system(size:12,weight:.medium))
                            .padding(.horizontal,9).frame(height:26)
                            .background(.white.opacity(edge.doubleTap == taps ? 0.17:0),in:RoundedRectangle(cornerRadius:7))
                            .contentShape(Capsule())
                    }.accessibilityAddTraits(edge.doubleTap == taps ? .isSelected : [])
                }
            }
            ZStack {
                RoundedRectangle(cornerRadius:17)
                    .fill(LinearGradient(colors:[.white.opacity(0.10),.white.opacity(0.025)],startPoint:.topLeading,endPoint:.bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius:17).stroke(.white.opacity(0.21)))
                FlowStrands().opacity(0.37)
                    .clipShape(RoundedRectangle(cornerRadius:17))
                Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:compact ? 31:40)
                    .accessibilityHidden(true)
                if edge.doubleTap {
                    VStack(spacing:0) {
                        HStack { Spacer(); target(.corner) }
                        Spacer()
                        target(.media)
                    }
                } else {
                    VStack { target(.top); Spacer(); target(.bottom) }
                    HStack { target(.left); Spacer(); target(.right) }
                }
            }.frame(height:compact ? 122 : 201)
            VStack(alignment:.leading,spacing:4) {
                HStack(spacing:6) {
                    Text(edge.rawValue).fontWeight(.semibold)
                    Text("·").foregroundStyle(.white.opacity(0.7)).accessibilityHidden(true)
                    Text(route.match.action.rawValue).foregroundStyle(.white.opacity(0.88))
                    Spacer(minLength:2)
                    if canEdit {
                        Button(action:edit) {
                            Label("Edit",systemImage:"pencil").font(.callout.weight(.semibold))
                                .foregroundStyle(Color(rgb:0x9cdcfe)).contentShape(Rectangle())
                        }.accessibilityLabel("Edit " + edge.rawValue)
                    }
                }.font(.headline).lineLimit(1).minimumScaleFactor(0.88)
                Text(route.movementHint)
                    .font(compact ? .callout:.body).foregroundStyle(.white.opacity(0.84))
                    .fixedSize(horizontal:false,vertical:true)
                    .frame(minHeight:compact ? 30:40,alignment:.topLeading)
            }
        }
        .buttonStyle(.plain)
        .padding(compact ? 13:18).foregroundStyle(.white)
        .background {
            RoundedRectangle(cornerRadius:16).fill(
                LinearGradient(colors:[Color(rgb:0x112342),Color(rgb:0x17395c)],
                               startPoint:.topLeading,endPoint:.bottomTrailing))
        }
        .animation(still ? nil:.easeInOut(duration:0.18),value:edge)
    }

    private func target(_ item:Trigger) -> some View {
        let active = edge == item
        let action = config.resolve(item,app:app,pinned:pin).action
        let tint = Color(rgb:0x7ddfff)
        let title:String = switch action {
        case .tracks: "Tracks"
        case .tools: "Tools"
        default: action.rawValue
        }
        return Button { edge = item } label: {
            Label(item.doubleTap ? (item == .corner ? "Top right":"Bottom") : title,systemImage:action.icon)
                .font(.system(size:compact ? 12:13,weight:.semibold))
                .padding(.vertical,compact ? 7:10).padding(.horizontal,10)
                .foregroundStyle(active ? Color(rgb:0x0a2544):.white)
                .background(tint.opacity(active ? 1 : hover == item ? 0.18:0),in:RoundedRectangle(cornerRadius:8))
                .padding(7)
                .overlay(alignment:item == .left ? .leading:item == .right ? .trailing:item == .top ? .top:item == .corner ? .topTrailing:.bottom) {
                    Capsule().fill(tint).frame(width:item.vertical ? 4:item == .corner ? 18:60,height:item.vertical ? 34:4)
                        .opacity(active ? 1:0.35)
                        .padding(.trailing,item == .corner ? 16:0)
                }
                .contentShape(Rectangle())
        }.onHover { entered in hover = entered ? item:nil }
        .accessibilityLabel(item.rawValue + " · " + action.rawValue)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityHint(LiveRoute(item,config:config,app:app,pinned:pin,soundEnabled:true).movementHint)
    }
}
