import SwiftUI

struct RootTabView: View {
    var body: some View {
        TabView {
            InboxView()
                .tabItem { Label("Inbox", systemImage: "tray") }
            CollectionsView()
                .tabItem { Label("Collections", systemImage: "square.stack") }
            SearchView()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
        }
    }
}

#if DEBUG
#Preview {
    RootTabView().previewEnvironment()
}
#endif
