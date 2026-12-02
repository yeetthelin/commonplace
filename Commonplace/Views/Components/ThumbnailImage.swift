import SwiftUI

/// A stored thumbnail, filled to its frame. Shows a neutral placeholder while loading.
struct ThumbnailImage: View {
    let filename: String
    @Environment(AppServices.self) private var services
    @State private var image: CGImage?

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                if let image = image ?? services.thumbnails.cachedImage(filename: filename) {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.secondary)
                }
            }
            .clipped()
            .task(id: filename) {
                image = await services.thumbnails.image(filename: filename)
            }
    }
}
