import CommonplaceCore
import OSLog
import SwiftUI
import UIKit

/// Collection Detail toolbar button: builds the one-way desktop map (design.md §14) and offers the
/// share sheet (AirDrop, Files, Mail). Edits made on the desktop stay in the exported file.
struct ExportMapButton: View {
    let collection: CommonplaceCore.Collection
    @Environment(AppServices.self) private var services
    @State private var exporting = false
    @State private var exported: ExportedMap?
    @State private var failed = false
    private let logger = Logger(subsystem: "Commonplace", category: "MapExport")

    var body: some View {
        Button {
            Task { await export() }
        } label: {
            if exporting {
                ProgressView()
            } else {
                Label("Export map", systemImage: "point.3.connected.trianglepath.dotted")
            }
        }
        .disabled(exporting)
        .accessibilityLabel("Export map")
        .sheet(item: $exported) { map in
            ActivityView(items: [map.url])
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        .alert("Couldn't Export Map", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The map file couldn't be created. Try again.")
        }
    }

    private func export() async {
        exporting = true
        defer { exporting = false }
        do {
            let data = try await MapExporter(imageStore: services.imageStore).export(collection)
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Maps", isDirectory: true)
            // Only the latest export is kept; older copies were already shared or abandoned.
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(MapExporter.filename(for: collection.name))
            try data.write(to: url, options: .atomic)
            exported = ExportedMap(url: url)
        } catch {
            logger.error("Map export failed: \(error.localizedDescription, privacy: .public)")
            failed = true
        }
    }
}

private struct ExportedMap: Identifiable {
    let url: URL
    var id: URL { url }
}

/// `UIActivityViewController` for a file that only exists after the export finishes.
private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
