import SwiftUI

/// A large piece whose sides lean like the ribbon. Two blocks side by side
/// share one slanted seam.
struct Block:InsettableShape {
    static let gap:CGFloat = 10
    /// Widest lean, so a tall block does not lose its corners.
    static let limit:CGFloat = 44
    static func lean(_ height:CGFloat) -> CGFloat { min(limit,height*Ink.slant*0.55) }
    var leading = false
    var trailing = false
    var radius:CGFloat = 18
    var inset:CGFloat = 0
    func inset(by amount:CGFloat) -> Self { var next = self; next.inset += amount; return next }
    func path(in frame:CGRect) -> Path {
        let rect = frame.insetBy(dx:inset,dy:inset)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let lean = min(Self.lean(rect.height),rect.width*0.3), r = min(radius,rect.height/2)
        let left = leading ? lean:0, right = trailing ? lean:0
        let a = CGPoint(x:rect.minX+left,y:rect.minY), b = CGPoint(x:rect.maxX,y:rect.minY)
        let c = CGPoint(x:rect.maxX-right,y:rect.maxY), d = CGPoint(x:rect.minX,y:rect.maxY)
        return Path { path in
            path.move(to:CGPoint(x:a.x+r,y:a.y))
            path.addArc(tangent1End:b,tangent2End:c,radius:min(4,r))
            path.addArc(tangent1End:c,tangent2End:d,radius:trailing ? min(8,r):r)
            path.addArc(tangent1End:d,tangent2End:a,radius:leading ? min(4,r):r)
            path.addArc(tangent1End:a,tangent2End:b,radius:leading ? min(8,r):r)
            path.closeSubpath()
        }
    }
}

/// Two blocks of one height that fit together along the seam.
struct Seam<Left:View,Right:View>:View {
    let height:CGFloat
    /// The left block's share of the width.
    var share = 0.5
    @ViewBuilder let left:Left
    @ViewBuilder let right:Right
    var body:some View {
        GeometryReader { geo in
            let lean = Block.lean(height), room = geo.size.width+lean-Block.gap
            HStack(spacing:Block.gap-lean) {
                left.frame(width:max(0,room*share),height:height)
                right.frame(width:max(0,room*(1-share)),height:height)
            }
        }.frame(height:height)
    }
}

/// Where a level's cut can travel. It starts and ends on the block's own sides.
struct SlantRun:Equatable {
    var leading = false
    var trailing = false
    /// The top and bottom ends of the cut for one level.
    func cut(_ value:Double,_ size:CGSize) -> (top:CGFloat,bottom:CGFloat) {
        let lean = Block.lean(size.height), (from,to) = range(size)
        let top = from+min(1,max(0,value))*(to-from)
        return (top,top-lean)
    }
    private func range(_ size:CGSize) -> (CGFloat,CGFloat) {
        let lean = Block.lean(size.height)
        return (leading ? lean:0,trailing ? size.width:size.width+lean)
    }
    /// The level under a pointer. The cut meets the pointer at half height.
    func value(at x:CGFloat,_ size:CGSize) -> Double {
        let (from,to) = range(size)
        return to > from ? Double((x+Block.lean(size.height)/2-from)/(to-from)):0
    }
}

/// Everything on one side of the cut.
struct SlantFill:Shape {
    var value:Double
    var run = SlantRun()
    var rest = false
    var animatableData:Double {
        get { value }
        set { value = newValue }
    }
    func path(in rect:CGRect) -> Path {
        let end = run.cut(value,rect.size), side = rest ? rect.maxX+Block.limit:rect.minX-Block.limit
        guard rest || value > 0 else { return Path() }
        return Path { path in
            path.move(to:CGPoint(x:side,y:rect.minY)); path.addLine(to:CGPoint(x:rect.minX+end.top,y:rect.minY))
            path.addLine(to:CGPoint(x:rect.minX+end.bottom,y:rect.maxY)); path.addLine(to:CGPoint(x:side,y:rect.maxY))
            path.closeSubpath()
        }
    }
}

/// One color between two cuts. Nothing lies beneath it, so no other color shows
/// along its edge.
private struct SlantBand:Shape {
    var value:Double
    let from:Double
    let to:Double
    var run:SlantRun
    var animatableData:Double {
        get { value }
        set { value = newValue }
    }
    func path(in rect:CGRect) -> Path {
        guard value > from else { return Path() }
        // Tuck a point under the piece before it, which is drawn later.
        let a = run.cut(from,rect.size), b = run.cut(min(value,to),rect.size), under:CGFloat = from > 0 ? 1:Block.limit
        return Path { path in
            path.move(to:CGPoint(x:a.top-under,y:0)); path.addLine(to:CGPoint(x:b.top,y:0))
            path.addLine(to:CGPoint(x:b.bottom,y:rect.maxY)); path.addLine(to:CGPoint(x:a.bottom-under,y:rect.maxY))
            path.closeSubpath()
        }
    }
}

private struct SlantTip:Shape {
    var value:Double
    var wide:CGFloat
    var run:SlantRun
    var animatableData:AnimatablePair<Double,CGFloat> {
        get { AnimatablePair(value,wide) }
        set { value = newValue.first; wide = newValue.second }
    }
    func path(in rect:CGRect) -> Path {
        let end = run.cut(value,rect.size)
        return Path { path in
            path.move(to:CGPoint(x:end.top-wide,y:0)); path.addLine(to:CGPoint(x:end.top,y:0))
            path.addLine(to:CGPoint(x:end.bottom,y:rect.maxY)); path.addLine(to:CGPoint(x:end.bottom-wide,y:rect.maxY))
            path.closeSubpath()
        }
    }
}

/// Text colors on the filled side. The first blue pieces are dark and the last
/// are light, so each end of a level needs its own.
struct LevelTone {
    let start:Color
    let end:Color
    static let page = LevelTone(start:.primary,end:.primary)
    static let ink = Color(rgb:0x0c0d2b)
}

/// The whole block is the level. Symbols are drawn as text, because a masked
/// image can lose its color. The ribbon's pieces fill it from the left,
/// and words change color exactly where the cut crosses them.
struct LevelBlock<Content:View>:View {
    var value:Double
    var warm = false
    var muted = false
    /// Not applied yet: a plain slip behind a colored tip.
    var waiting = false
    var still = false
    var grip:CGFloat = 0
    var back:Color?
    var shape = Block()
    @ViewBuilder let content:(LevelTone) -> Content
    @Environment(\.colorScheme) private var scheme

    var body:some View {
        let colors = warm ? Ink.blaze:Ink.ribbon, run = SlantRun(leading:shape.leading,trailing:shape.trailing)
        let tone = waiting ? LevelTone.page:muted ? LevelTone(start:.white,end:.white):LevelTone(start:warm ? LevelTone.ink:.white,end:LevelTone.ink)
        ZStack {
            back ?? Ink.card(scheme)
            Group {
                // A level that is not applied yet is a plain slip with a colored tip.
                if waiting { SlantFill(value:value,run:run).fill(Ink.raised(scheme)) }
                else if muted { SlantFill(value:value,run:run).fill(Color(rgb:0x565c8c)) }
                else {
                    ForEach(Array(colors.enumerated()).reversed(),id:\.offset) { index,color in
                        SlantBand(value:value,from:Double(index)/Double(colors.count),to:Double(index+1)/Double(colors.count),run:run).fill(color)
                    }
                }
            }
            if grip > 0 || waiting {
                SlantTip(value:value,wide:waiting ? 5:grip,run:run).fill(waiting ? (warm ? (scheme == .dark ? Ink.amber:Ink.ember):Ink.accent(scheme)):Color.primary)
            }
            content(.page).mask { SlantFill(value:value,run:run,rest:true) }
            content(tone).mask { SlantFill(value:value,run:run) }
        }
        .clipShape(shape)
        .animation(still ? nil:Ink.level,value:value)
        .animation(still ? nil:Ink.quick,value:grip)
        .animation(still ? nil:Ink.quick,value:muted)
    }
}

/// A level you drag anywhere on its block. Large in Controls, one line in the menu.
struct LevelTile:View {
    let title:String
    var detail = ""
    let symbol:String
    let label:String
    @Binding var value:Double
    var range:ClosedRange<Double> = 0...1
    let percent:Int
    var valueText:String?
    var warm = false
    var muted = false
    var waiting = false
    var still = false
    var compact = false
    var back:Color?
    var shape = Block()
    let onEditingChanged:(Bool) -> Void
    let onCancel:() -> Void

    var body:some View {
        FlowSlider(label:label,value:$value,range:range,warm:warm,valueText:valueText,onEditingChanged:onEditingChanged,onCancel:onCancel,
                   run:SlantRun(leading:shape.leading,trailing:shape.trailing),fades:!muted) { share,active in
            AnyView(LevelBlock(value:share,warm:warm,muted:muted,waiting:waiting,still:still,grip:active ? 7:4,back:back,shape:shape) { tone in
                if compact { line(tone) } else { board(tone) }
            })
        }
    }

    private func line(_ tone:LevelTone) -> some View {
        HStack(spacing:10) {
            Text(Image(systemName:symbol)).font(.system(size:15,weight:.bold)).fixedSize().frame(width:22)
            Text(title).font(.system(size:13,weight:.bold)).lineLimit(1)
            Spacer(minLength:4)
            number(22).foregroundStyle(tone.end)
        }.foregroundStyle(tone.start).padding(.leading,14).padding(.trailing,24).frame(maxHeight:.infinity)
    }

    private func board(_ tone:LevelTone) -> some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:8) {
                Text(Image(systemName:symbol)).font(.system(size:16,weight:.bold)).fixedSize().frame(width:22,alignment:.leading)
                Text(title).font(.system(size:15,weight:.bold)).lineLimit(1)
            }
            Spacer(minLength:0)
            number(50)
            if !detail.isEmpty { Text(detail).font(.system(size:13,weight:.semibold)).lineLimit(1).truncationMode(.tail) }
        }.foregroundStyle(tone.start)
            .padding(.leading,shape.leading ? Block.limit+10:22).padding(.vertical,18).padding(.trailing,56)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
    }

    private func number(_ size:CGFloat) -> some View {
        HStack(alignment:.firstTextBaseline,spacing:size*0.03) {
            Text("\(percent)").font(Ink.title(size).monospacedDigit())
                .contentTransition(still ? .identity:.numericText(value:Double(percent)))
            Text("%").font(Ink.title(size*0.45))
        }.lineLimit(1).fixedSize().animation(still ? nil:Ink.quick,value:percent)
    }
}
