import CommonplaceCore
import SwiftUI

/// The capture's clips as a horizontal strip, oldest first. Tap one to open Clip Detail.
struct ClipsStripSection: View {
    let clips: [Clip]
    let selectedClipID: UUID?
    let onSelect: (Clip) -> Void
    let onOpen: (Clip) -> Void
    let onLift: () -> Void

    var body: some View {
        Section("Clips") {
            if clips.isEmpty {
                Button("Lift a detail", systemImage: "crop", action: onLift)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(clips.sorted { $0.createdAt < $1.createdAt }) { clip in
                            Button { onSelect(clip) } label: {
                                ClipThumbnail(clip: clip)
                                    .frame(width: 88, height: 88)
                                    .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 8))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay {
                                        if selectedClipID == clip.id {
                                            RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 3)
                                        }
                                    }
                            }
                            .accessibilityLabel(clip.title ?? "Clip")
                        }
                        Button(action: onLift) {
                            Image(systemName: "plus")
                                .frame(width: 88, height: 88)
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, style: StrokeStyle(lineWidth: 1, dash: [4])))
                        }
                        .accessibilityLabel("Lift another detail")
                    }
                    .buttonStyle(.borderless)
                    .padding(.vertical, 4)
                }
                if let selected = clips.first(where: { $0.id == selectedClipID }) {
                    Button("Open selected clip", systemImage: "arrow.up.right") { onOpen(selected) }
                }
            }
        }
    }
}
