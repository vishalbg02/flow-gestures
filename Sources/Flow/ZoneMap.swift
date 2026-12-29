import FlowCore
import SwiftUI

struct ZoneMap: View {
    let config: Config
    let app: String

    private let side = Ink.azure
    private let horizontal = Ink.indigo
    private let tap = Ink.cyan
    private let inactive = Color(rgb:0x474d7e)

    var body: some View {
        let zones = PhysicalZones(config,app:app)
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:18) {
                pad(zones)
                VStack(alignment:.leading,spacing:5) {
                    HStack {
                        Text("Start zones").font(.headline)
                        Text("Shared layout").foregroundStyle(Ink.soft)
                    }
                    key(side,"Left · \(zones.action(.left).rawValue)    Right · \(zones.action(.right).rawValue)")
                    key(horizontal,"Top · \(zones.action(.top).rawValue)    Bottom · \(zones.action(.bottom).rawValue)")
                    key(tap,"Double taps · " + taps(zones))
                    key(inactive,"No assigned start")
                    Text(config.excludeCorners == true
                         ? "Slides can’t start in the corners."
                         : "In a corner, the nearest edge wins.")
                        .foregroundStyle(Ink.soft)
                }
                .font(.callout)
                .fixedSize(horizontal:false,vertical:true)
            }
            if config.profiles.first(where:{ $0.id == app })?.excluded == true {
                warning("This profile is excluded. Editing the layout affects all profiles.")
            } else {
                if zones.action(.bottom) != .off, zones.mode(.bottom).centerTurn {
                    Text("Center turns start in the middle third of the bottom 6%.")
                }
                if Studio.edges.contains(where:{ zones.action($0) != .off && zones.mode($0).isEasy }) {
                    Text("Easy slides start in the outer 7 mm of an edge.")
                }
                if zones.action(.media) != .off {
                    let mode = zones.mode(.media)
                    let key = mode.key.map { "\($0.rawValue) + " } ?? ""
                    Text("\(key)Double tap anywhere in the bottom zone · \(zones.action(.media).rawValue)")
                        .foregroundStyle(Ink.soft)
                }
                if config.start < config.end {
                    if zones.action(.right) != .off, zones.sideLimits(.right) == nil, config.excludeCorners != true {
                        warning("Top right covers the entire right zone. Set the start below \(percent(1-config.width)).")
                    } else if config.excludeCorners == true && min(1-config.width,config.end) <= max(config.width,config.start) {
                        warning("Corners cover the side zones. Extend the segment or include corners.")
                    } else if let hint = reachHint(zones) {
                        Label(hint,systemImage:"arrow.up.and.down")
                    }
                }
            }
        }
        .font(.callout)
        .fixedSize(horizontal:false,vertical:true)
    }

    private func reachHint(_ zones: PhysicalZones) -> String? {
        guard config.end - config.start < 0.5,
              let edge = [Trigger.right,.left].first(where:{ zones.sideLimits($0) != nil }),
              let band = zones.twoWayLimits(edge) else { return nil }
        return "To slide either way, start between \(percent(band.lowerBound)) and \(percent(band.upperBound)) from the bottom. You can slide past the band."
    }

    private func warning(_ message: String) -> some View {
        Label { Text(message) } icon: { Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.primary) }
    }

    private func taps(_ zones: PhysicalZones) -> String {
        let used = Studio.allTaps.filter { zones.action($0) != .off }
        return used.isEmpty ? "None":used.map { "\(zones.action($0).shortName) \($0.place.lowercased())" }.joined(separator:", ")
    }
    private func key(_ color: Color, _ label: String) -> some View {
        HStack(spacing:7) {
            Cut(radius:2).fill(color).frame(width:14,height:10)
            Text(label).lineLimit(1).minimumScaleFactor(0.9)
        }
    }

    private func tint(_ start: PhysicalZones.Start) -> Color {
        if start.slide { return start.owner.vertical ? side : horizontal }
        return start.tap == nil ? inactive : tap
    }

    private func pad(_ zones: PhysicalZones) -> some View {
        let shape = RoundedRectangle(cornerRadius:13,style:.continuous)
        return Canvas { canvas,size in
            // Merge adjacent samples into one rectangle per run. The same
            // normalized coordinates drive the inspector and the recognizer.
            let columns = 100, rows = 100
            let w = size.width / CGFloat(columns), h = size.height / CGFloat(rows)
            for row in 0..<rows {
                var run: PhysicalZones.Start?
                var begin = 0
                for column in 0...columns {
                    let next = column == columns ? nil : zones.start(x:(Double(column)+0.5)/Double(columns),y:1-(Double(row)+0.5)/Double(rows))
                    if next != run {
                        if let run {
                            let rect = CGRect(x:CGFloat(begin)*w,y:CGFloat(row)*h,width:CGFloat(column-begin)*w+0.1,height:h+0.5)
                            canvas.fill(Path(rect),with:.color(tint(run)))
                        }
                        run = next
                        begin = column
                    }
                }
            }
        }
        .frame(width:212,height:124)
        .background(inactive)
        .clipShape(shape)
        .overlay { ZoneInspector(zones:zones,width:config.width) }
    }
}

private func percent(_ x: Double) -> String { "\(Int((x*100).rounded()))%" }

// Hover updates only the readout, leaving the sampled map untouched.
private struct ZoneInspector: View {
    let zones: PhysicalZones
    let width: Double
    @State private var pointer: CGPoint?

    private var assignments: String {
        Trigger.allCases.filter { $0 != .shortcut }
            .map { "\($0.rawValue), \(zones.action($0).rawValue)" }.joined(separator:". ")
    }

    var body: some View {
        GeometryReader { proxy in
            readout
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .contentShape(RoundedRectangle(cornerRadius:13,style:.continuous))
                .onContinuousHover { phase in
                    if case .active(let p) = phase {
                        pointer = CGPoint(x:p.x/proxy.size.width,y:1-p.y/proxy.size.height)
                    } else { pointer = nil }
                }
                .accessibilityElement(children:.ignore)
                .accessibilityLabel(assignments)
        }
    }

    private var readout: some View {
        VStack(spacing:3) {
            if let p = pointer {
                if let start = zones.start(x:p.x,y:p.y) {
                    if start.slide { Text(zones.action(start.owner).rawValue).bold() }
                    if let trigger = start.tap { Text("Tap twice").bold(); Text(zones.action(trigger).rawValue) }
                    if !start.slide && start.tap == nil { Text("Inactive").bold() }
                } else { Text("Outside zones") }
                Text("\(percent(p.y)) high").monospacedDigit().opacity(0.75)
            } else {
                Text("\(percent(width)) wide").font(.headline)
                Text("Point to inspect").opacity(0.8)
            }
        }
        .font(.caption)
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(width:122)
    }
}
