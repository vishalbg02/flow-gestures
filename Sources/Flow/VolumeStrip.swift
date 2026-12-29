import SwiftUI
import Combine
import FlowCore

/// Wheel events must start in this window. Ignore inertia and consume a
/// precise gesture which began elsewhere until its next genuine start.
struct StripWheel {
    private var accepted = false
    private var accumulated = 0.0
    mutating func step(dx: Double, dy: Double, phase: NSEvent.Phase, momentum: Bool,
                       precise: Bool, inside: Bool) -> Int {
        guard inside, !momentum, !precise || !phase.isEmpty, dx.isFinite, dy.isFinite,
              phase.isDisjoint(with:[.ended,.cancelled,.mayBegin]) else { self = Self(); return 0 }
        if phase.contains(.began) { accepted = true; accumulated = 0 }
        if !phase.isEmpty && !accepted { return 0 }
        guard abs(dy) > abs(dx) else { accumulated = 0; return 0 }
        if !precise { return dy > 0 ? 1 : -1 }
        if dy.sign != accumulated.sign { accumulated = 0 }
        accumulated += dy
        guard abs(accumulated) >= 12 else { return 0 }
        accumulated = 0
        return dy > 0 ? 1 : -1
    }
}

@MainActor final class VolumeStrip: ObservableObject {
    @Published private(set) var visible = false
    @Published private(set) var draft: Double?
    private var panel: StripPanel?
    private var watch = Set<AnyCancellable>()
    private var monitor: Task<Void,Never>?
    private weak var sound: OutputSound?
    private var permitted: () -> Bool = { false }
    private struct Drag {
        let id = UUID()
        let origin: Double
        var source: SoundSnapshot
        var requested: Double?
        var awaiting = false
    }
    private var active: Drag?
    private(set) var applyOnLift = false

    func close() {
        monitor?.cancel(); monitor = nil
        watch.removeAll()
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        visible = false
        cancelDrag(); sound = nil; permitted = { false }
    }

    // Establish a session without moving the output. Also used by driver tests.
    func begin(_ output: OutputSound, applyOnLift: Bool = false, permitted: @escaping () -> Bool) -> Bool {
        close()
        guard permitted(), output.snapshot() != nil else { return false }
        sound = output; self.permitted = permitted; self.applyOnLift = applyOnLift
        output.$enabled.dropFirst().sink { [weak self] on in if !on { self?.close() } }.store(in:&watch)
        output.$current.dropFirst().sink { [weak self] current in
            guard let self, let drag = self.active, current != drag.source else { return }
            // Our readback is published while pending, just before verified.
            // A refresh before the write or any unrelated edit cancels the drag.
            if !drag.awaiting || self.sound?.pending != true { self.cancelDrag() }
        }.store(in:&watch)
        visible = true
        return true
    }

    static func placement(in visible:NSRect) -> NSRect? {
        guard visible.minX.isFinite, visible.minY.isFinite,
              visible.width.isFinite, visible.width >= 134, visible.height.isFinite,
              visible.height >= 284 else { return nil }
        let height = min(354,visible.height - 24)
        return NSRect(x:visible.maxX-122,y:visible.midY-height/2,width:104,height:height)
    }

    func open(_ m: Workspace) {
        guard m.canUseTools, m.picker == nil,
              let visibleFrame = (NSApp.keyWindow?.screen ?? NSScreen.main)?.visibleFrame,
              let rect = Self.placement(in:visibleFrame),
              begin(m.sound,applyOnLift:m.config.applyOnLift == true,permitted:{ [weak m] in
                  guard let m else { return false }
                  return !m.paused && !m.needsRecovery && !m.showingEveryday && !m.everyday.running &&
                      !m.runtime.running && !m.runtime.capturing && m.draft == nil && m.picker == nil
              }) else { return }
        m.input.invalidate()
        m.feedback.close()
        m.$config.sink { [weak self] config in
            guard let self, self.applyOnLift != (config.applyOnLift == true) else { return }
            self.cancelDrag()
            self.applyOnLift = config.applyOnLift == true
        }.store(in:&watch)
        m.$paused.merge(with:m.runtime.$running).sink { [weak self] blocked in
            if blocked { self?.close() }
        }.store(in:&watch)
        NotificationCenter.default.publisher(for:NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.close() }.store(in:&watch)
        let window = StripPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],
                                backing:.buffered,defer:false)
        window.owner = self
        window.isReleasedWhenClosed = false
        window.isOpaque = false; window.backgroundColor = .clear
        window.level = .floating; window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        window.contentView = NSHostingView(rootView:StripFace(strip:self,sound:m.sound,reduce:m.reduce)
            .preferredColorScheme(m.dark ? .dark : .light))
        panel = window
        window.makeKeyAndOrderFront(nil)
        monitor = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for:.milliseconds(500)) } catch { return }
                guard let self, self.visible else { return }
                if !self.permitted() { self.close(); return }
                self.sound?.refresh()
            }
        }
    }

    func arrow(_ code: UInt16, focused: Bool, modified: Bool, repeating: Bool) {
        guard focused, !modified, !repeating, code == 125 || code == 126 else { return }
        nudge(code == 126 ? 1 : -1)
    }

    func cancelDrag() { active = nil; draft = nil }

    func nudge(_ direction: Int) {
        guard visible, permitted(), active == nil, direction == 1 || direction == -1,
              let sound, !sound.pending, let baseline = sound.current, !baseline.muted else { return }
        sound.apply(baseline.value + Double(direction)/64,from:baseline)
    }

    // A cancelled gesture cannot re-arm itself with another motion event.
    func beginDrag() {
        cancelDrag()
        guard visible, permitted(), let output = sound?.snapshot(), !output.muted else { return }
        active = Drag(origin:output.value,source:output)
    }

    func drag(_ translation: Double, height: Double, finished: Bool) {
        guard visible, permitted(), height > 0, height.isFinite, translation.isFinite,
              let drag = active, let sound, sound.current == drag.source else {
            cancelDrag()
            return
        }
        defer { if finished { cancelDrag() } }
        if drag.awaiting { return }
        guard !sound.pending else { cancelDrag(); return }
        let next = min(1,max(0,drag.origin - translation/height))
        if !finished { draft = next }
        guard (!applyOnLift || finished), next != drag.requested else { return }
        active?.requested = next
        active?.awaiting = true
        _ = sound.apply(next,from:drag.source,verified:{ [weak self] snapshot in
            // A slow driver may finish after release, cancellation or a new
            // session. Only a new drag event can request another write.
            guard let self, self.active?.id == drag.id else { return }
            self.active?.source = snapshot
            self.active?.awaiting = false
        },onDeferredResult:nil)
        if !sound.pending, active?.awaiting == true { cancelDrag() }
    }
}

@MainActor private final class StripPanel: NSPanel {
    weak var owner: VolumeStrip?
    private var wheel = StripWheel()
    override var canBecomeKey: Bool { true }
    override func resignKey() {
        owner?.cancelDrag()
        wheel = StripWheel()
        super.resignKey()
    }
    override func sendEvent(_ event: NSEvent) {
        let modified = !event.modifierFlags.intersection([.option,.command,.control,.shift]).isEmpty
        switch event.type {
        case .scrollWheel:
            let inside = contentView?.bounds.contains(event.locationInWindow) == true
            let direction = wheel.step(dx:event.scrollingDeltaX,dy:event.scrollingDeltaY,
                                       phase:event.phase,momentum:!event.momentumPhase.isEmpty,
                                       precise:event.hasPreciseScrollingDeltas,
                                       inside:inside && !modified && NSEvent.pressedMouseButtons == 0)
            if direction != 0 { owner?.nudge(direction) }
        case .keyDown where isKeyWindow && !modified:
            switch event.keyCode {
            case 53: owner?.close()
            case 126,125:
                owner?.arrow(event.keyCode,focused:isKeyWindow,modified:modified,repeating:event.isARepeat)
            default: super.sendEvent(event)
            }
        default: super.sendEvent(event)
        }
    }
}

/// Only a fresh press on the volume control can begin a drag. Leaving
/// the panel, including crossing to another display, ends the drag.
private struct StripDragSurface: NSViewRepresentable {
    let strip: VolumeStrip

    final class Surface: NSView {
        weak var strip: VolumeStrip?
        private var origin: CGFloat?

        private func valid(_ event:NSEvent) -> Bool {
            guard let window, event.window === window, window.isKeyWindow,
                  event.modifierFlags.isDisjoint(with:[.command,.option,.control,.shift]) else { return false }
            return window.contentView?.bounds.contains(event.locationInWindow) == true
        }
        override func mouseDown(with event:NSEvent) {
            guard valid(event), bounds.contains(convert(event.locationInWindow,from:nil)) else {
                origin = nil
                strip?.cancelDrag()
                return
            }
            origin = event.locationInWindow.y
            strip?.beginDrag()
        }
        private func update(_ event:NSEvent, finished:Bool) {
            guard let origin, valid(event) else {
                self.origin = nil
                strip?.cancelDrag()
                return
            }
            let translation = origin - event.locationInWindow.y
            if abs(translation) >= 3 || strip?.draft != nil {
                strip?.drag(translation,height:bounds.height,finished:finished)
            } else if finished { strip?.cancelDrag() }
            if finished { self.origin = nil }
        }
        override func mouseDragged(with event:NSEvent) { update(event,finished:false) }
        override func mouseUp(with event:NSEvent) { update(event,finished:true) }
    }

    func makeNSView(context:Context) -> Surface { Surface() }
    func updateNSView(_ view:Surface, context:Context) { view.strip = strip }
}

private struct StripFace: View {
    @ObservedObject var strip: VolumeStrip
    @ObservedObject var sound: OutputSound
    let reduce: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let level = strip.draft ?? sound.current?.value ?? 0
        StripBody(level:level,muted:sound.current?.muted == true,waiting:strip.draft != nil && strip.applyOnLift,
                  still:still || reduce,close:strip.close) {
            StripDragSurface(strip:strip).accessibilityHidden(true)
        } nudge: { strip.nudge($0) }
    }
}

/// The ribbon stood on its end. Kept apart from the live output so it can be
/// drawn at any level.
struct StripBody<Surface: View>: View {
    let level: Double
    let muted: Bool
    var waiting = false
    var still = false
    let close: () -> Void
    @ViewBuilder let surface: () -> Surface
    let nudge: (Int) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let percent = Int((level*100).rounded()), outline = RoundedRectangle(cornerRadius:16,style:.continuous)
        VStack(spacing:10) {
            HStack {
                FlowMark().frame(width:22,height:19)
                Spacer()
                Button(action:close) { Image(systemName:"xmark").font(.system(size:11,weight:.bold)) }
                    .buttonStyle(PaperIconButton(side:24)).accessibilityLabel("Close volume strip").help("Close volume strip")
            }
            Text(muted ? "Muted" : "\(percent)%").font(Ink.title(18).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(still ? .identity:.numericText(value:Double(percent)))
                .animation(still ? nil:Ink.quick,value:percent)
            GeometryReader { area in
                PaperLevel(value:level,muted:muted,waiting:waiting,still:still)
                    .frame(width:area.size.height,height:area.size.width)
                    .rotationEffect(.degrees(-90))
                    .frame(width:area.size.width,height:area.size.height)
                    .overlay(alignment:.bottom) {
                        Image(systemName:muted ? "speaker.slash.fill" : "speaker.wave.3.fill",variableValue:level)
                            .font(.system(size:15,weight:.bold))
                            .foregroundStyle(level > 0.2 && !muted ? Color.white : Color.primary).padding(.bottom,14)
                    }
                    .overlay(surface())
                    .accessibilityElement(children:.ignore).accessibilityLabel("Volume")
                    .accessibilityValue(muted ? "Muted" : "\(percent) percent")
                    .accessibilityAdjustableAction { nudge($0 == .increment ? 1 : -1) }
            }.frame(width:52)
            Text(muted ? "Unmute in Controls" : "Drag, scroll\nor use ↑ ↓")
                .font(.caption).multilineTextAlignment(.center).foregroundStyle(Color.soft)
        }
        .padding(12)
        .background(Ink.card(scheme),in:outline)
        .overlay(outline.strokeBorder(contrast == .increased ? Color.primary.opacity(0.6):Ink.line(scheme)))
    }
}

struct VolumeStripButton: View {
    @EnvironmentObject private var m: Workspace
    var body: some View { StripControl(strip:m.volumeStrip,sound:m.sound) }
}

private struct StripControl: View {
    @EnvironmentObject private var m: Workspace
    @ObservedObject var strip: VolumeStrip
    @ObservedObject var sound: OutputSound
    var body: some View {
        Button { if strip.visible { strip.close() } else { strip.open(m) } } label: {
            Label(strip.visible ? "Close strip" : "Volume strip",systemImage:"slider.vertical.3")
        }.buttonStyle(.quiet)
        .disabled(!strip.visible && (!sound.enabled || sound.pending || m.paused || m.runtime.running))
        .accessibilityLabel(strip.visible ? "Close volume strip":"Open volume strip")
        .help(sound.enabled ? "A small volume control that stays on screen. Background gestures pause while it is open." : "Enable Sound first")
        if strip.visible { Text("Background gestures paused").font(.caption).foregroundStyle(Color.soft) }
    }
}
