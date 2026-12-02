import SwiftUI

/// Placeholder until Phase 4 (design.md §7.4).
struct CollectionsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No Collections Yet",
                systemImage: "square.stack",
                description: Text("Collections arrive in the next build.")
            )
            .navigationTitle("Collections")
        }
    }
}

#Preview {
    CollectionsView()
}
