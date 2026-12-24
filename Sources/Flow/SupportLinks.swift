import Foundation

/// Static destinations only. GitHub collects the report after the user
/// chooses to submit it. No user, device or profile data goes into the link.
enum SupportLinks {
    static let repo = URL(string: SourceRelease.repo)!
    static let bug = issue("bug.yml")
    static let feature = issue("feature.yml")
    static let feedback = issue("feedback.yml")

    private static func issue(_ template: String) -> URL {
        URL(string: SourceRelease.repo + "/issues/new?template=" + template)!
    }
}
