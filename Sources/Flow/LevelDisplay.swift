import SwiftUI
import FlowCore

/// A level read back from the Mac, or the one a slide would apply on lift.
struct LevelReading: Equatable {
    enum Kind: Equatable {
        case volume, brightness, keylight
        var name: String {
            switch self {
            case .volume: "Volume"
            case .brightness: "Brightness"
            case .keylight: "Keyboard light"
            }
        }
        /// FLOW never dims a display below this, so it reads as the minimum.
        var minimum: Double { self == .brightness ? 0.05:0 }
        func symbol(_ value: Double, muted: Bool = false) -> String {
            switch self {
            case .volume: muted ? "speaker.slash.fill":"speaker.wave.3.fill"
            case .brightness: value < 0.34 ? "sun.min.fill":"sun.max.fill"
            case .keylight: value < 0.34 ? "light.min":"light.max"
            }
        }
    }
    var kind: Kind
    var value: Double
    var muted = false
    var warm: Bool { kind != .volume }
    var percent: Int { LevelPreview(level:min(1,max(0,value))).percent }
    var limit: String? {
        if muted { return nil }
        return percent == 100 ? "Max":value <= kind.minimum + 0.001 ? "Min":nil
    }
}

/// What the display shows. A level always has a number behind it. Everything
/// else is a short message.
struct LevelNote: Equatable {
    static let width: CGFloat = 392
    static let height: CGFloat = 88
    let message: String
    let title: String
    let detail: String?
    let symbol: String
    let reading: LevelReading?
    let preview: Bool
    let size: CGSize
    var warning: Bool { reading == nil && symbol.hasPrefix("exclamationmark") }

    init(_ message: String, icon: String, level: LevelReading? = nil, preview: Bool = false) {
        self.message = message
        let suffix = " on lift"
        self.preview = preview || message.hasSuffix(suffix)
        let plain = message.hasSuffix(suffix) ? String(message.dropLast(suffix.count)):message
        let reading = level ?? Self.parse(plain,icon:icon)
        self.reading = reading
        if let reading {
            title = reading.muted ? "Muted":plain.hasPrefix("Unmuted") ? "Unmuted":reading.kind.name
            detail = nil
            symbol = reading.kind.symbol(reading.value,muted:reading.muted)
            size = CGSize(width:Self.width,height:Self.height)
            return
        }
        symbol = icon
        // "Output changed. Try again." reads better as a headline and a hint.
        let parts = [" • ",". "].lazy.compactMap { plain.range(of:$0) }.first
        if let parts {
            title = String(plain[..<parts.lowerBound])
            detail = String(plain[parts.upperBound...])
        } else { title = plain; detail = nil }
        func measure(_ text: String,_ size: CGFloat) -> CGFloat {
            (text as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:.semibold)]).width
        }
        let text = max(measure(title,15),detail.map { measure($0,12.5) } ?? 0)
        let room = Self.width-112
        size = CGSize(width:min(Self.width,max(190,ceil(text)+116)),height:detail != nil || text > room ? 68:56)
    }

    /// Settings previews a level by its text alone.
    private static func parse(_ text: String,icon: String) -> LevelReading? {
        guard text.hasSuffix("%"), let word = text.dropLast().split(separator:" ").last, let percent = Int(word),
              (0...100).contains(percent) else { return nil }
        let kind: LevelReading.Kind
        if icon.hasPrefix("speaker") { kind = .volume }
        else if icon.hasPrefix("sun") { kind = .brightness }
        else if icon.hasPrefix("light") { kind = .keylight }
        else { return nil }
        return LevelReading(kind:kind,value:Double(percent)/100,muted:text.hasPrefix("Muted"))
    }
}

/// The ribbon with two more states: gray while muted, and an outline over pale
/// paper while a level waits for the finger to lift.
struct PaperLevel: View {
    var value: Double
    var warm = false
    var muted = false
    var waiting = false
    var still = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            RibbonLevel(value:value,warm:warm,still:still).opacity(muted ? 0:waiting ? 0.4:1)
                .background { if waiting { RibbonBar().fill(Ink.raised(scheme)) } }
            if muted {
                RibbonBar().fill(Ink.raised(scheme))
                RibbonBar(value:value).fill(.primary.opacity(0.34))
            } else if waiting {
                RibbonBar(value:value).stroke(warm ? Ink.ember:Ink.accent(scheme),style:StrokeStyle(lineWidth:2,lineJoin:.round))
            }
        }.animation(still ? nil:Ink.level,value:value)
    }
}

/// A block whose right side follows the slab's own cut.
private struct Slant: Shape {
    func path(in rect: CGRect) -> Path {
        let cut = rect.height*Ink.slant*0.55
        return Path { path in
            path.move(to:rect.origin)
            path.addLine(to:CGPoint(x:rect.maxX,y:rect.minY))
            path.addLine(to:CGPoint(x:rect.maxX-cut,y:rect.maxY))
            path.addLine(to:CGPoint(x:rect.minX,y:rect.maxY))
            path.closeSubpath()
        }
    }
}
private struct Fold: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to:rect.origin)
            path.addLine(to:CGPoint(x:rect.maxX,y:rect.maxY))
            path.addLine(to:CGPoint(x:rect.minX,y:rect.maxY))
            path.closeSubpath()
        }
    }
}

/// One slab of paper with a solid block at its head. Levels and messages share
/// it, so the same piece changes size instead of being swapped.
struct LevelSlab: View {
    let note: LevelNote
    var still = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var quiet: Bool { note.warning || note.reading?.muted == true }
    private var warm: Bool { note.reading?.warm == true }
    private var block: Color { quiet ? Color(rgb:scheme == .dark ? 0x4a4a44:0x3d3d38):warm ? Ink.amber:Ink.action }
    private var fold: Color { quiet ? Color(rgb:scheme == .dark ? 0x6a6a62:0x1f1f1c):warm ? Ink.ember:Ink.fold }

    var body: some View {
        let shape = Cut(radius:15), size = note.size
        HStack(spacing:0) {
            head.frame(width:size.height,height:size.height)
            Group {
                if let reading = note.reading { level(reading).transition(.opacity) }
                else { words.transition(.opacity) }
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
        }
        .frame(width:size.width,height:size.height)
        .background { paper }
        .overlay(shape.strokeBorder(contrast == .increased ? Color.primary.opacity(0.7):Ink.line(scheme),lineWidth:contrast == .increased ? 1.5:1))
        // The only shadow: plain, low and neutral, so the slab lifts off the page.
        .background { shape.fill(Ink.card(scheme)).shadow(color:.black.opacity(scheme == .dark ? 0.42:0.2),radius:9,y:4) }
        .animation(still ? nil:Ink.glide,value:note.size)
        .animation(still ? nil:Ink.quick,value:quiet)
        .animation(still ? nil:Ink.quick,value:warm)
        .accessibilityElement(children:.ignore).accessibilityLabel(note.message)
    }

    /// Only the paper is clipped. A symbol inside a clipped layer can lose its color.
    private var paper: some View {
        let side = note.size.height
        return Ink.card(scheme).overlay(alignment:.leading) {
            Slant().fill(block)
                .overlay(alignment:.bottomLeading) { Fold().fill(fold).frame(width:side*0.3,height:side*0.33) }
                .frame(width:side)
        }.clipShape(Cut(radius:15))
    }

    private var head: some View {
        let side = note.size.height
        return ZStack {
            Image(systemName:note.symbol,variableValue:note.reading?.kind == .volume ? note.reading?.value:nil)
                .font(.system(size:side*(note.reading == nil ? 0.36:0.34),weight:.bold))
                .foregroundStyle(warm ? Color(rgb:0x2a1400):Color.white)
                .id(note.symbol).transition(.scale(scale:0.7).combined(with:.opacity))
        }.animation(still ? nil:Ink.quick,value:note.symbol)
            .padding(.trailing,side*0.16)
    }

    private func level(_ reading: LevelReading) -> some View {
        VStack(alignment:.leading,spacing:5) {
            HStack(alignment:.firstTextBaseline,spacing:8) {
                Text(note.title).font(.system(size:15,weight:.semibold)).lineLimit(1)
                if note.preview { tag("Lift to apply") }
                else if let limit = reading.limit { tag(limit) }
                Spacer(minLength:0)
                HStack(alignment:.firstTextBaseline,spacing:1) {
                    Text("\(reading.percent)").font(Ink.title(30).monospacedDigit())
                        .contentTransition(still ? .identity:.numericText(value:Double(reading.percent)))
                    Text("%").font(Ink.title(15)).foregroundStyle(Color.soft)
                }.foregroundStyle(reading.muted ? Color.soft:.primary)
                    .animation(still ? nil:Ink.quick,value:reading.percent)
            }.frame(height:32)
            PaperLevel(value:reading.value,warm:reading.warm,muted:reading.muted,waiting:note.preview,still:still)
                .frame(height:24).padding(.trailing,9)
        }.padding(.leading,4).padding(.trailing,22)
    }

    private func tag(_ text: String) -> some View {
        Text(text).font(.system(size:11,weight:.bold)).lineLimit(1).fixedSize()
            .padding(.leading,7).padding(.trailing,10).frame(height:19)
            .background(Ink.raised(scheme),in:Cut(radius:5))
    }

    private var words: some View {
        VStack(alignment:.leading,spacing:2) {
            Text(note.title).font(.system(size:15,weight:.semibold)).lineLimit(note.detail == nil ? 2:1)
            if let detail = note.detail {
                Text(detail).font(.system(size:12.5,weight:.medium)).foregroundStyle(Color.soft).lineLimit(1)
            }
        }.minimumScaleFactor(0.85).padding(.leading,6).padding(.trailing,24)
    }
}

@MainActor final class LevelState: ObservableObject {
    @Published var note = LevelNote("",icon:"info.circle")
    @Published var shown = false
    @Published var still = false
    @Published var top = true
}

struct LevelFace: View {
    /// Clear space around the slab for its shadow.
    static let margin: CGFloat = 24
    @ObservedObject var state: LevelState
    var body: some View {
        let edge: UnitPoint = state.top ? .top:.bottom
        LevelSlab(note:state.note,still:state.still)
            .scaleEffect(state.shown || state.still ? 1:0.96,anchor:edge)
            .offset(y:state.shown || state.still ? 0:state.top ? -10:10)
            .opacity(state.shown ? 1:0)
            .padding(Self.margin)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:state.top ? .top:.bottom)
    }
}

@MainActor final class Feedback {
    private var followup: Task<Void,Never>?
    private let emit: (NSHapticFeedbackManager.FeedbackPattern) -> Void
    init(emit: @escaping (NSHapticFeedbackManager.FeedbackPattern) -> Void = {
        NSHapticFeedbackManager.defaultPerformer.perform($0,performanceTime:.now)
    }) {
        self.emit = emit
    }
    func tick(_ config: Config, cue: TouchCue = .step) {
        followup?.cancel()
        guard config.haptics else { return }
        emit(cue.pattern(style:config.effectiveHapticStyle))
        if cue == .confirmed && config.effectiveHapticStyle == "strong" {
            followup = Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.milliseconds(85)) } catch { return }
                self?.emit(.generic)
            }
        }
    }
    func cancelTicks() { followup?.cancel(); followup = nil }

    // One panel and one hosting view for the life of the app. Updates only
    // change this state, so a slide animates instead of rebuilding the view.
    private let state = LevelState()
    private var panel: NSPanel?
    private var hide: Task<Void,Never>?
    var timeline = FeedbackTimeline()

    func closePreview() { if timeline.holding { close() } }
    func close() {
        timeline.close()
        hide?.cancel()
        guard let panel, panel.isVisible else { return }
        hide = Task { @MainActor [weak self] in await self?.fade(panel) }
    }

    /// Leaves the panel up if something new is shown before it is gone.
    private func fade(_ box: NSPanel) async {
        guard !Task.isCancelled else { return }
        if state.still { state.shown = false }
        else {
            withAnimation(.easeIn(duration:0.16)) { state.shown = false }
            do { try await Task.sleep(for:.milliseconds(180)) } catch { return }
        }
        guard !Task.isCancelled else { return }
        timeline.close()
        box.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let margin = LevelFace.margin*2
        let box = NSPanel(contentRect:NSRect(x:0,y:0,width:LevelNote.width+margin,height:LevelNote.height+margin),
                          styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        box.level = .floating; box.hidesOnDeactivate = false; box.ignoresMouseEvents = true
        box.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        box.backgroundColor = .clear; box.isOpaque = false; box.hasShadow = false
        let host = NSHostingView(rootView:LevelFace(state:state))
        host.sizingOptions = []
        box.contentView = host
        return box
    }

    func show(_ message: String, icon: String, level: LevelReading? = nil, still: Bool, style: String? = nil,
              untilLift: Bool = false, action: UUID? = nil) {
        guard let screen = NSScreen.main else { close(); return }
        timeline.present(action:action,untilLift:untilLift)
        let position = LevelPosition(rawValue:UserDefaults.standard.string(forKey:LevelPosition.key) ?? "") ?? .top
        guard let origin = PanelPlacement.level(size:CGSize(width:LevelNote.width,height:LevelNote.height),
                                                position:position,visible:screen.visibleFrame)
        else { close(); return }
        let box = panel ?? makePanel()
        panel = box
        hide?.cancel()
        let note = LevelNote(message,icon:icon,level:level,preview:untilLift)
        let still = still || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        // System follows the app, which follows macOS or the chosen theme.
        box.appearance = style == "light" ? NSAppearance(named:.aqua):style == "dark" ? NSAppearance(named:.darkAqua):nil
        box.setFrameOrigin(CGPoint(x:origin.x-LevelFace.margin,y:origin.y-LevelFace.margin))
        if state.still != still { state.still = still }
        if state.top != (position == .top) { state.top = position == .top }
        if !box.isVisible {
            // Lay out the new content unseen, then let it arrive.
            var plain = Transaction(); plain.disablesAnimations = true
            withTransaction(plain) { state.shown = false; state.note = note }
            box.orderFrontRegardless()
            box.contentView?.layoutSubtreeIfNeeded()
        } else {
            if state.note != note { state.note = note }
            box.orderFrontRegardless()
        }
        if !state.shown { withAnimation(still ? nil:Ink.glide) { state.shown = true } }
        guard !untilLift else { return }
        // A problem needs time to read. A level does not.
        let wait = note.warning ? 2200:1100
        hide = Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.milliseconds(wait)) } catch { return }
            await self?.fade(box)
        }
    }
}
