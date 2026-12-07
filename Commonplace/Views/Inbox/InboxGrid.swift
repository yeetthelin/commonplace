import CommonplaceCore
import SwiftUI

struct InboxGrid: View {
    let captures: [Capture]
    let onFile: (Capture) -> Void
    let onDelete: (Capture) -> Void

    private let columns = [GridItem(.adaptive(minimum: 105), spacing: 2)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 2) {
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
        }
    }
}

private struct CaptureCell: View {
    let capture: Capture

    var body: some View {
        Color.clear
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay { ThumbnailImage(filename: capture.thumbFilename) }
            .clipped()
            .overlay { Rectangle().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
            #if DEBUG
            .overlay(alignment: .bottomLeading) { OCRStatusBadge(status: capture.ocrStatus) }
            #endif
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel(capture.title ?? "Screenshot")
            .accessibilityValue(Text(capture.importedAt, format: .dateTime.month().day().hour().minute()))
    }
}

#if DEBUG
/// Temporary Phase 3 debug label so OCR progress is visible on device. Remove in Phase 9.
private struct OCRStatusBadge: View {
    let status: OCRStatus

    var body: some View {
        Text(status.rawValue)
            .font(.caption2.monospaced())
            .padding(.horizontal, 4)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 4))
            .padding(4)
    }
}
#endif
