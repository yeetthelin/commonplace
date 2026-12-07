import CommonplaceCore
import SwiftUI

/// The capture at display resolution. Downsampled with ImageIO so long screenshots don't exhaust memory.
struct CaptureImageView: View {
    let capture: Capture
    @Environment(AppServices.self) private var services
    @State private var image: CGImage?
    @State private var failed = false

    private var aspectRatio: CGFloat {
        guard capture.pixelHeight > 0 else { return 3 / 4 }
        return CGFloat(capture.pixelWidth) / CGFloat(capture.pixelHeight)
    }

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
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
        .accessibilityLabel(capture.title ?? "Screenshot")
        .task(id: capture.imageFilename) { await load() }
    }

    private func load() async {
        image = await DisplayImage.load(filename: capture.imageFilename, store: services.imageStore)
        failed = image == nil
    }
}
