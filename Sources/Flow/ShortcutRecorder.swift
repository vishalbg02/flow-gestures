import SwiftUI

/// Records one key press while it is the first responder of the key window.
/// Never installs a keyboard monitor. Subclasses decide what a press means.
class KeyField<Value>:NSView {
    var receive:((Value?) -> Void)?
    private var consumed = false
    func value(_ event:NSEvent) -> Value? { nil }
    func cancels(_ code:UInt16) -> Bool { code == 53 }
    override var acceptsFirstResponder:Bool { true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        Task { @MainActor [weak self] in
            guard let self, let window = self.window else { return }
            if !window.makeFirstResponder(self) { self.finish(nil) }
        }
    }
    private func finish(_ value:Value?) {
        guard !consumed else { return }
        consumed = true
        receive?(value)
    }
    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok && !consumed {
            consumed = true
            Task { @MainActor [receive] in receive?(nil) }
        }
        return ok
    }
    private func capture(_ event:NSEvent) -> Bool {
        guard let window, window.isKeyWindow, window.firstResponder === self,
              event.window === window, event.type == .keyDown, !consumed else { return false }
        if event.isARepeat { return true }
        finish(cancels(event.keyCode) ? nil : value(event))
        return true
    }
    override func performKeyEquivalent(with event:NSEvent) -> Bool {
        capture(event) || super.performKeyEquivalent(with:event)
    }
    override func keyDown(with event:NSEvent) {
        if !capture(event) { super.keyDown(with:event) }
    }
}

struct ChordCapture:NSViewRepresentable {
    let receive:(QuickToolsChord?) -> Void

    final class Field:KeyField<QuickToolsChord> {
        override func cancels(_ code:UInt16) -> Bool { code == 53 || code == 48 }
        override func value(_ event:NSEvent) -> QuickToolsChord? {
            .recorded(code:event.keyCode,flags:event.modifierFlags,characters:event.charactersIgnoringModifiers)
        }
    }
    func makeNSView(context:Context) -> Field { Field() }
    func updateNSView(_ view:Field,context:Context) { view.receive = receive }
}

struct ChordCaps:View {
    let chord:QuickToolsChord
    var body:some View { Keycaps(symbols:chord.keycaps,spoken:chord.spoken) }
}

struct Keycaps:View {
    let symbols:[String]
    let spoken:String
    var compact = false
    var body:some View {
        HStack(spacing:compact ? 4:6) {
            ForEach(symbols,id:\.self) { symbol in
                Text(symbol).font(.system(size:compact ? 13:16,weight:.medium,design:.rounded))
                    .padding(.horizontal,compact ? 7:10).frame(minWidth:compact ? 25:35,minHeight:compact ? 24:33)
                    .background { KeyFace(radius:compact ? 5:7) }
            }
        }.accessibilityElement(children:.ignore).accessibilityLabel(spoken)
            .help(spoken)
    }
}

/// A flat key: one sheet lying on a darker one.
private struct KeyFace:View {
    let radius:CGFloat
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        ZStack {
            shape.fill(Color(rgb:scheme == .dark ? 0x5a5a52:0xb9b3a1))
            shape.fill(Ink.card(scheme)).padding(.bottom,3)
            shape.strokeBorder(Color(rgb:scheme == .dark ? 0x5a5a52:0xb9b3a1),lineWidth:1)
        }
    }
}

struct ShortcutSettings:View {
    @EnvironmentObject private var m:Workspace
    @State private var note:String?
    var body:some View {
        PaperSection(title:"Keyboard") {
            PreferenceSwitch(title:"Keyboard shortcut",detail:"Open Quick Tools for the app you’re using.",
                value:Binding(get:{ m.config.shortcut },set:{ enabled in
                    note = m.changeShortcut(to:enabled ? m.shortcutChord:nil)
                }),disabled:!m.canUseTools || m.picker != nil || (m.voiceOverEnabled && !m.config.shortcut))
            HStack(spacing:12) {
                ChordCaps(chord:m.shortcutChord)
                Spacer()
                Button("Change…") { note = nil; m.editingShortcut = true }.buttonStyle(.quiet)
                    .accessibilityLabel("Change Quick Tools shortcut")
                    .help("Record a new key combination or restore the default. Changes take effect when you save.")
                    .disabled(!m.canUseTools || m.voiceOverEnabled || m.picker != nil)
            }
            if let note {
                Label(note,systemImage:"exclamationmark.triangle").foregroundStyle(.warning)
            } else if m.voiceOverEnabled {
                Text(QuickToolsShortcutState.voiceOverHelp).foregroundStyle(.soft)
                if m.config.shortcut {
                    Text("Turn the shortcut off here to keep it off when VoiceOver stops.")
                }
            } else if m.config.shortcut && m.shortcutState != .registered {
                Text(m.shortcutStatus).foregroundStyle(.soft)
            }
        }.sheet(isPresented:$m.editingShortcut) {
            ShortcutRecorder(initial:m.shortcutChord).environmentObject(m)
        }.onDisappear { m.editingShortcut = false }
    }
}

struct ShortcutRecorder:View {
    @EnvironmentObject private var m:Workspace
    @Environment(\.appearsActive) private var active
    @Environment(\.dismiss) private var dismiss
    @State private var candidate:QuickToolsChord?
    @State private var listening:UUID?
    @State private var note:String?
    @State private var invalid = false
    init(initial:QuickToolsChord) { _candidate = State(initialValue:initial) }

    private func accept(_ value:QuickToolsChord?,session:UUID) {
        guard listening == session else { return }
        listening = nil
        guard let value else { return }
        note = value.problem
        invalid = note != nil
        if !invalid { candidate = value }
    }
    private func select(_ value:QuickToolsChord?) {
        listening = nil
        invalid = false
        note = nil
        candidate = value
    }
    var body:some View {
        VStack(alignment:.leading,spacing:17) {
            Text("Quick Tools shortcut").font(Ink.title(20)).accessibilityAddTraits(.isHeader)
            Text("Hold at least two modifiers, including Control or Command. Add a letter, a number or Space.").fixedSize(horizontal:false,vertical:true)
            ZStack {
                if let listening {
                    Text("Press your shortcut…").font(.title3.weight(.medium))
                    ChordCapture { value in accept(value,session:listening) }.id(listening)
                } else if let candidate {
                    ChordCaps(chord:candidate)
                } else {
                    Text("Shortcut off").font(.headline)
                }
            }.frame(maxWidth:.infinity).frame(height:84)
                .background(FlowSurface(radius:12))
                .overlay(RoundedRectangle(cornerRadius:12,style:.continuous).strokeBorder(.ink.opacity(listening == nil ? 0:1),lineWidth:3))
            HStack {
                Button(listening == nil ? "Start recording":"Stop recording") {
                    if listening != nil { listening = nil }
                    else { note = nil; listening = UUID() }
                }.buttonStyle(.quiet)
                    .help(listening == nil ? "Click, then press the keys you want to use together." : "Stop listening without changing the shortcut.")
                Spacer()
                Button("Use default") { select(.standard) }.buttonStyle(.quietSmall)
                    .help("Select " + QuickToolsChord.standard.spoken + " for Quick Tools.")
                Button("Clear") { select(nil) }.buttonStyle(.quietSmall)
                    .help("Save after clearing to turn off the shortcut and forget your custom keys.")
            }
            Group {
                if let note {
                    Label(note,systemImage:"exclamationmark.triangle").foregroundStyle(.warning)
                } else if listening != nil {
                    Text("Escape cancels recording. Only this field listens while it has focus.")
                } else if candidate == nil {
                    Text("Saving will disable the shortcut and forget your custom keys.")
                } else {
                    Text("Saved only on this Mac. Some app shortcuts may overlap. If you switch keyboard layouts, the same physical keys still apply.")
                }
            }.fixedSize(horizontal:false,vertical:true).frame(minHeight:42,alignment:.topLeading)
            PaperLine()
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(.quiet).keyboardShortcut(listening == nil ? .cancelAction : nil) // Escape first stops recording.
                    .help("Keep the shortcut you had before opening this window.")
                Spacer()
                Button(candidate == nil ? "Save and turn off" : m.config.shortcut ? "Save shortcut":"Save and enable") {
                    guard listening == nil, !invalid, m.editingShortcut else { return }
                    note = m.changeShortcut(to:candidate,reset:candidate == nil)
                    if note == nil { dismiss() }
                }.buttonStyle(PrimaryButton()).disabled(listening != nil || invalid || m.voiceOverEnabled || !m.canConfigureShortcut)
                    .help(candidate == nil ? "Disable the shortcut and forget your custom keys on this Mac." : "Use these keys to open Quick Tools on this Mac.")
            }
        }.padding(24).frame(width:475).background(FlowCanvas())
            .onChange(of:active) { _,on in if !on { listening = nil } }
            .onChange(of:m.voiceOverEnabled) { _,on in if on { listening = nil; dismiss() } }
            .onDisappear { listening = nil }
    }
}
