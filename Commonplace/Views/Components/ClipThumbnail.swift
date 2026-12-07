import CommonplaceCore
import SwiftUI

/// A clip's cropped region, from ClipService's in-memory thumbnail cache.
struct ClipThumbnail: View {
    let clip: Clip
    var maxPixelSize = 320
    @Environment(AppServices.self) private var services
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
            } else {
                Image(systemName: "crop").foregroundStyle(.secondary)
            }
        }
        .task(id: clip.id) { image = try? services.clipService.thumbnail(for: clip, maxPixelSize: maxPixelSize) }
    }
}
