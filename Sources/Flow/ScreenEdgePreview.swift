import SwiftUI
import FlowCore

/// Draw every screen in its real position, flipping AppKit's Y axis once.
/// The same cutouts for adjoining displays and the Dock feed both this view and the detector.
struct ScreenEdgePreview:View {
    typealias Dwell = ScreenEdgeDwell
    let displays:[Dwell.Display]
    let settings:Dwell.Settings

    var body:some View {
        let sides = Dwell.availableSides(in:displays,settings:settings)
        let label = sides.count == 2 ? "Both edges" :
            sides.contains(.left) ? "Left edge" : sides.contains(.right) ? "Right edge" : "No open edge"
        VStack(spacing:8) {
            Canvas { context,size in
                let bounds = displays.reduce(CGRect.null) { $0.union($1.frame) }
                guard bounds.width > 0, bounds.height > 0, bounds.width.isFinite, bounds.height.isFinite else { return }
                let scale = min(size.width/bounds.width,size.height/bounds.height)
                let x = (size.width - bounds.width*scale)/2
                let y = (size.height - bounds.height*scale)/2
                for screen in displays {
                    let frame = screen.frame
                    let selected = settings.displayID == nil || settings.displayID == screen.id
                    let rect = CGRect(x:x+(frame.minX-bounds.minX)*scale,y:y+(bounds.maxY-frame.maxY)*scale,
                                      width:frame.width*scale,height:frame.height*scale)
                    let panel = Path(roundedRect:rect.insetBy(dx:1,dy:1),cornerRadius:5)
                    context.fill(panel,with:.color(.white.opacity(selected ? 0.13:0.045)))
                    context.stroke(panel,with:.color(.white.opacity(selected ? 0.46:0.19)),lineWidth:1)
                    guard selected, !sides.isEmpty else { continue }
                    for side in [Dwell.Side.left,.right] where sides.contains(side) {
                        let xpos = side == .left ? rect.minX+1:rect.maxX-1
                        for span in Dwell.spans(on:screen,side:side,displays:displays,settings:settings) {
                            let start = y+(bounds.maxY-span.upperBound)*scale
                            let end = y+(bounds.maxY-span.lowerBound)*scale
                            let bar = CGRect(x:xpos-2,y:start,width:4,height:max(1,end-start))
                            context.fill(Path(roundedRect:bar,cornerRadius:2),with:.color(Color(rgb:0x64eaff)))
                        }
                    }
                }
            }.padding(.horizontal,13).padding(.top,13)
            Text(label).font(.callout.weight(.medium))
                .foregroundStyle(sides.isEmpty ? Color.orange:Color(rgb:0xa0ecff)).padding(.bottom,10)
        }.frame(height:117)
            .background(LinearGradient(colors:[Color(rgb:0x0a1b3b),Color(rgb:0x10466e)],startPoint:.topLeading,endPoint:.bottomTrailing),
                        in:RoundedRectangle(cornerRadius:14,style:.continuous))
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("Available screen edges").accessibilityValue(label)
    }
}

struct ScreenEdgeMeasurement:View {
    let title:String
    let range:ClosedRange<Int>
    let step:Int
    let unit:String
    @Binding var value:Int
    @State private var draft:String?
    @FocusState private var typing:Bool

    static func accepted(_ text:String,range:ClosedRange<Int>,step:Int) -> Int? {
        guard step > 0, let n = Int(text), range.contains(n), n.isMultiple(of:step) else { return nil }
        return n
    }

    private func finishEditing() {
        if let draft, let n = Self.accepted(draft,range:range,step:step) { value = n }
        draft = nil
    }

    var body:some View {
        let invalid = draft.map { Self.accepted($0,range:range,step:step) == nil } ?? false
        VStack(alignment:.leading,spacing:3) {
            HStack(spacing:8) {
                Text(title).frame(width:81,alignment:.leading)
                Slider(value:Binding(get:{ Double(value) },set:{
                    draft = nil
                    value = Int($0.rounded())
                }),in:Double(range.lowerBound)...Double(max(range.upperBound,range.lowerBound+step)),step:Double(step)) {
                    Text(title)
                }.disabled(range.lowerBound == range.upperBound).labelsHidden().accessibilityLabel(title).accessibilityValue("\(value) \(unit)")
                TextField(title,text:Binding(get:{ draft ?? String(value) },set:{ text in
                    draft = text
                })).monospacedDigit().multilineTextAlignment(.trailing).frame(width:55)
                    .focused($typing).onSubmit { if !invalid { finishEditing(); typing = false } }
                    .onChange(of:typing) { _,active in if !active { finishEditing() } }
                    .onChange(of:value) { _,_ in draft = nil }
                    .accessibilityLabel("\(title) in \(unit)")
                Text(unit).foregroundStyle(.secondary).frame(width:20,alignment:.leading)
            }
            if invalid {
                Text("Use \(range.lowerBound)–\(range.upperBound) \(unit) in steps of \(step). The current value is \(value) \(unit).")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
}
