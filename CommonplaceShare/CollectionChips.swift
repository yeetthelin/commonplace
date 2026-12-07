import SwiftUI

/// Multi-select collection chips plus a "New collection" chip, wrapped onto as many rows as needed.
struct CollectionChips: View {
    let options: [ShareModel.CollectionOption]
    let selected: Set<UUID>
    let onToggle: (ShareModel.CollectionOption) -> Void
    let onNew: () -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(options) { option in
                chip(option)
            }
            Button(action: onNew) {
                Label("New collection", systemImage: "plus")
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .overlay(Capsule().strokeBorder(.tint))
            }
        }
        .buttonStyle(.borderless)
    }

    private func chip(_ option: ShareModel.CollectionOption) -> some View {
        let isOn = selected.contains(option.id)
        return Button { onToggle(option) } label: {
            Label(option.name, systemImage: isOn ? "checkmark" : "circle")
                .labelStyle(ChipLabelStyle(showsIcon: isOn))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .background(Capsule().fill(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary)))
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct ChipLabelStyle: LabelStyle {
    let showsIcon: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            if showsIcon { configuration.icon.imageScale(.small) }
            configuration.title
        }
    }
}

/// Left-aligned wrapping layout. Subviews wider than the row are narrowed to fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(width: bounds.width, subviews: subviews).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            usedWidth = max(usedWidth, x - spacing)
        }
        return (frames, CGSize(width: usedWidth, height: y + rowHeight))
    }
}
