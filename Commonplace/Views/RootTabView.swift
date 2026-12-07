import CommonplaceCore
import OSLog
import SwiftUI

struct RootTabView: View {
    private enum Tab: Hashable {
        case inbox, collections, search
    }

    @Environment(AppServices.self) private var services
    @State private var tab = Tab.collections
    @State private var deepLinks = DeepLinkRouter()
    private let logger = Logger(subsystem: "Commonplace", category: "DeepLink")

    var body: some View {
        TabView(selection: $tab) {
            InboxView()
                .tabItem { Label("Inbox", systemImage: "tray") }
                .tag(Tab.inbox)
            CollectionsView(onInbox: { tab = .inbox }, onSearch: { tab = .search })
                .tabItem { Label("Library", systemImage: "square.stack") }
                .tag(Tab.collections)
            SearchView()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
                .tag(Tab.search)
        }
        .environment(deepLinks)
        .onOpenURL(perform: open)
    }

    /// `commonplace://capture/<uuid>[?action=lift]`: show the capture on the Inbox tab. For a lift,
    /// set `wantsClipOnOpen` here too, because this context may hold a stale copy of the extension's write.
    private func open(_ url: URL) {
        guard let link = DeepLink(url: url) else { return }
        do {
            guard let capture = try services.captureService.capture(withID: link.captureID) else {
                logger.error("Deep link to a capture that doesn't exist.")
                return
            }
            if link.lift {
                try services.captureService.requestClipOnOpen(capture)
            }
            tab = .inbox
            deepLinks.pendingCapture = capture
        } catch {
            logger.error("Could not open deep link: \(error.localizedDescription, privacy: .public)")
        }
    }
}

#if DEBUG
#Preview {
    RootTabView().previewEnvironment()
}
#endif
