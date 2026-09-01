import Foundation

enum DiaPilotDeepLink: Codable, Equatable, Hashable, Identifiable, Sendable {
    case home
    case medication(UUID)
    case quickLog(UUID)
    case addMedication

    var id: String {
        switch self {
        case .home: "home"
        case let .medication(id): "medication-\(id.uuidString.lowercased())"
        case let .quickLog(id): "quick-log-\(id.uuidString.lowercased())"
        case .addMedication: "add-medication"
        }
    }

    var url: URL {
        var components = URLComponents()
        components.scheme = "diapilot"
        switch self {
        case .home:
            components.host = "home"
        case let .medication(id):
            components.host = "medication"
            components.path = "/\(id.uuidString.lowercased())"
        case let .quickLog(id):
            components.host = "quick-log"
            components.queryItems = [URLQueryItem(name: "medication", value: id.uuidString.lowercased())]
        case .addMedication:
            components.host = "add-medication"
        }
        return components.url!
    }

    init?(url: URL) {
        guard
            url.scheme?.lowercased() == "diapilot",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let host = components.host?.lowercased()
        else { return nil }

        switch host {
        case "home" where components.path.isEmpty:
            self = .home
        case "medication":
            let pathComponents = components.path.split(separator: "/")
            guard pathComponents.count == 1, let id = UUID(uuidString: String(pathComponents[0])) else {
                return nil
            }
            self = .medication(id)
        case "quick-log" where components.path.isEmpty:
            guard
                let value = components.queryItems?.first(where: { $0.name == "medication" })?.value,
                let id = UUID(uuidString: value)
            else { return nil }
            self = .quickLog(id)
        case "add-medication" where components.path.isEmpty:
            self = .addMedication
        default:
            return nil
        }
    }
}
