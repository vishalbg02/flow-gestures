import SwiftUI

/// Every control FLOW draws itself. All of them are flat and share one cut.

/// The ordinary button. Solid paper with a slanted end, darker as you press.
struct QuietButton:ButtonStyle {
    var small = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false
    func makeBody(configuration:Configuration) -> some View {
        let role:Color = configuration.role == .destructive ? (scheme == .dark ? Color(rgb:0xff9b85):Color(rgb:0xb3261e)):.primary
        configuration.label.font(.system(size:small ? 12:13,weight:.semibold)).foregroundStyle(role).lineLimit(1)
            .padding(.leading,small ? 10:13).padding(.trailing,small ? 14:18).frame(minHeight:small ? 26:32)
            .background(Ink.raised(scheme),in:Cut(radius:small ? 7:9))
            .overlay(Cut(radius:small ? 7:9).fill(.primary.opacity(configuration.isPressed ? 0.12:hover && enabled ? 0.06:0)))
            .overlay { if contrast == .increased { Cut(radius:small ? 7:9).strokeBorder(.primary.opacity(0.6)) } }
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduced ? 0.97:1)
            .animation(reduced ? nil:Ink.quick,value:configuration.isPressed).animation(reduced ? nil:Ink.quick,value:hover)
            .opacity(enabled ? 1:0.42).onHover { hover = $0 }
    }
}
extension ButtonStyle where Self == QuietButton {
    static var quiet:QuietButton { QuietButton() }
    static var quietSmall:QuietButton { QuietButton(small:true) }
}

/// A switch whose track and knob end in the mark's cut.
struct CutToggle:ToggleStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration) -> some View {
        HStack(spacing:10) {
            configuration.label
            Button { configuration.isOn.toggle() } label: {
                ZStack(alignment:configuration.isOn ? .trailing:.leading) {
                    Cut(radius:8).fill(configuration.isOn ? Ink.action:Ink.raised(scheme))
                        .overlay(Cut(radius:8).strokeBorder(configuration.isOn ? .clear:Color.primary.opacity(0.42),lineWidth:1.2))
                    Cut(radius:5).fill(configuration.isOn ? Color.white:Color.primary.opacity(0.62)).frame(width:20,height:16).padding(4)
                }.frame(width:46,height:24)
            }.buttonStyle(.plain)
        }.opacity(enabled ? 1:0.42).animation(reduced ? nil:Ink.glide,value:configuration.isOn)
            // VoiceOver and keyboards still get a real switch.
            .accessibilityRepresentation { Toggle(isOn:configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }
}

/// A row of choices. The solid piece slides to the one you pick.
struct CutTabs<Value:Hashable>:View {
    let label:String
    let options:[(value:Value,title:String)]
    @Binding var selection:Value
    var wide = false
    @Namespace private var space
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    init(_ label:String,_ options:[(value:Value,title:String)],selection:Binding<Value>,wide:Bool = false) {
        self.label = label; self.options = options; _selection = selection; self.wide = wide
    }
    var body:some View {
        HStack(spacing:2) {
            ForEach(options,id:\.value) { option in
                let on = option.value == selection
                Button { withAnimation(reduced ? nil:Ink.glide) { selection = option.value } } label: {
                    Text(option.title).font(.system(size:13,weight:on ? .bold:.medium)).lineLimit(1).minimumScaleFactor(wide ? 0.85:1)
                        .foregroundStyle(on ? Color.white:.primary)
                        .padding(.leading,12).padding(.trailing,16).frame(minHeight:28).frame(maxWidth:wide ? .infinity:nil)
                        .background { if on { Cut(radius:7).fill(Ink.action).matchedGeometryEffect(id:"on",in:space) } }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(3).background(Ink.raised(scheme),in:Cut(radius:10)).opacity(enabled ? 1:0.42)
            .accessibilityRepresentation {
                Picker(label,selection:$selection) { ForEach(options,id:\.value) { Text($0.title).tag($0.value) } }.pickerStyle(.radioGroup)
            }
    }
}

/// The mark in flat pieces, from the paths in Design/Brand/FLOW.svg. Used at
/// every size inside the app. The app icon keeps the original artwork.
struct FlowMark:View {
    var mono:Color?
    /// Lighter pieces for the indigo fold, which would hide the darkest ones.
    var onFold = false
    private static let crest = "M125 580L165 426C222 191 407 135 626 151C758 159 844 150 998 85L928 226C917 249 861 277 829 289C713 338 641 302 510 321C300 351 171 429 125 580Z"
    private static let back = "M55 850L167 423Q288 286 544 316C420 332 356 394 320 484Q251 520 147 849Z"
    private static let tail = "M65 895C125 774 187 602 320 484C510 327 620 447 842 358L781 482C766 506 677 550 584 544C431 536 342 589 302 695L264 820C248 875 204 913 143 913H108Q78 913 65 895Z"
    /// Only the absolute commands these three paths use.
    static func outline(_ text:String,scale:Double,x:Double,y:Double) -> Path {
        var path = Path(), command:Character = "M", numbers = [Double](), word = "", last = CGPoint.zero
        func point(_ i:Int) -> CGPoint { CGPoint(x:x+numbers[i]*scale,y:y+numbers[i+1]*scale) }
        func number() { if let value = Double(word) { numbers.append(value) }; word = "" }
        func finish() {
            number()
            switch (command,numbers.count) {
            case ("M",2): last = point(0); path.move(to:last)
            case ("L",2): last = point(0); path.addLine(to:last)
            case ("H",1): last.x = x+numbers[0]*scale; path.addLine(to:last)
            case ("Q",4): last = point(2); path.addQuadCurve(to:last,control:point(0))
            case ("C",6): last = point(4); path.addCurve(to:last,control1:point(0),control2:point(2))
            case ("Z",_): path.closeSubpath()
            default: break
            }
            numbers = []
        }
        for (i,letter) in text.enumerated() {
            if letter.isLetter { if i > 0 { finish() }; command = letter }
            else if letter == " " { number() } else { word.append(letter) }
        }
        finish()
        return path
    }
    var body:some View {
        Canvas { context,size in
            // The artwork spans 44...998 by 85...913.
            let scale = min(size.width/954,size.height/828)
            let x = (size.width-954*scale)/2-44*scale, y = (size.height-828*scale)/2-85*scale
            func shape(_ text:String) -> Path { Self.outline(text,scale:scale,x:x,y:y) }
            if let mono {
                for text in [Self.back,Self.tail,Self.crest] { context.fill(shape(text),with:.color(mono)) }
                return
            }
            // Everything right of a slanted cut at this artwork position.
            func beyond(_ at:Double) -> Path {
                Path { path in
                    path.move(to:CGPoint(x:x+(at+90)*scale,y:y)); path.addLine(to:CGPoint(x:x+1100*scale,y:y))
                    path.addLine(to:CGPoint(x:x+1100*scale,y:y+1000*scale)); path.addLine(to:CGPoint(x:x+(at-410)*scale,y:y+1000*scale))
                    path.closeSubpath()
                }
            }
            // One clip for the whole shape. Stacked copies would leave a dark rim.
            func pieces(_ text:String,_ colors:[Color],_ cuts:[Double]) {
                context.drawLayer { layer in
                    layer.clip(to:shape(text))
                    layer.fill(Path(CGRect(origin:.zero,size:size)),with:.color(colors[0]))
                    for (cut,color) in zip(cuts,colors.dropFirst()) { layer.fill(beyond(cut),with:.color(color)) }
                }
            }
            if onFold {
                context.fill(shape(Self.back),with:.color(Ink.blue))
                pieces(Self.tail,[Ink.azure,Ink.cyan],[606])
                context.fill(shape(Self.crest),with:.color(.white))
                return
            }
            context.fill(shape(Self.back),with:.color(Ink.fold))
            pieces(Self.tail,[Ink.indigo,Ink.azure,Ink.cyan],[606,800])
            pieces(Self.crest,[Ink.blue,Ink.azure,Ink.cyan],[640,890])
        }.accessibilityHidden(true)
    }
}
