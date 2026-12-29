/// Draft-only undo. An inherited binding must return to nil, even if
/// Default was edited later. Keep each side's activation and gain in place.
package struct SideSwap {
    private let app: String
    private let priorLeft: Action?
    private let priorRight: Action?
    private let left: Action
    private let right: Action
    private let priorDetails: [ActionDetail?]
    private let moved: [ActionDetail?]

    package init?(_ draft: Config, app: String) {
        guard draft.profiles.first?.id == "*",
              let profile = draft.profiles.first(where:{ $0.id == app }), !profile.excluded else { return nil }
        self.app = app
        priorLeft = profile.bindings[.left]
        priorRight = profile.bindings[.right]
        left = draft.resolve(.left,app:app).action
        right = draft.resolve(.right,app:app).action
        priorDetails = [profile.details?[.left],profile.details?[.right]]
        moved = [draft.resolve(.right,app:app).detail,draft.resolve(.left,app:app).detail]
        guard left != right || moved[0] != moved[1], Trigger.left.choices.contains(right), Trigger.right.choices.contains(left) else { return nil }
    }

    package func apply(to draft: inout Config) -> Bool {
        guard let index = draft.profiles.firstIndex(where:{ $0.id == app }),
              let current = SideSwap(draft,app:app),
              current.priorLeft == priorLeft, current.priorRight == priorRight,
              current.left == left, current.right == right, current.moved == moved else { return false }
        draft.profiles[index].bindings[.left] = right
        draft.profiles[index].bindings[.right] = left
        draft.setDetail(moved[0],for:.left,app:app)
        draft.setDetail(moved[1],for:.right,app:app)
        return true
    }

    package func stillApplied(in draft: Config) -> Bool {
        guard let profile = draft.profiles.first(where:{ $0.id == app }) else { return false }
        return profile.bindings[.left] == right && profile.bindings[.right] == left &&
            profile.details?[.left] == moved[0] && profile.details?[.right] == moved[1]
    }

    package func undo(in draft: inout Config) -> Bool {
        guard stillApplied(in:draft), let index = draft.profiles.firstIndex(where:{ $0.id == app }),
              !draft.profiles[index].excluded else { return false }
        draft.profiles[index].bindings[.left] = priorLeft
        draft.profiles[index].bindings[.right] = priorRight
        draft.setDetail(priorDetails[0],for:.left,app:app)
        draft.setDetail(priorDetails[1],for:.right,app:app)
        return true
    }
}
