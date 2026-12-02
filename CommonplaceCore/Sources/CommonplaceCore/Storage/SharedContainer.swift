import Foundation
import SwiftData

public enum SharedContainer {
    public enum ContainerError: LocalizedError {
        case unavailable(appGroupID: String)

        public var errorDescription: String? {
            switch self {
            case .unavailable(let appGroupID):
                return "Could not open the App Group \(appGroupID). Check Signing & Capabilities for both targets."
            }
        }
    }

    public static var url: URL {
        get throws {
            let appGroupID = AppConfig.appGroupID
            guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
                throw ContainerError.unavailable(appGroupID: appGroupID)
            }
            return url
        }
    }
}

public func makeModelContainer(inMemory: Bool = false) throws -> ModelContainer {
    let schema = Schema([Capture.self, Clip.self, Collection.self, Note.self, CollectionItem.self])
    let configuration: ModelConfiguration
    if inMemory {
        configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    } else {
        let storeURL = try SharedContainer.url.appendingPathComponent("Commonplace.store")
        configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
    }
    return try ModelContainer(for: schema, configurations: [configuration])
}
