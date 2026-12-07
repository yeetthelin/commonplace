import CommonplaceCore
import SwiftUI

/// Dims everything outside the selection and turns drags into draw / move / resize.
/// Drags start: on a corner handle → resize; inside the box → move; elsewhere → draw a new box.
struct SelectionOverlay: View {
    @Binding var selection: NormalizedRect?
    let bounds: CGRect
    let imageFrame: CGRect

    private enum Mode {
        case draw
        case move(CGRect)
        case resize(SelectionGeometry.Corner, CGRect)
    }

    @State private var mode: Mode?
    private static let handleTolerance: CGFloat = 28

    /// The selection in view coordinates, if any.
    private var selectionFrame: CGRect? {
        selection?.frame(in: imageFrame)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let frame = selectionFrame {
                Path { path in
                    path.addRect(bounds)
                    path.addRect(frame)
                }
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))

                Rectangle()
                    .strokeBorder(.white, lineWidth: 2)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)

                ForEach(SelectionGeometry.Corner.allCases, id: \.self) { corner in
                    Circle()
                        .fill(.white)
                        .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2))
                        .frame(width: 18, height: 18)
                        .position(corner.point(of: frame))
                }
            }
        }
        .frame(width: bounds.width, height: bounds.height)
        .contentShape(Rectangle())
        .gesture(dragGesture)
        .accessibilityElement()
        .accessibilityLabel("Selection area")
        .accessibilityHint("Drag to select the part of the screenshot to keep.")
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .local)
            .onChanged { value in
                if mode == nil { mode = startMode(at: value.startLocation) }
                let rect: CGRect
                switch mode {
                case .move(let original):
                    rect = SelectionGeometry.moved(original, by: value.translation, in: imageFrame)
                case .resize(let corner, let original):
                    rect = SelectionGeometry.resized(original, corner: corner, to: value.location, in: imageFrame)
                case .draw, nil:
                    rect = SelectionGeometry.drawn(from: value.startLocation, to: value.location, in: imageFrame)
                }
                selection = ClipGeometry.normalizedRect(for: rect, in: imageFrame)
            }
            .onEnded { _ in mode = nil }
    }

    private func startMode(at location: CGPoint) -> Mode {
        guard let frame = selectionFrame else { return .draw }
        if let corner = SelectionGeometry.corner(near: location, of: frame, tolerance: Self.handleTolerance) {
            return .resize(corner, frame)
        }
        return frame.contains(location) ? .move(frame) : .draw
    }
}
