import SwiftUI
import CommonplaceCore

struct ContentView: View {
    var body: some View {
        ContentUnavailableView(
            "Commonplace",
            systemImage: "photo.stack",
            description: Text("Project skeleton. App Group: \(AppConfig.appGroupID)")
        )
    }
}

#Preview {
    ContentView()
}
