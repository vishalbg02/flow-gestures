import Foundation

/// A replacement is local to one draft and one destination. Never redirect
/// other profiles, links, or named Shortcuts that happen to share a label.
package enum ProfileRepair {
    case app(Profile)
    case tool(Profile,Tool)

    package enum Failure: String, Error {
        case stale = "The draft or the missing app changed. Check the list and try again."
        case invalid = "Choose an installed Mac app with a valid bundle identifier."
        case conflict = "That app already has a profile on this Mac or in the draft. Choose a different app."
        case duplicate = "That app is already in this Quick Tools list."
    }

    package var profile: Profile {
        switch self {
        case .app(let p), .tool(let p,_): p
        }
    }

    package var source: Tool {
        switch self {
        case .app(let p): Tool(p.name,p.id)
        case .tool(_,let item): item
        }
    }

    /// Existing local profiles must not disappear or lose their exclusion
    /// as a side effect of linking a new app.
    package func canReplace(in local:Config) -> Bool {
        switch self {
        case .app(let p):
            return p.id != "*" && !local.profiles.contains { $0.id.lowercased() == p.id.lowercased() }
        case .tool(let p,let item):
            return item.valid && !item.target.contains(":") && p.tools.contains(item)
        }
    }

    package func replacing(with app:Tool, in draft:Config, local:Config,
                           installed:(String) -> Bool) -> Result<Config,Failure> {
        guard draft.error == nil, local.error == nil, canReplace(in:local),
              let index = draft.profiles.firstIndex(of:profile), !installed(source.target)
        else { return .failure(.stale) }
        let id = app.target.lowercased()
        guard app.valid, !app.target.contains(":"), id != source.target.lowercased(),
              installed(app.target) else { return .failure(.invalid) }

        var result = draft
        switch self {
        case .app:
            guard !draft.profiles.contains(where:{ $0.id.lowercased() == id }),
                  !local.profiles.contains(where:{ $0.id.lowercased() == id }) else { return .failure(.conflict) }
            result.profiles[index].id = app.target
            result.profiles[index].name = app.title
        case .tool(_,let old):
            guard let slot = profile.tools.firstIndex(of:old) else { return .failure(.stale) }
            guard !profile.tools.contains(where:{ $0.target.lowercased() == id }) else { return .failure(.duplicate) }
            result.profiles[index].tools[slot] = app
        }
        return result.error == nil ? .success(result) : .failure(.invalid)
    }
}
