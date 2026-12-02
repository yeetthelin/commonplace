import CommonplaceCore
import SwiftUI

@main
struct CommonplaceApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let setup: Result<AppServices, Error>

    init() {
        setup = Result { try AppServices.live() }
    }

    var body: some Scene {
        WindowGroup {
            switch setup {
            case .success(let services):
                RootTabView()
                    .environment(services)
                    .modelContainer(services.container)
                    .task { await services.reconcilePendingOCR() }
                    .onChange(of: scenePhase) { _, phase in
                        guard phase == .active else { return }
                        Task { await services.reconcilePendingOCR() }
                    }
            case .failure(let error):
                StorageErrorView(error: error)
            }
        }
    }
}
