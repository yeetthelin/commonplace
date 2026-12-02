import SwiftUI

struct ShareView: View {
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text("Commonplace").font(.headline)
            Text("Share extension skeleton").foregroundStyle(.secondary)
            Button("Done", action: onDone).buttonStyle(.borderedProminent)
        }
        .padding()
    }
}
