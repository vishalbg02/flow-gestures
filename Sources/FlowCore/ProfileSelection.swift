import Foundation

/// Select app-level overrides from a portable setup. Start with this Mac's
/// configuration so that absent apps, fallback rules and shortcuts survive.
package struct ProfileSelection {
    package struct Entry: Identifiable {
        package let profile: Profile
        package let isNew: Bool
        package let keepsExclusion: Bool
        package let conflictsWithLocalID: Bool
        package var id: String { profile.id }
    }
    package let entries: [Entry]
    private let local: Config
    package init(draft: Config, local: Config) {
        self.local = local
        guard draft.error == nil, local.error == nil,
              Set(draft.profiles.map { $0.id.lowercased() }).count == draft.profiles.count else {
            entries = []
            return
        }
        let saved = Dictionary(uniqueKeysWithValues:local.profiles.map { ($0.id,$0) })
        let ids = Set(saved.keys.map { $0.lowercased() })
        entries = draft.profiles.dropFirst().compactMap { incoming in
            let existing = saved[incoming.id]
            var profile = incoming
            if existing?.excluded == true { profile.excluded = true }
            guard existing != profile else { return nil }
            return Entry(profile:profile,isNew:existing == nil,
                         keepsExclusion:existing?.excluded == true && !incoming.excluded,
                         conflictsWithLocalID:existing == nil && ids.contains(incoming.id.lowercased()))
        }
    }

    /// Reject stale or ambiguous selections as a unit. Never drop an existing
    /// profile to make space, even when the full import would have removed it.
    package func proposed(_ selected: Set<String>) -> Config? {
        let chosen = entries.filter { selected.contains($0.id) }
        guard !chosen.isEmpty, chosen.count == selected.count,
              !chosen.contains(where:\.conflictsWithLocalID) else { return nil }
        var result = local
        for entry in chosen {
            if let index = result.profiles.firstIndex(where:{ $0.id == entry.id }) {
                result.profiles[index] = entry.profile
            } else {
                result.profiles.append(entry.profile)
            }
        }
        return result.error == nil ? result : nil
    }
}
