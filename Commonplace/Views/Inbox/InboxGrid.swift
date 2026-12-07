import CommonplaceCore
import SwiftUI

struct InboxGrid: View {
    let captures: [Capture]
    let onFile: (Capture) -> Void
    let onDelete: (Capture) -> Void

    private let columns = [GridItem(.adaptive(minimum: 153), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(captures) { capture in
                    NavigationLink(value: Route.capture(capture)) {
                        CaptureCell(capture: capture)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Add to collection…", systemImage: "folder.badge.plus") {
                            onFile(capture)
                        }
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            onDelete(capture)
                        }
                    }
                }
            }
            .padding(16)
        }
    }
}

private struct CaptureCell: View {
    let capture: Capture

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
        Color.clear
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay { ThumbnailImage(filename: capture.thumbFilename) }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.black.opacity(0.08)) }
            Text(capture.title ?? capture.ocrText.split(whereSeparator: \.isNewline).first.map(String.init) ?? "Screenshot")
                .font(.subheadline.weight(.medium)).lineLimit(2)
            Text(capture.importedAt, format: .dateTime.month(.abbreviated).day())
                .font(.caption).foregroundStyle(.secondary)
        }
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel(capture.title ?? "Screenshot")
            .accessibilityValue(Text(capture.importedAt, format: .dateTime.month().day().hour().minute()))
    }
}
