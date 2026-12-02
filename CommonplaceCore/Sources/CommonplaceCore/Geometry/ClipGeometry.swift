import CoreGraphics

public enum ClipGeometry {
    /// The image frame inside a letterboxed or pillarboxed view, in view coordinates.
    public static func aspectFitFrame(imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width.isFinite, imageSize.height.isFinite,
              imageSize.width > 0, imageSize.height > 0,
              bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0,
              bounds.minX.isFinite, bounds.minY.isFinite else {
            return .zero
        }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let width = imageSize.width * scale
        let height = imageSize.height * scale
        return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
    }

    /// Intersects a drag rectangle with the displayed image and normalizes the result.
    public static func normalizedRect(for dragRect: CGRect, in imageFrame: CGRect) -> NormalizedRect? {
        guard imageFrame.width > 0, imageFrame.height > 0 else { return nil }
        let rect = NormalizedRect(
            x: (dragRect.minX - imageFrame.minX) / imageFrame.width,
            y: (dragRect.minY - imageFrame.minY) / imageFrame.height,
            width: dragRect.width / imageFrame.width,
            height: dragRect.height / imageFrame.height
        )
        return rect.width > 0 && rect.height > 0 ? rect : nil
    }
}

extension NormalizedRect {
    /// Projects the crop onto a view or an upright image, with a top-left origin.
    public func frame(in imageFrame: CGRect) -> CGRect {
        CGRect(
            x: imageFrame.minX + x * imageFrame.width,
            y: imageFrame.minY + y * imageFrame.height,
            width: width * imageFrame.width,
            height: height * imageFrame.height
        )
    }

    public func pixelRect(width: Int, height: Int) -> CGRect? {
        guard self.width > 0, self.height > 0, width > 0, height > 0 else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let crop = frame(in: bounds).integral.intersection(bounds)
        return crop.isEmpty ? nil : crop
    }
}
