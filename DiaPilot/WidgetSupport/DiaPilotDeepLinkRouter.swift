import Foundation
import Observation

@MainActor
@Observable
final class DiaPilotDeepLinkRouter {
    private(set) var pendingDeepLink: DiaPilotDeepLink?

    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard let deepLink = DiaPilotDeepLink(url: url) else { return false }
        pendingDeepLink = deepLink
        return true
    }

    func consumePendingDeepLink() -> DiaPilotDeepLink? {
        defer { pendingDeepLink = nil }
        return pendingDeepLink
    }
}
