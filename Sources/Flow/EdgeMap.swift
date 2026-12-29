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
        if match.action.needsDetail && match.detail == nil {
            return match.action == .keys ? "Choose the keys to press first." : "Choose an Apple Shortcut first."
        }
        let hold = tuning.key.map { tuning.fresh ? "Hold \($0.rawValue), then touch the edge right away. " : "Hold \($0.rawValue). " } ?? ""
        if trigger.doubleTap { return hold + "Tap twice in one spot." + (tuning.key == nil ? "" : " Then release.") }
        if tuning.centerTurn { return "From bottom center, move up a little, then left or right. Lift." }
        let along = trigger.vertical ? "up or down" : "left or right"
        if tuning.usesTurn {
            return hold + "\(inwardMove), then slide \(along) about 2 cm and lift."
        }
        if tuning.isEasy { return "Touch right at the edge, then slide \(along). Lift." }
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
    @Environment(\.colorScheme) private var scheme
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
        VStack(spacing:18) {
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
            CutTabs("Gesture type",[(false,"Slides"),(true,"Double taps")],selection:Binding(get:{ edge.doubleTap },set:{ taps in
                edge = taps ? .corner : .right
            }))
        }
    }

    private func padButton(_ item:Trigger) -> some View {
        let active = edge == item
        let choice = LiveRoute(item,config:config,app:app,pinned:pin,soundEnabled:true)
        let action = choice.match.action
        let name = action == .play ? "Playback" : action.shortName
        return Button { edge = item } label: {
            HStack(spacing:5) {
                Image(systemName:action.icon).frame(width:15)
                if !active { Text(name).lineLimit(1) }
            }
            .font(.system(size:compact ? 12:13,weight:.semibold))
            .foregroundStyle(active ? Color.white:Color.primary)
            .padding(.leading,8).padding(.trailing,active ? 11:13).frame(height:28)
            .background(active ? Ink.action:hover == item ? Ink.raised(scheme):Ink.card(scheme),in:Cut(radius:7))
            .overlay(Cut(radius:7).strokeBorder(active ? .clear:Ink.line(scheme),lineWidth:1))
            .padding(7)
            .padding(.top,active && item.vertical ? 68:0)
            .padding(.trailing,active && !item.vertical ? (item == .corner ? 72:104):0)
            .contentShape(Rectangle())
            .animation(still ? nil:Ink.quick,value:hover)
        }.buttonStyle(.plain)
        .onHover { over in hover = over ? item:nil }
        .help(item.rawValue + " · " + choice.match.title)
        .accessibilityLabel(item.rawValue + " · " + choice.match.title)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityHint(choice.movementHint)
    }

    private var menuMap: some View {
        VStack(spacing:compact ? 8 : 16) {
            HStack {
                Text("Trackpad").font(.headline)
                Spacer()
                CutTabs("Gesture type",[(false,"Slides"),(true,"Double taps")],selection:Binding(get:{ edge.doubleTap },set:{ taps in
                    edge = taps ? .corner : .right
                }))
            }
            ZStack {
                PadSlab(radius:14)
                Ribbon(edge:edge,action:route.match.action,value:0.5,impulse:0,active:false,still:true)
                    .clipShape(RoundedRectangle(cornerRadius:13,style:.continuous)).padding(1)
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
                    Text("·").foregroundStyle(Ink.soft).accessibilityHidden(true)
                    Text(route.match.title)
                    Spacer(minLength:2)
                    if canEdit {
                        Button("Edit",action:edit).buttonStyle(.quietSmall)
                            .accessibilityLabel("Edit " + edge.rawValue)
                    }
                }.font(.headline).lineLimit(1).minimumScaleFactor(0.88)
                Text(route.movementHint)
                    .font(compact ? .callout:.body).foregroundStyle(Ink.soft)
                    .fixedSize(horizontal:false,vertical:true)
                    .frame(minHeight:compact ? 30:40,alignment:.topLeading)
            }
        }
        .padding(compact ? 13:18).foregroundStyle(.primary)
        .background(FlowSurface())
        .animation(still ? nil:.easeInOut(duration:0.18),value:edge)
    }

    private func target(_ item:Trigger) -> some View {
        let active = edge == item
        let match = config.resolve(item,app:app,pinned:pin)
        let action = match.action
        return Button { edge = item } label: {
            Label(item.doubleTap ? (item == .corner ? "Top right":"Bottom") : action.shortName,systemImage:action.icon)
                .font(.system(size:compact ? 12:13,weight:.semibold))
                .padding(.vertical,compact ? 5:8).padding(.leading,8).padding(.trailing,13)
                .foregroundStyle(active ? Color.white:.primary)
                .background(active ? Ink.action:hover == item ? Ink.raised(scheme):Ink.card(scheme),in:Cut(radius:7))
                .overlay(Cut(radius:7).strokeBorder(active ? .clear:Ink.line(scheme),lineWidth:1))
                .padding(8)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { entered in hover = entered ? item:nil }
        .accessibilityLabel(item.rawValue + " · " + match.title)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityHint(LiveRoute(item,config:config,app:app,pinned:pin,soundEnabled:true).movementHint)
    }
}
