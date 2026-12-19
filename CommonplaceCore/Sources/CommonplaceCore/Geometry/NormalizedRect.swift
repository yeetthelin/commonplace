/// A region in upright image space with its origin at the top left.
public struct NormalizedRect: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    /// The smallest clip allowed, as a fraction of each image dimension.
    static let minimumSide = 0.02

    public var meetsMinimumSize: Bool {
        width >= Self.minimumSide && height >= Self.minimumSide
    }

    /// Intersects the input rectangle with the unit square.
    public init(x: Double, y: Double, width: Double, height: Double) {
        guard x.isFinite, y.isFinite, width.isFinite, height.isFinite else {
            self.x = 0
            self.y = 0
            self.width = 0
            self.height = 0
            return
        }

        self.x = min(max(x, 0), 1)
        self.y = min(max(y, 0), 1)
        self.width = min(max(width + min(x, 0), 0), 1 - self.x)
        self.height = min(max(height + min(y, 0), 0), 1 - self.y)
    }
}
