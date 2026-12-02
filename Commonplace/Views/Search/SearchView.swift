import SwiftUI

/// Placeholder until Phase 7 (design.md §7.8).
struct SearchView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Search",
                systemImage: "magnifyingglass",
                description: Text("Search across screenshots, clips, notes, and collections is coming soon.")
            )
            .navigationTitle("Search")
        }
    }
}

#Preview {
    SearchView()
}
