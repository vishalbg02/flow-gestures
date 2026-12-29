import SwiftUI
import FlowCore

extension Trigger {
    /// Where a double tap belongs, in the middle of a sentence.
    var spot: String {
        switch self {
        case .corner: "top-right corner"
        case .topLeft: "top-left corner"
        case .bottomLeft: "bottom-left corner"
        case .bottomRight: "bottom-right corner"
        case .topMiddle: "middle of the top edge"
        case .leftMiddle: "middle of the left edge"
        case .rightMiddle: "middle of the right edge"
        case .center: "center of the trackpad"
        default: "bottom center"
        }
    }
    /// The same place on a small label.
    var place: String {
        switch self {
        case .corner: "Top right"
        case .topLeft: "Top left"
        case .bottomLeft: "Bottom left"
        case .bottomRight: "Bottom right"
        case .topMiddle: "Top"
        case .leftMiddle: "Left"
        case .rightMiddle: "Right"
        case .center: "Center"
        default: "Bottom"
        }
    }
}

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

    /// The same movement as one short step per line. A diagram's order, in words.
    func steps(flipped: Bool = false) -> [String] {
        if match.action == .off { return ["Choose Edit to give this gesture an action"] }
        if match.action.needsDetail && match.detail == nil { return [movementHint] }
        var steps = [String]()
        if let key = tuning.key { steps.append(tuning.fresh ? "Press and hold \(key.rawValue)":"Hold \(key.rawValue)") }
        if trigger.doubleTap {
            return steps + ["Tap the \(trigger.spot) twice"]
        }
        let level = match.action.isLevel, more = trigger.vertical ? "up":"right", less = trigger.vertical ? "down":"left"
        let turned = flipped && trigger.vertical
        let slide = level ? "Slide \(turned ? less:more) for more, \(turned ? more:less) for less":"Slide \(trigger.vertical ? "up or down":"left or right")"
        if tuning.centerTurn { return ["Touch the bottom edge, near the center","Move up a little",slide + ", then lift"] }
        steps.append(tuning.isEasy ? "Touch right at the \(trigger.rawValue.lowercased())":"Touch the \(trigger.rawValue.lowercased())")
        if tuning.usesTurn { steps.append("Move \(inwardDirection) 1–2 cm") }
        else if let delay = tuning.holdMS { steps.append("Hold still for \(delay) ms") }
        steps.append(level ? slide:slide + ", then lift")
        return steps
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

/// Numbered steps, each on its own slip.
struct StepList: View {
    let steps: [String]
    let label: String
    var body: some View {
        VStack(alignment:.leading,spacing:7) {
            ForEach(Array(steps.enumerated()),id:\.offset) { index,step in
                HStack(alignment:.firstTextBaseline,spacing:9) {
                    Text("\(index+1)").font(.system(size:12,weight:.heavy)).foregroundStyle(LevelTone.ink)
                        .padding(.leading,7).padding(.trailing,10).frame(height:20).background(Ink.cyan,in:Cut(radius:5))
                    Text(step).font(.system(size:14,weight:.semibold)).fixedSize(horizontal:false,vertical:true)
                }
            }
        }.accessibilityElement(children:.ignore).accessibilityLabel(label)
    }
}

/// The nine places for a double tap, laid out like the trackpad.
struct TapGrid<Item:View>: View {
    @ViewBuilder let item: (Trigger) -> Item
    static var rows: [[Trigger]] { [[.topLeft,.topMiddle,.corner],[.leftMiddle,.center,.rightMiddle],[.bottomLeft,.media,.bottomRight]] }
    var body: some View {
        VStack(spacing:0) {
            ForEach(Array(Self.rows.enumerated()),id:\.offset) { index,row in
                if index > 0 { Spacer(minLength:0) }
                ZStack {
                    HStack(spacing:0) { item(row[0]); Spacer(minLength:0); item(row[2]) }
                    item(row[1])
                }
            }
        }
    }
}

/// Every edge as a quiet strip. Only the chosen one is thick and in color.
struct PadEdges: View {
    let edge: Trigger
    let action: (Trigger) -> Action
    @Environment(\.colorScheme) private var scheme
    static func color(_ edge: Trigger,_ action: Action,_ scheme: ColorScheme) -> Color {
        if action == .off { return Ink.line(scheme) }
        if action.warm { return Ink.amber }
        switch edge {
        case .right, .corner, .bottomRight, .rightMiddle: return Ink.blue
        case .bottom, .media: return Ink.azure
        default: return scheme == .dark ? Ink.cyan:Ink.indigo
        }
    }
    var body: some View {
        Canvas { context,size in
            for side in Studio.edges {
                let on = side == edge, t:CGFloat = on ? 10:5
                let rect = switch side {
                case .left: CGRect(x:0,y:0,width:t,height:size.height)
                case .right: CGRect(x:size.width-t,y:0,width:t,height:size.height)
                case .top: CGRect(x:0,y:0,width:size.width,height:t)
                default: CGRect(x:0,y:size.height-t,width:size.width,height:t)
                }
                // Cut the ends at the corners, so neighbors meet on a slant.
                let c = CGPoint(x:size.width/2,y:size.height/2), w = size.width, h = size.height
                var wedge = Path()
                switch side {
                case .left: wedge.addLines([.zero,CGPoint(x:c.y,y:c.y),CGPoint(x:0,y:h)])
                case .right: wedge.addLines([CGPoint(x:w,y:0),CGPoint(x:w-c.y,y:c.y),CGPoint(x:w,y:h)])
                case .top: wedge.addLines([.zero,CGPoint(x:c.y,y:c.y),CGPoint(x:w-c.y,y:c.y),CGPoint(x:w,y:0)])
                default: wedge.addLines([CGPoint(x:0,y:h),CGPoint(x:c.y,y:c.y),CGPoint(x:w-c.y,y:c.y),CGPoint(x:w,y:h)])
                }
                wedge.closeSubpath()
                context.drawLayer { layer in
                    layer.clip(to:wedge)
                    layer.fill(Path(rect),with:.color(on ? Self.color(side,action(side),scheme):action(side) == .off ? Ink.line(scheme):Color(rgb:scheme == .dark ? 0x4a52a0:0xa9b6f2)))
                }
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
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
                                forward:true,tuning:route.tuning,app:app,pin:pin)
                    .id(edge)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                if edge.doubleTap {
                    TapGrid { padButton($0) }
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
                Image(systemName:item.doubleTap && action == .off ? "plus":action.icon).frame(width:15)
                // Nine taps share the pad. Hovering or choosing one names it.
                if !active && !item.doubleTap { Text(name).lineLimit(1) }
            }
            .font(.system(size:compact ? 12:13,weight:.semibold))
            .foregroundStyle(active ? (action.warm ? LevelTone.ink:.white):Color.primary)
            .padding(.leading,8).padding(.trailing,active || item.doubleTap ? 11:13).frame(height:28)
            .background(active ? (action.warm ? Ink.amber:Ink.action):hover == item ? Ink.raised(scheme):Ink.card(scheme),in:Cut(radius:7))
            .overlay(Cut(radius:7).strokeBorder(active ? .clear:Ink.line(scheme),lineWidth:1))
            .padding(7)
            .padding(.top,active && item.vertical ? 68:0)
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
                PadEdges(edge:edge) { config.resolve($0,app:app,pinned:pin).action }
                    .clipShape(RoundedRectangle(cornerRadius:13,style:.continuous)).padding(1)
                if edge.doubleTap {
                    TapGrid { target($0) }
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
            HStack(spacing:6) {
                Image(systemName:item.doubleTap && action == .off ? "plus":action.icon)
                // Nine taps share the small pad. Only the chosen one spells out its place.
                if !item.doubleTap || active { Text(item.doubleTap ? item.place:action.shortName).lineLimit(1).fixedSize() }
            }
                .font(.system(size:compact ? 12:13,weight:.semibold))
                .padding(.vertical,compact ? 5:8).padding(.leading,8).padding(.trailing,13)
                .foregroundStyle(active ? (action.warm ? LevelTone.ink:.white):Color.primary)
                .background(active ? (action.warm ? Ink.amber:Ink.action):hover == item ? Ink.raised(scheme):Ink.card(scheme),in:Cut(radius:7))
                .overlay(Cut(radius:7).strokeBorder(active ? .clear:Ink.line(scheme),lineWidth:1))
                .padding(8)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { entered in hover = entered ? item:nil }
        .accessibilityLabel(item.rawValue + " · " + match.title)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityHint(LiveRoute(item,config:config,app:app,pinned:pin,soundEnabled:true).movementHint)
    }
}
