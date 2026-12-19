import CoreGraphics

/// View-space math for the Clip Editor's selection rectangle. Every result stays inside the image frame,
/// so `ClipGeometry.normalizedRect(for:in:)` can convert it directly.
public enum SelectionGeometry {
    public enum Corner: CaseIterable, Sendable {
        case topLeading, topTrailing, bottomLeading, bottomTrailing

        /// This corner's position on `rect`.
        public func point(of rect: CGRect) -> CGPoint {
            switch self {
            case .topLeading: CGPoint(x: rect.minX, y: rect.minY)
            case .topTrailing: CGPoint(x: rect.maxX, y: rect.minY)
            case .bottomLeading: CGPoint(x: rect.minX, y: rect.maxY)
            case .bottomTrailing: CGPoint(x: rect.maxX, y: rect.maxY)
            }
        }

        var opposite: Corner {
            switch self {
            case .topLeading: .bottomTrailing
            case .topTrailing: .bottomLeading
            case .bottomLeading: .topTrailing
            case .bottomTrailing: .topLeading
            }
        }
    }

    /// The smallest selection ClipService accepts (`NormalizedRect.minimumSide`).
    static func minimumSize(in imageFrame: CGRect) -> CGSize {
        CGSize(
            width: imageFrame.width * NormalizedRect.minimumSide,
            height: imageFrame.height * NormalizedRect.minimumSide
        )
    }

    /// A rectangle drawn from `start` to `end`, in any direction, clamped to the image.
    public static func drawn(from start: CGPoint, to end: CGPoint, in imageFrame: CGRect) -> CGRect {
        let a = clamp(start, to: imageFrame)
        let b = clamp(end, to: imageFrame)
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// The rectangle translated by `offset`, keeping its size and staying inside the image.
    public static func moved(_ rect: CGRect, by offset: CGSize, in imageFrame: CGRect) -> CGRect {
        let width = min(rect.width, imageFrame.width)
        let height = min(rect.height, imageFrame.height)
        let x = min(max(rect.minX + offset.width, imageFrame.minX), imageFrame.maxX - width)
        let y = min(max(rect.minY + offset.height, imageFrame.minY), imageFrame.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// Drags one corner to `point` while the opposite corner stays put. The corner cannot cross the
    /// anchor or shrink the selection below `minimumSize(in:)`.
    public static func resized(_ rect: CGRect, corner: Corner, to point: CGPoint, in imageFrame: CGRect) -> CGRect {
        let anchor = corner.opposite.point(of: rect)
        let minSize = minimumSize(in: imageFrame)
        let target = clamp(point, to: imageFrame)
        let x: CGFloat
        let y: CGFloat
        switch corner {
        case .topLeading, .bottomLeading: x = min(target.x, anchor.x - minSize.width)
        case .topTrailing, .bottomTrailing: x = max(target.x, anchor.x + minSize.width)
        }
        switch corner {
        case .topLeading, .topTrailing: y = min(target.y, anchor.y - minSize.height)
        case .bottomLeading, .bottomTrailing: y = max(target.y, anchor.y + minSize.height)
        }
        return drawn(from: anchor, to: CGPoint(x: x, y: y), in: imageFrame)
    }

    /// The corner whose handle is within `tolerance` points of `point`, nearest first.
    public static func corner(near point: CGPoint, of rect: CGRect, tolerance: CGFloat) -> Corner? {
        Corner.allCases
            .map { ($0, hypot($0.point(of: rect).x - point.x, $0.point(of: rect).y - point.y)) }
            .filter { $0.1 <= tolerance }
            .min { $0.1 < $1.1 }?
            .0
    }

    private static func clamp(_ point: CGPoint, to frame: CGRect) -> CGPoint {
        CGPoint(x: min(max(point.x, frame.minX), frame.maxX), y: min(max(point.y, frame.minY), frame.maxY))
    }
}
