import SwiftUI

/// The mark in the menu bar. Template artwork, so macOS colors it for the bar
/// behind it. The three states differ in shape and never rely on color.
enum MenuMark: CaseIterable {
    /// The mark alone, the mark cut out of a solid slab, the mark beside two bars.
    case off, on, paused

    init(live: Bool, paused: Bool) { self = paused ? .paused:live ? .on:.off }
    var label: String {
        switch self {
        case .off: "FLOW, gestures off"
        case .on: "FLOW, gestures on"
        case .paused: "FLOW paused"
        }
    }
    var width: CGFloat { self == .off ? 20:self == .on ? 26:25 }

    @MainActor private static var made = [MenuMark:NSImage]()
    /// Drawn once per state, with its own pixels for standard and Retina displays.
    @MainActor var image: NSImage {
        if let image = Self.made[self] { return image }
        let size = NSSize(width:width,height:18), image = NSImage(size:size)
        for scale in [1.0,2.0] {
            let renderer = ImageRenderer(content:MenuMarkArt(state:self).frame(width:size.width,height:size.height))
            renderer.scale = scale
            guard let pixels = renderer.cgImage else { continue }
            let rep = NSBitmapImageRep(cgImage:pixels)
            rep.size = size
            image.addRepresentation(rep)
        }
        image.isTemplate = true
        Self.made[self] = image
        return image
    }
}

private struct MenuMarkArt: View {
    let state: MenuMark
    var body: some View {
        switch state {
        case .off: FlowMark(mono:.black).frame(width:18,height:15.6)
        case .on:
            Cut(radius:4.5).fill(.black).overlay(alignment:.leading) {
                FlowMark(mono:.black).frame(width:15,height:13).padding(.leading,4.5).blendMode(.destinationOut)
            }.compositingGroup().frame(height:17)
        case .paused:
            HStack(spacing:0) {
                FlowMark(mono:.black).frame(width:16,height:13.9)
                HStack(spacing:1) { bar; bar }
            }
        }
    }
    private var bar: some View {
        Path { path in
            path.move(to:CGPoint(x:2,y:0)); path.addLine(to:CGPoint(x:4,y:0))
            path.addLine(to:CGPoint(x:2,y:8)); path.addLine(to:CGPoint(x:0,y:8)); path.closeSubpath()
        }.fill(.black).frame(width:4,height:8)
    }
}
