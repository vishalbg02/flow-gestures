import SwiftUI
import FlowCore

/// One set of menu sections wherever a gesture's action can be chosen.
struct ActionChoices<Tag:Hashable>:View {
    let trigger:Trigger
    let tag:(Action) -> Tag
    init(trigger:Trigger,tag:@escaping (Action) -> Tag) { self.trigger = trigger; self.tag = tag }
    var body:some View {
        ForEach(trigger.groups) { group in
            if group.actions == [.off] {
                Divider()
                Text(Action.off.rawValue).tag(tag(.off))
            } else {
                Section(group.title) {
                    ForEach(group.actions,id:\.self) { Text($0.rawValue).tag(tag($0)) }
                }
            }
        }
    }
}

/// Listens only while it has focus in a key window, like the Quick Tools recorder.
struct KeyCapture:NSViewRepresentable {
    let receive:(KeyStroke?) -> Void

    final class Field:KeyField<KeyStroke> {
        override func value(_ event:NSEvent) -> KeyStroke? { KeyStroke(event) }
    }
    func makeNSView(context:Context) -> Field { Field() }
    func updateNSView(_ view:Field,context:Context) { view.receive = receive }
}

extension KeyStroke {
    init?(_ event:NSEvent) {
        let names:[(NSEvent.ModifierFlags,Key)] = [(.option,.option),(.shift,.shift),(.control,.control),(.command,.command),(.function,.fn)]
        let held = names.filter { event.modifierFlags.contains($0.0) }.map(\.1)
        // Arrow and function keys report Fn without anyone holding it.
        self.init(event.keyCode,Self.functionKeys.contains(event.keyCode) ? held.filter { $0 != .fn } : held)
        guard valid else { return nil }
    }
}

/// Shown only while access is missing. Opens System Settings on a click and
/// never sends the macOS permission prompt.
struct AccessNotice:View {
    @EnvironmentObject private var m:Workspace
    @Environment(\.appearsActive) private var active
    @State private var trusted = SystemAccess.trusted()
    var body:some View {
        Group {
            if !trusted {
                HStack(alignment:.firstTextBaseline,spacing:10) {
                    Label("Allow FLOW in Accessibility to use this action. If FLOW isn’t listed, add it with +.",systemImage:"exclamationmark.triangle")
                        .foregroundStyle(.warning).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                    Button("Open Settings") { _ = m.openDestination(SystemAccess.settings) }.buttonStyle(.quietSmall)
                        .accessibilityLabel("Open Accessibility settings")
                        .help("Open Privacy & Security › Accessibility in System Settings.")
                }.font(.callout).padding(.bottom,6)
            }
        }.onAppear { trusted = SystemAccess.trusted() }
            .onChange(of:active) { _,_ in trusted = SystemAccess.trusted() }
    }
}

/// Set up what “Press keys” or “Apple Shortcut” runs. The caller owns the
/// value and decides when it is saved. Nothing here runs an action.
struct ActionDetailEditor:View {
    let action:Action
    let trigger:Trigger
    var flipped = false
    @Binding var detail:ActionDetail?

    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            if action == .keys { KeysEditor(trigger:trigger,flipped:flipped,detail:$detail) }
            if action == .shortcut { ShortcutChoice(detail:$detail) }
            if action.needsAccess { AccessNotice() }
        }
    }

    /// Clearing the first key also clears the second, which can't stand alone.
    static func changing(_ detail:ActionDetail?,forward:Bool,to stroke:KeyStroke?) -> ActionDetail? {
        var next = ActionDetail(forward:detail?.forward,backward:detail?.backward)
        if forward { next.forward = stroke } else { next.backward = stroke }
        return next.used(by:.keys)
    }
    static func direction(_ trigger:Trigger,forward:Bool,flipped:Bool) -> String {
        if trigger.doubleTap { return "Keys" }
        if trigger.vertical { return forward != flipped ? "Slide up" : "Slide down" }
        return forward ? "Slide right" : "Slide left"
    }
}

/// A separate sheet, because buttons in the editor’s own window would take
/// Command-S and Escape before the recorder could see them.
struct KeyRecorder:View {
    @Environment(\.appearsActive) private var active
    let name:String
    let finish:(KeyStroke?) -> Void
    var body:some View {
        VStack(spacing:12) {
            Text(name).font(Ink.title(16))
            Text("Press the keys together…").font(.title3.weight(.medium)).foregroundStyle(.ink)
            KeyCapture(receive:finish).frame(width:1,height:1).accessibilityHidden(true)
            Text("Escape cancels. Keys reserved by macOS can’t be recorded.")
                .font(.callout).foregroundStyle(.soft).multilineTextAlignment(.center)
                .fixedSize(horizontal:false,vertical:true)
            Button("Cancel") { finish(nil) }.buttonStyle(.quiet)
        }.padding(22).frame(width:320).background(FlowCanvas())
            .onChange(of:active) { was,on in if was && !on { finish(nil) } }
    }
}

private struct KeysEditor:View {
    private struct Recording:Identifiable {
        let id = UUID()
        let forward:Bool
    }
    let trigger:Trigger
    let flipped:Bool
    @Binding var detail:ActionDetail?
    @State private var recording:Recording?

    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            field(true)
            if !trigger.doubleTap && (detail?.forward != nil) { field(false) }
            if !trigger.doubleTap && detail?.backward == nil {
                Text("Without a second set of keys, both directions press the same ones.")
                    .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
            }
        }.sheet(item:$recording) { session in
            KeyRecorder(name:ActionDetailEditor.direction(trigger,forward:session.forward,flipped:flipped)) { value in
                guard recording?.id == session.id else { return }
                recording = nil
                if let value { detail = ActionDetailEditor.changing(detail,forward:session.forward,to:value) }
            }
        }
    }

    private func field(_ forward:Bool) -> some View {
        let name = ActionDetailEditor.direction(trigger,forward:forward,flipped:flipped)
        let stroke = forward ? detail?.forward : detail?.backward
        return HStack(spacing:10) {
            Text(name).frame(width:84,alignment:.leading)
            Group {
                if let stroke {
                    Keycaps(symbols:stroke.keycaps,spoken:stroke.spoken,compact:true)
                } else {
                    Text(forward ? "Not set" : "Same keys").foregroundStyle(.soft)
                }
            }.frame(maxWidth:.infinity,minHeight:26,alignment:.leading)
            if stroke != nil {
                Button("Clear") { detail = ActionDetailEditor.changing(detail,forward:forward,to:nil) }.buttonStyle(.quietSmall)
                    .accessibilityLabel("Clear " + name.lowercased())
                    .help(forward && detail?.backward != nil ? "Remove the keys for both directions." : "Remove these keys.")
            }
            Button(stroke == nil ? "Record…" : "Change…") { recording = Recording(forward:forward) }.buttonStyle(.quietSmall)
                .accessibilityLabel("Record " + name.lowercased())
                .help("Click, then press the keys this gesture should press.")
        }
    }
}

private struct ShortcutChoice:View {
    @EnvironmentObject private var m:Workspace
    @Binding var detail:ActionDetail?
    @State private var names:[String]?
    @State private var typed = ""
    @State private var request = 0

    private var chosen:String { detail?.shortcut ?? "" }
    private func choose(_ name:String) {
        detail = Tool.shortcut(name) == nil ? nil : ActionDetail(shortcut:name)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:10) {
                Picker("Apple Shortcut",selection:Binding(get:{ chosen },set:{ choose($0) })) {
                    Text("Choose a shortcut").tag("")
                    if !chosen.isEmpty && names?.contains(chosen) != true { Text(chosen).tag(chosen) }
                    ForEach(names ?? [],id:\.self) { Text($0).tag($0) }
                }.labelsHidden().paperMenu().accessibilityLabel("Apple Shortcut")
                    .help("Choose a shortcut from the Shortcuts app.")
                if names == nil { ProgressView().controlSize(.small).accessibilityLabel("Loading shortcuts") }
                Button("Refresh",systemImage:"arrow.clockwise") { names = nil; request += 1 }
                    .labelStyle(.iconOnly).buttonStyle(FlowIconButton()).disabled(names == nil)
                    .help("Read the names from the Shortcuts app again.")
            }
            if names?.isEmpty == true {
                HStack(spacing:10) {
                    TextField("Exact name from Apple Shortcuts",text:$typed)
                        .disableAutocorrection(true).paperField().onSubmit { if Tool.shortcut(typed) != nil { choose(typed) } }
                    Button("Use") { choose(typed) }.buttonStyle(.quiet).disabled(Tool.shortcut(typed) == nil)
                        .accessibilityLabel("Use this shortcut name")
                }
            }
            Group {
                if let names, !names.isEmpty, !chosen.isEmpty, !names.contains(chosen) {
                    Label("Not found in Shortcuts on this Mac.",systemImage:"exclamationmark.triangle").foregroundStyle(.warning)
                } else if m.approvedShortcuts.contains(chosen) {
                    Text("Approved on this Mac. You can remove it in Settings › Quick Tools.")
                } else {
                    Text("FLOW asks for approval the first time this runs. It passes no input.")
                }
            }.font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
        }.task(id:request) {
            let found = await m.commands.shortcutNames()
            if !Task.isCancelled { names = found }
        }
    }
}

/// Approvals belong to this Mac, so they are managed in Settings and not in a profile.
struct ApprovedShortcuts:View {
    @EnvironmentObject private var m:Workspace
    var body:some View {
        if !m.approvedShortcuts.isEmpty {
            PaperSection(title:"Approved Apple Shortcuts") {
                Text("Gestures can run these without asking. After you remove one, FLOW asks again. Your gestures stay the same.")
                    .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                ForEach(m.approvedShortcuts,id:\.self) { name in
                    PreferenceRow(title:name) {
                        Button("Remove") { m.revokeShortcut(name) }.buttonStyle(.quietSmall)
                            .accessibilityLabel("Remove approval for " + name)
                            .help("Ask again before a gesture runs this shortcut.")
                    }
                }
            }
        }
    }
}
