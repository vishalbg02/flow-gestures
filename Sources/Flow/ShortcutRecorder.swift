import SwiftUI

/// A first responder inside one sheet. Never installs a keyboard monitor.
struct ChordCapture:NSViewRepresentable {
    let receive:(QuickToolsChord?) -> Void

    final class Field:NSView {
        var receive:((QuickToolsChord?) -> Void)?
        private var consumed = false
        override var acceptsFirstResponder:Bool { true }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            Task { @MainActor [weak self] in
                guard let self, let window = self.window else { return }
                if !window.makeFirstResponder(self) { self.finish(nil) }
            }
        }
        private func finish(_ value:QuickToolsChord?) {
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
            if event.keyCode == 53 || event.keyCode == 48 { finish(nil); return true }
            let key = QuickToolsChord.recorded(code:event.keyCode,flags:event.modifierFlags,
                                               characters:event.charactersIgnoringModifiers)
            finish(key)
            return true
        }
        override func performKeyEquivalent(with event:NSEvent) -> Bool {
            capture(event) || super.performKeyEquivalent(with:event)
        }
        override func keyDown(with event:NSEvent) {
            if !capture(event) { super.keyDown(with:event) }
        }
    }
    func makeNSView(context:Context) -> Field { Field() }
    func updateNSView(_ view:Field,context:Context) { view.receive = receive }
}

struct ChordCaps:View {
    let chord:QuickToolsChord
    var body:some View {
        HStack(spacing:6) {
            ForEach(chord.keycaps,id:\.self) { symbol in
                Text(symbol).font(.system(size:16,weight:.medium,design:.rounded))
                    .padding(.horizontal,10).frame(minWidth:35,minHeight:33)
                    .background(.primary.opacity(0.07),in:RoundedRectangle(cornerRadius:8))
                    .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(.primary.opacity(0.13)))
            }
        }.accessibilityElement(children:.ignore).accessibilityLabel(chord.spoken)
            .help(chord.spoken)
    }
}

struct ShortcutSettings:View {
    @EnvironmentObject private var m:Workspace
    @State private var note:String?
    var body:some View {
        Card {
            PreferenceSwitch(title:"Keyboard shortcut",detail:"Open Quick Tools for the app you’re using.",
                value:Binding(get:{ m.config.shortcut },set:{ enabled in
                    note = m.changeShortcut(to:enabled ? m.shortcutChord:nil)
                }),disabled:!m.canUseTools || m.picker != nil || (m.voiceOverEnabled && !m.config.shortcut))
            Divider()
            HStack(spacing:12) {
                ChordCaps(chord:m.shortcutChord)
                Spacer()
                Button("Change…") { note = nil; m.editingShortcut = true }
                    .accessibilityLabel("Change Quick Tools shortcut")
                    .help("Record a new key combination or restore the default. Changes take effect when you save.")
                    .disabled(!m.canUseTools || m.voiceOverEnabled || m.picker != nil)
            }
            if let note {
                Label(note,systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
            } else if m.voiceOverEnabled {
                Text(QuickToolsShortcutState.voiceOverHelp).foregroundStyle(.secondary)
                if m.config.shortcut {
                    Text("Turn the shortcut off here to keep it off when VoiceOver stops.")
                }
            } else if m.config.shortcut && m.shortcutState != .registered {
                Text(m.shortcutStatus).foregroundStyle(.secondary)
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
            Label("Quick Tools shortcut",systemImage:"keyboard").font(.title2.bold())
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
                .background(Color.flow.opacity(0.09),in:RoundedRectangle(cornerRadius:15))
                .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(Color.flow.opacity(listening == nil ? 0.22:0.85),lineWidth:1.5))
            HStack {
                Button(listening == nil ? "Start recording":"Stop recording") {
                    if listening != nil { listening = nil }
                    else { note = nil; listening = UUID() }
                }.controlSize(.large)
                    .help(listening == nil ? "Click, then press the keys you want to use together." : "Stop listening without changing the shortcut.")
                Spacer()
                Button("Use default") { select(.standard) }
                    .help("Select " + QuickToolsChord.standard.spoken + " for Quick Tools.")
                Button("Clear") { select(nil) }
                    .help("Save after clearing to turn off the shortcut and forget your custom keys.")
            }
            Group {
                if let note {
                    Label(note,systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                } else if listening != nil {
                    Text("Escape cancels recording. Only this field listens while it has focus.")
                } else if candidate == nil {
                    Text("Saving will disable the shortcut and forget your custom keys.")
                } else {
                    Text("Saved only on this Mac. Some app shortcuts may overlap. If you switch keyboard layouts, the same physical keys still apply.")
                }
            }.fixedSize(horizontal:false,vertical:true).frame(minHeight:42,alignment:.topLeading)
            Divider()
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    .help("Keep the shortcut you had before opening this window.")
                Spacer()
                Button(candidate == nil ? "Save and turn off" : m.config.shortcut ? "Save shortcut":"Save and enable") {
                    guard listening == nil, !invalid, m.editingShortcut else { return }
                    note = m.changeShortcut(to:candidate,reset:candidate == nil)
                    if note == nil { dismiss() }
                }.buttonStyle(PrimaryButton()).disabled(listening != nil || invalid || m.voiceOverEnabled || !m.canConfigureShortcut)
                    .help(candidate == nil ? "Disable the shortcut and forget your custom keys on this Mac." : "Use these keys to open Quick Tools on this Mac.")
            }
        }.padding(24).frame(width:475)
            .onChange(of:active) { _,on in if !on { listening = nil } }
            .onChange(of:m.voiceOverEnabled) { _,on in if on { listening = nil; dismiss() } }
            .onDisappear { listening = nil }
    }
}
