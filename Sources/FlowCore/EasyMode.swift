/// Easy mode replaces each edge movement with a plain slide and remembers the
/// movement it replaced. Actions, areas and double taps are left alone.
package struct EasyMode: Codable, Equatable {
    package struct Saved: Codable, Equatable {
        package let app: String
        package let edge: Trigger
        // Nil when Default had no movement of its own and used the global key.
        package let before: Tuning?
        // The gain in effect at the switch. A different one later is an edit to keep.
        package let gain: Double
    }
    package fileprivate(set) var saved: [Saved]

    func swappingSides() -> Self {
        Self(saved:saved.map { item in
            let edge: Trigger = item.edge == .left ? .right:item.edge == .right ? .left:item.edge
            return Saved(app:item.app,edge:edge,before:item.before,gain:item.gain)
        })
    }

    /// Turning Easy off must always lead back to a real earlier movement.
    var valid: Bool {
        Set(saved.map { $0.app + "\n" + $0.edge.rawValue }).count == saved.count && saved.allSatisfy {
            Studio.edges.contains($0.edge) && (0.5...2).contains($0.gain) && $0.before?.isEasy != true
        }
    }
}

extension Config {
    package var usesEasy: Bool {
        profiles.contains { profile in Studio.edges.contains { profile.tuning?[$0]?.isEasy == true } }
    }

    /// Edges changed by hand while Easy was on keep that choice when it goes off.
    package func settingEasy(_ on: Bool) -> Config {
        on ? enablingEasy() : disablingEasy()
    }

    private func enablingEasy() -> Config {
        var next = self
        // Forget edges that have since been given a different movement.
        var saved = (easy?.saved ?? []).filter { item in
            profiles.first { $0.id == item.app }?.tuning?[item.edge]?.isEasy == true
        }
        for (index,profile) in profiles.enumerated() {
            for edge in Studio.edges {
                let own = profile.tuning?[edge]
                // Apps without their own movement already follow Default.
                guard own?.isEasy != true, own != nil || index == 0 else { continue }
                let mode = tuning(for:edge,app:profile.id)
                next.setTuning(.easySlide(from:mode,edge:edge),edge:edge,index:index)
                saved.append(EasyMode.Saved(app:profile.id,edge:edge,before:own,gain:mode.gain))
            }
        }
        next.easy = EasyMode(saved:saved)
        return next
    }

    private func disablingEasy() -> Config {
        var next = self
        next.easy = nil
        for (index,profile) in profiles.enumerated() {
            for edge in Studio.edges {
                guard let current = profile.tuning?[edge], current.isEasy else { continue }
                var restored: Tuning?
                if let item = easy?.saved.first(where:{ $0.app == profile.id && $0.edge == edge }) {
                    restored = item.before
                    if current.gain != item.gain {
                        var mode = item.before ?? Tuning(key:key,fresh:fresh,gain:sensitivity)
                        mode.gain = current.gain
                        restored = mode
                    }
                } else if index == 0 {
                    // No record, such as a hand-edited file. Use the recommended turn.
                    restored = Config.factory.tuning(for:edge,app:"*")
                    restored?.gain = current.gain
                }
                next.setTuning(restored,edge:edge,index:index)
            }
        }
        return next
    }

    private mutating func setTuning(_ mode: Tuning?, edge: Trigger, index: Int) {
        var modes = profiles[index].tuning ?? [:]
        modes[edge] = mode
        profiles[index].tuning = modes.isEmpty ? nil : modes
    }
}
