import SwiftUI

/// The handle of a level: a slanted bar lying on the ribbon's own cut. It uses
/// RibbonBar's geometry, so both move as one piece.
private struct RibbonGrip:Shape {
    var value:Double
    var swell = 0.16
    var animatableData:Double {
        get { value }
        set { value = newValue }
    }
    func path(in rect:CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let rise = rect.height*swell, thick = rect.height-2*rise
        let cut = min(thick*0.46,rect.width*0.2)
        let tip = rect.minX+max(cut*1.2,rect.width*min(1,max(0,value)))
        let top = rect.minY+rise-rise*sin(((tip-rect.minX)/rect.width-0.12)*2 * .pi)*0.9
        // Run a little past both sides of the ribbon along the same slope.
        let over = 4.5, lean = cut/thick*over
        var line = Path()
        line.move(to:CGPoint(x:tip+lean,y:top-over))
        line.addLine(to:CGPoint(x:tip-cut-lean,y:top+thick+over))
        return line
    }
}

/// A level you can drag. Pointer drags report `editing` like a native slider.
/// Keyboard and VoiceOver changes only set the value.
struct FlowSlider:View {
    let label:String
    @Binding var value:Double
    var range:ClosedRange<Double> = 0...1
    /// Pointer values snap to this, and arrow keys move by it. Without one, arrows move 1/16.
    var step:Double?
    var warm = false
    /// What VoiceOver reads for the current value.
    var valueText:String?
    var onEditingChanged:(Bool) -> Void = { _ in }
    /// The drag was interrupted, not finished. Without this, editing just ends.
    var onCancel:(() -> Void)?
    /// Draws a whole block instead of the ribbon and fills the space it is given.
    var run = SlantRun()
    /// A muted block already looks quiet, so it does not dim as well.
    var fades = true
    var face:((_ share:Double,_ active:Bool) -> AnyView)?

    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduced
    @FocusState private var focused:Bool
    @GestureState private var touching = false
    @State private var editing = false
    /// Distance from the pointer to the tip, so grabbing the handle never jumps.
    @State private var grab:CGFloat?
    @State private var hover = false

    private var span:Double { range.upperBound-range.lowerBound }
    private var share:Double { span > 0 && value.isFinite ? min(1,max(0,(value-range.lowerBound)/span)):0 }

    /// Clamp and snap one proposed value.
    static func fit(_ value:Double,in range:ClosedRange<Double>,step:Double?) -> Double {
        guard value.isFinite else { return range.lowerBound }
        let clamped = min(range.upperBound,max(range.lowerBound,value))
        guard let step, step > 0 else { return clamped }
        return min(range.upperBound,range.lowerBound+((clamped-range.lowerBound)/step).rounded()*step)
    }

    var body:some View {
        let mirrored = direction == .rightToLeft
        let ink = Color(rgb:scheme == .dark ? 0xffffff:0x0c0d2b)
        let paper = Ink.card(scheme)
        GeometryReader { geo in
            Group {
                if let face { face(share,editing || hover) } else {
                    ZStack {
                        RibbonLevel(value:share,warm:warm,still:reduced)
                        RibbonGrip(value:share).stroke(paper,style:StrokeStyle(lineWidth:editing ? 13:11,lineCap:.butt))
                        RibbonGrip(value:share).stroke(ink,style:StrokeStyle(lineWidth:editing ? 7:hover ? 6:5,lineCap:.butt))
                    }
                    .animation(reduced ? nil:Ink.level,value:share)
                    .animation(reduced ? nil:Ink.quick,value:hover).animation(reduced ? nil:Ink.quick,value:editing)
                    .frame(height:24).frame(maxHeight:.infinity)
                    .scaleEffect(x:mirrored ? -1:1)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0)
                .updating($touching) { _,state,_ in state = true }
                .onChanged {
                    // A block reads the same way in every language, because it holds words.
                    if face != nil { drag(run.value(at:$0.location.x,geo.size)*geo.size.width,width:geo.size.width) }
                    else { drag(mirrored ? geo.size.width-$0.location.x:$0.location.x,width:geo.size.width) }
                }
                .onEnded { _ in finish() })
        }
        // Coordinates stay left to right here. Mirroring is explicit above.
        .environment(\.layoutDirection,.leftToRight)
        // Keep following a press while disabled. Otherwise turning the slider back on
        // under a held button would start a second edit. `drag` checks `enabled`.
        .environment(\.isEnabled,true)
        .frame(minWidth:80,idealHeight:36,maxHeight:face == nil ? 36:.infinity)
        .overlay { if focused { RoundedRectangle(cornerRadius:6).strokeBorder(Ink.accent(scheme),lineWidth:2).padding(.horizontal,face == nil ? -6:-3).padding(.vertical,face == nil ? 0:-3) } }
        .opacity(enabled || !fades ? 1:0.42)
        .onHover { hover = $0 && enabled }
        // Like a native slider: takes the keyboard only with Keyboard navigation on.
        .focusable(enabled,interactions:.activate).focused($focused).focusEffectDisabled()
        .onKeyPress(phases:[.down,.repeat]) { press in
            guard enabled, !editing, press.modifiers.isDisjoint(with:[.command,.control,.option]) else { return .ignored }
            let move = step ?? span/16
            switch press.key {
            case .rightArrow: nudge(mirrored && face == nil ? -move:move)
            case .leftArrow: nudge(mirrored && face == nil ? move:-move)
            case .upArrow: nudge(move)
            case .downArrow: nudge(-move)
            case .home: value = range.lowerBound
            case .end: value = range.upperBound
            default: return .ignored
            }
            return .handled
        }
        // The gesture state also clears when the system takes a drag away.
        .onChange(of:touching) { _,down in if !down { interrupt(); grab = nil } }
        .onChange(of:enabled) { _,on in if !on { interrupt(); hover = false } }
        .onDisappear { interrupt() }
        .accessibilityRepresentation {
            Slider(value:$value,in:range) { Text(label) }
                .accessibilityLabel(label)
                .accessibilityValue(valueText ?? LevelReadout.percent(share))
        }
    }

    private func drag(_ x:CGFloat,width:CGFloat) {
        guard enabled, width > 0, x.isFinite else { return }
        if grab == nil {
            let tip = width*share
            grab = abs(x-tip) <= 16 ? tip-x:0
            editing = true
            onEditingChanged(true)
        }
        // An interrupted drag stays dead until the finger lifts.
        guard editing else { return }
        let next = Self.fit(range.lowerBound+Double((x+(grab ?? 0))/width)*span,in:range,step:step)
        if next != value { value = next }
    }

    private func finish() {
        guard editing else { return }
        editing = false
        onEditingChanged(false)
    }

    private func interrupt() {
        guard editing else { return }
        editing = false
        if let onCancel { onCancel() } else { onEditingChanged(false) }
    }

    private func nudge(_ change:Double) {
        let next = Self.fit(value+change,in:range,step:step)
        if next != value { value = next }
    }
}
