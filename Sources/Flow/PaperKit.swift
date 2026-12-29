import SwiftUI
import FlowCore

/// Pieces shared by Gestures, Learn FLOW, Profiles, Quick Tools and Settings.
/// Everything here is flat and built from the shapes in Ink and Kit.

/// Text colors that keep 4.5:1 on light and dark sheets. The system's secondary
/// color is too light on tinted ones.
struct PaperInk:ShapeStyle {
    enum Role { case soft, accent, warning }
    let role:Role
    func resolve(in environment:EnvironmentValues) -> Color {
        let dark = environment.colorScheme == .dark
        switch role {
        case .soft:
            if environment.colorSchemeContrast == .increased { return dark ? .white:.black }
            return Color(rgb:dark ? 0xb3b9dc:0x4b5180)
        case .accent: return Ink.accent(environment.colorScheme)
        case .warning: return Color(rgb:dark ? 0xffcf66:0x755000)
        }
    }
}
extension ShapeStyle where Self == PaperInk {
    static var soft:PaperInk { PaperInk(role:.soft) }
    static var ink:PaperInk { PaperInk(role:.accent) }
    static var warning:PaperInk { PaperInk(role:.warning) }
}

/// A hairline cut into the sheet.
struct PaperLine:View {
    @Environment(\.colorScheme) private var scheme
    var body:some View { Ink.line(scheme).frame(height:1).accessibilityHidden(true) }
}

/// A text action inside a row. Underlined on hover, never a bare blue word.
struct InkLink:ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.font(.system(size:13,weight:.semibold)).foregroundStyle(.ink)
            .underline(hover && enabled).frame(minHeight:24).contentShape(Rectangle())
            .opacity(enabled ? configuration.isPressed ? 0.6:1:0.42).onHover { hover = $0 }
    }
}
extension ButtonStyle where Self == InkLink { static var ink:InkLink { InkLink() } }

/// A whole row or slab that answers the pointer with a flat step in color.
struct PaperPress<S:InsettableShape>:ButtonStyle {
    let shape:S
    var lift = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false
    func makeBody(configuration:Configuration) -> some View {
        configuration.label
            .overlay(shape.fill(.primary.opacity(configuration.isPressed ? 0.09:hover && enabled ? 0.045:0)).allowsHitTesting(false))
            .contentShape(shape)
            .offset(y:lift && hover && enabled && !reduced ? -4:0)
            .animation(reduced ? nil:Ink.glide,value:hover).animation(reduced ? nil:Ink.quick,value:configuration.isPressed)
            .opacity(enabled ? 1:0.5).onHover { hover = $0 }
    }
}

extension View {
    /// Native menus keep their behavior and sit on the same cut paper as buttons.
    func paperMenu() -> some View { modifier(PaperMenu()) }
    /// Text fields on a well with a visible edge.
    func paperField() -> some View { modifier(PaperField()) }
}
private struct PaperMenu:ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    func body(content:Content) -> some View {
        content.buttonStyle(.borderless).tint(.primary).font(.system(size:13,weight:.medium))
            .padding(.leading,8).padding(.trailing,13).frame(minHeight:28)
            .background(Ink.raised(scheme),in:Cut(radius:8)).opacity(enabled ? 1:0.5)
    }
}
private struct PaperField:ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focused:Bool
    func body(content:Content) -> some View {
        content.textFieldStyle(.plain).font(.system(size:13)).focused($focused)
            .padding(.horizontal,10).frame(minHeight:30)
            .background(Ink.canvas(scheme),in:RoundedRectangle(cornerRadius:7,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:7,style:.continuous)
                .strokeBorder(focused ? Ink.accent(scheme):Color.primary.opacity(0.28),lineWidth:focused ? 2:1))
    }
}

/// A titled band of rows: the name in the margin, the choices beside it.
struct PaperSection<Content:View>:View {
    let title:String
    var note = ""
    @ViewBuilder var content:() -> Content
    var body:some View {
            HStack(alignment:.top,spacing:26) {
                VStack(alignment:.leading,spacing:5) {
                    Text(title).font(Ink.title(15)).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
                    if !note.isEmpty { Text(note).font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true) }
                }.frame(width:132,alignment:.leading).padding(.top,3)
                VStack(alignment:.leading,spacing:15,content:content).frame(maxWidth:.infinity,alignment:.leading)
            }.padding(.horizontal,22).padding(.vertical,20).background(FlowSurface())
    }
}

/// Opens in place. The whole title row is the target.
struct PaperDisclosure:DisclosureGroupStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration) -> some View {
        VStack(alignment:.leading,spacing:0) {
            Button { withAnimation(reduced ? nil:Ink.glide) { configuration.isExpanded.toggle() } } label: {
                HStack(spacing:12) {
                    configuration.label.frame(maxWidth:.infinity,alignment:.leading)
                    Image(systemName:"chevron.down").font(.system(size:11,weight:.bold)).foregroundStyle(.soft)
                        .rotationEffect(.degrees(configuration.isExpanded ? 180:0)).accessibilityHidden(true)
                }.frame(minHeight:30).contentShape(Rectangle())
            }.buttonStyle(PaperPress(shape:RoundedRectangle(cornerRadius:6)))
                .accessibilityValue(configuration.isExpanded ? "Expanded":"Collapsed")
            if configuration.isExpanded { configuration.content }
        }
    }
}

/// A switch at the end of its row.
struct PaperSwitch:View {
    let title:String
    @Binding var value:Bool
    var body:some View {
        HStack(spacing:14) {
            Text(title).fixedSize(horizontal:false,vertical:true).accessibilityHidden(true)
            Spacer(minLength:0)
            Toggle(isOn:$value) { EmptyView() }.toggleStyle(CutToggle()).accessibilityLabel(title)
        }
    }
}

/// A row of ribbon pieces. Filled ones take the next color of the mark.
struct RibbonPieces:View {
    let filled:Int
    let count:Int
    var onFold = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    static let colors = [Ink.fold,Ink.indigo,Ink.action,Ink.blue,Ink.azure,Ink.cyan]
    /// Spread a short ribbon over the whole mark, from its fold to its tip.
    static func color(_ index:Int,of count:Int) -> Color {
        count < 2 ? Ink.action:colors[min(5,max(0,index*5/(count-1)))]
    }
    var body:some View {
        ZStack {
            // Longest first, so every piece ends in its own cut.
            ForEach((0..<max(0,count)).reversed(),id:\.self) { index in
                let share = Double(index+1)/Double(count)
                let from = index == 0 ? 0:Double(index)/Double(count)-(index < filled ? 0.008:-0.006)
                RibbonBar(value:share,from:from).fill(index < filled ? (index == 0 && (onFold || scheme == .dark) ? Ink.indigo:Self.color(index,of:count)):onFold ? Ink.foldLight:Ink.raised(scheme))
            }
        }.animation(reduced ? nil:Ink.glide,value:filled).accessibilityHidden(true)
    }
}

extension Trigger {
    /// Where on the pad this gesture begins, for small drawings.
    fileprivate func mark(in r:CGRect) -> Path {
        let t = max(3,r.height*0.2)
        switch self {
        case .right: return Path(CGRect(x:r.maxX-t,y:r.minY,width:t,height:r.height))
        case .left: return Path(CGRect(x:r.minX,y:r.minY,width:t,height:r.height))
        case .top: return Path(CGRect(x:r.minX,y:r.minY,width:r.width,height:t))
        case .bottom: return Path(CGRect(x:r.minX,y:r.maxY-t,width:r.width,height:t))
        case .corner, .topLeft, .bottomLeft, .bottomRight: return Path { p in
            let x = onRight ? r.maxX:r.minX, y = onTop ? r.minY:r.maxY
            p.move(to:CGPoint(x:x+(onRight ? -1:1)*t*2.6,y:y)); p.addLine(to:CGPoint(x:x,y:y)); p.addLine(to:CGPoint(x:x,y:y+(onTop ? 1:-1)*t*2.6)); p.closeSubpath()
        }
        case .media, .topMiddle, .leftMiddle, .rightMiddle, .center: return Path { p in
            let y = self == .media ? r.maxY-t*1.9:self == .topMiddle ? r.minY+t*0.75:r.midY-t*0.55
            let mid = self == .leftMiddle ? r.minX+t*2.2:self == .rightMiddle ? r.maxX-t*2.2:r.midX
            for x in [mid-t*1.5,mid+t*0.5] { p.addEllipse(in:CGRect(x:x,y:y,width:t*1.15,height:t*1.15)) }
        }
        case .shortcut: return Path { p in
            for x in [0.2,0.44,0.68] { p.addRect(CGRect(x:r.minX+r.width*x,y:r.midY-t*0.5,width:t,height:t)) }
        }
        }
    }
}

/// A tiny trackpad with one lit edge. Brightness and keyboard light are warm.
struct EdgeGlyph:View {
    let edge:Trigger
    let action:Action
    var width:CGFloat = 25
    /// On a raised selection the pad itself turns to card color.
    var raised = false
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let warm = action == .brightness || action == .keylight
        let lit:Color = action == .off ? Color.primary.opacity(0.3):warm ? Ink.amber:Ink.accent(scheme)
        Canvas { context,size in
            let pad = CGRect(origin:.zero,size:size), shape = Path(roundedRect:pad,cornerRadius:size.height*0.2)
            context.fill(shape,with:.color(raised ? Ink.card(scheme):Ink.raised(scheme)))
            context.drawLayer { layer in layer.clip(to:shape); layer.fill(edge.mark(in:pad),with:.color(lit)) }
        }.frame(width:width,height:(width*0.66).rounded()).accessibilityHidden(true)
    }
}

/// What the four edges do, in one line. Bold names are set for this app.
struct EdgeSummary:View {
    let profile:Profile
    let config:Config
    var body:some View {
        HStack(spacing:10) {
            ForEach(Studio.edges) { edge in
                let match = config.resolve(edge,app:profile.id)
                let own = profile.id == "*" || profile.bindings[edge] != nil
                // The keys or Shortcut say more than “Press keys” in a narrow column.
                let short = match.detail?.used(by:match.action)?.caption ?? match.title
                HStack(spacing:7) {
                    EdgeGlyph(edge:edge,action:match.action,width:21)
                    Text(short).font(.system(size:12,weight:own ? .semibold:.regular)).lineLimit(1).truncationMode(.tail)
                        .foregroundStyle(own && match.action != .off ? AnyShapeStyle(.primary):AnyShapeStyle(.soft))
                }.frame(maxWidth:.infinity,alignment:.leading)
                    .help(edge.rawValue + ": " + match.title + (own ? "":" · Inherited from Default"))
                    .accessibilityElement(children:.ignore).accessibilityLabel(edge.rawValue + ", " + match.title)
            }
        }
    }
}

/// The raised slip under a selected row, with a sliver of ribbon at its start.
struct PickedRow:View {
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        Cut(radius:10).fill(Ink.raised(scheme)).overlay(alignment:.leading) {
            Ink.action.frame(width:5)
        }.clipShape(Cut(radius:10))
    }
}

/// The two movements drawn in cut paper: a straight strip along the edge, or
/// one that comes in and folds.
struct StylePath:View {
    let easy:Bool
    let selected:Bool
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        Canvas { context,size in
            let w = size.width, h = size.height, t = h*(easy ? 0.26:0.2), x = w*0.98, pad = CGRect(origin:.zero,size:size)
            let shape = Path(roundedRect:pad,cornerRadius:h*0.15)
            context.fill(shape,with:.color(selected ? Ink.fold:Ink.raised(scheme)))
            func piece(_ points:[(Double,Double)],_ color:Color) {
                context.fill(Path { p in p.addLines(points.map { CGPoint(x:$0.0,y:$0.1) }); p.closeSubpath() },with:.color(color))
            }
            // The edge itself, where both begin.
            context.drawLayer { layer in
                layer.clip(to:shape)
                layer.fill(Path(CGRect(x:w-h*0.07,y:0,width:h*0.07,height:h)),with:.color(selected ? .white:Ink.accent(scheme)))
            }
            if easy {
                let l = x-t-h*0.1
                piece([(l,h*0.86),(l+t,h*0.86),(l+t,h*0.5),(l,h*0.5+t/2)],Ink.azure)
                piece([(l,h*0.5+t/2),(l+t,h*0.5),(l+t,h*0.12),(l,h*0.12+t*0.9)],Ink.cyan)
            } else {
                let l = w*0.5, low = h*0.62
                piece([(x-h*0.1,low),(x-h*0.1,low+t),(l,low+t),(l+t,low)],Ink.azure)
                piece([(l,low+t),(l+t,low),(l+t,h*0.12),(l,h*0.12+t*0.9)],Ink.cyan)
            }
        }.aspectRatio(1.5,contentMode:.fit).accessibilityHidden(true)
    }
}

/// The trackpad in practice drawings: one flat graphite sheet in both modes, so white paths always read.
enum PaperPad {
    static let fill = Color(rgb:0x1d2047)
}
