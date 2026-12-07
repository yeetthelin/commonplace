import CommonplaceCore
import SwiftUI

@main
struct CommonplaceApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let setup: Result<AppServices, Error>

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--demo-library") {
            setup = .success(PreviewData.makeServices(seeded: true))
            return
        }
        #endif
        setup = Result { try AppServices.live() }
    }

    var body: some Scene {
        WindowGroup {
            switch setup {
            case .success(let services):
                RootTabView()
                    .preferredColorScheme(.light)
                    .tint(Color(red: 0.23, green: 0.31, blue: 0.54))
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
