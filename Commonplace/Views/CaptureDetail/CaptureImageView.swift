import CommonplaceCore
import SwiftUI

/// The capture at display resolution. Downsampled with ImageIO so long screenshots don't exhaust memory.
struct CaptureImageView: View {
    let capture: Capture
    let showsSourceMap: Bool
    let highlightedClipID: UUID?
    let onOpenClip: (Clip) -> Void
    @Environment(AppServices.self) private var services
    @State private var image: CGImage?
    @State private var failed = false

    private var aspectRatio: CGFloat {
        guard capture.pixelWidth > 0, capture.pixelHeight > 0 else { return 3 / 4 }
        return CGFloat(capture.pixelWidth) / CGFloat(capture.pixelHeight)
    }

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(aspectRatio, contentMode: .fit)
                    .accessibilityLabel(capture.title ?? "Screenshot")
                    .overlay {
                        if showsSourceMap, !capture.clips.isEmpty {
                            SourceMapOverlay(
                                clips: capture.clips,
                                highlightedClipID: highlightedClipID,
                                onOpenClip: onOpenClip
                            )
                        }
                    }
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .aspectRatio(aspectRatio, contentMode: .fit)
                    .overlay {
                        if failed {
                            Label("Image unavailable", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.secondary)
                        } else {
                            ProgressView()
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 560)
        .task(id: capture.imageFilename) { await load() }
    }

    private func load() async {
        image = await DisplayImage.load(filename: capture.imageFilename, store: services.imageStore)
        failed = image == nil
    }
}

/// The overlay is attached to the fitted image, before the row frame adds letterboxing.
private struct SourceMapOverlay: View {
    let clips: [Clip]
    let highlightedClipID: UUID?
    let onOpenClip: (Clip) -> Void

    private var stackedClips: [Clip] {
        // Put smaller regions on top so a clip inside a larger one stays tappable.
        clips.sorted { lhs, rhs in
            let lhsArea = lhs.rectW * lhs.rectH
            let rhsArea = rhs.rectW * rhs.rectH
            return lhsArea == rhsArea ? lhs.createdAt < rhs.createdAt : lhsArea > rhsArea
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let imageFrame = CGRect(origin: .zero, size: proxy.size)
            ForEach(stackedClips) { clip in
                let frame = clip.rect.frame(in: imageFrame)
                let isHighlighted = clip.id == highlightedClipID
                if frame.width > 0, frame.height > 0 {
                    Button { onOpenClip(clip) } label: {
                        let box = RoundedRectangle(cornerRadius: 6)
                        box
                            .fill(isHighlighted ? Color.yellow.opacity(0.22) : Color.accentColor.opacity(0.05))
                            .overlay {
                                if isHighlighted {
                                    box.strokeBorder(.black.opacity(0.85), lineWidth: 4)
                                }
                                box.inset(by: isHighlighted ? 1 : 0)
                                    .strokeBorder(isHighlighted ? Color.yellow : Color.accentColor.opacity(0.65), lineWidth: isHighlighted ? 3 : 1)
                            }
                            .frame(width: frame.width, height: frame.height)
                            .contentShape(.interaction, box)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(clip.title ?? "Clip")
                    .accessibilityIdentifier("source-map-clip-\(clip.id)")
                    .accessibilityAddTraits(isHighlighted ? .isSelected : [])
                    .position(x: frame.midX, y: frame.midY)
                }
            }
        }
    }
}
