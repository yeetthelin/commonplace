import SwiftUI

/// Shown when the shared App Group store can't be opened (design.md §13.2). Never falls back silently.
struct StorageErrorView: View {
    let error: Error

    var body: some View {
        ContentUnavailableView {
            Label("Storage Unavailable", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text("Commonplace couldn't open its shared library, so nothing can be saved.")
            Text(error.localizedDescription)
                .font(.footnote.monospaced())
                .textSelection(.enabled)
        }
    }
}

#Preview {
    StorageErrorView(error: CocoaError(.fileNoSuchFile))
}
