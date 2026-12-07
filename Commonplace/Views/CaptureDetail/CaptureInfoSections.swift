import CommonplaceCore
import SwiftUI

/// OCR output, collapsed by default and selectable.
struct RecognizedTextSection: View {
    let text: String
    let status: OCRStatus
    @State private var expanded = false

    var body: some View {
        Section {
            DisclosureGroup("Recognized text", isExpanded: $expanded) {
                switch status {
                case .pending:
                    Label("Recognizing text…", systemImage: "hourglass").foregroundStyle(.secondary)
                case .failed:
                    Text("Text couldn't be recognized.").foregroundStyle(.secondary)
                case .done where text.isEmpty:
                    Text("No text found.").foregroundStyle(.secondary)
                case .done:
                    Text(text)
                        .font(.callout)
                        .textSelection(.enabled)
                }
            }
        }
    }
}

/// Dates, dimensions, and best-effort source info.
struct CaptureMetadataSection: View {
    let capture: Capture
    /// `lastOpenedAt` as it was before this visit stamped it.
    let previousOpen: Date?

    var body: some View {
        Section("Details") {
            LabeledContent("Imported", value: capture.importedAt.formatted(date: .abbreviated, time: .shortened))
            if let capturedAt = capture.capturedAt {
                LabeledContent("Captured", value: capturedAt.formatted(date: .abbreviated, time: .shortened))
            }
            LabeledContent(
                "Last opened",
                value: previousOpen?.formatted(date: .abbreviated, time: .shortened) ?? "First time"
            )
            LabeledContent("Dimensions", value: "\(capture.pixelWidth) × \(capture.pixelHeight) px")
            if let sourceApp = capture.sourceApp {
                LabeledContent("Source app", value: sourceApp)
            }
            if let sourceURL = capture.sourceURL {
                LabeledContent("Source") {
                    Link(sourceURL.host() ?? sourceURL.absoluteString, destination: sourceURL)
                        .lineLimit(1)
                }
            }
        }
    }
}
