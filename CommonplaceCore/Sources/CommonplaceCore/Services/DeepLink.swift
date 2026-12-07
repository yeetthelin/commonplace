import Foundation

/// URLs the app handles: `commonplace://capture/<uuid>` with an optional `?action=lift`
/// (design.md §8, used by the share extension's "Lift a detail" hand-off).
public struct DeepLink: Equatable {
    public let captureID: UUID
    public let lift: Bool

    public init(captureID: UUID, lift: Bool) {
        self.captureID = captureID
        self.lift = lift
    }

    public init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == AppConfig.urlScheme,
              components.host?.lowercased() == "capture" else {
            return nil
        }
        let segments = components.path.split(separator: "/")
        guard segments.count == 1, let id = UUID(uuidString: String(segments[0])) else { return nil }
        self.captureID = id
        self.lift = components.queryItems?.contains { $0.name == "action" && $0.value == "lift" } ?? false
    }

    public var url: URL {
        var components = URLComponents()
        components.scheme = AppConfig.urlScheme
        components.host = "capture"
        components.path = "/" + captureID.uuidString
        if lift {
            components.queryItems = [URLQueryItem(name: "action", value: "lift")]
        }
        // Built only from fixed parts and a UUID, so it is always a valid URL.
        return components.url ?? URL(fileURLWithPath: "/")
    }
}
