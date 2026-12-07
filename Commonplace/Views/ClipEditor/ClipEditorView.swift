import CommonplaceCore
import SwiftUI

/// Manual rectangle selection over the aspect-fit capture (design.md §7.6).
/// The selection is stored normalized, so it survives layout changes; all geometry comes from core.
struct ClipEditorView: View {
    let capture: Capture
    let onSaved: (Clip) -> Void
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var image: CGImage?
    @State private var selection: NormalizedRect?
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var imageSize: CGSize {
        CGSize(width: max(capture.pixelWidth, 1), height: max(capture.pixelHeight, 1))
    }

    private var canSave: Bool {
        guard let selection, !isSaving else { return false }
        return selection.width >= 0.02 && selection.height >= 0.02
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let bounds = CGRect(origin: .zero, size: proxy.size)
                let imageFrame = ClipGeometry.aspectFitFrame(imageSize: imageSize, in: bounds)
                ZStack(alignment: .topLeading) {
                    Color.black
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .frame(width: imageFrame.width, height: imageFrame.height)
                            .offset(x: imageFrame.minX, y: imageFrame.minY)
                    } else {
                        ProgressView().tint(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    SelectionOverlay(
                        selection: $selection,
                        bounds: bounds,
                        imageFrame: imageFrame
                    )
                }
            }
            .ignoresSafeArea(edges: .bottom)
            .overlay(alignment: .bottom) { hint }
            .navigationTitle("Lift a detail")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save clip") { Task { await save() } }.disabled(!canSave)
                    }
                }
            }
            .task(id: capture.imageFilename) {
                image = await DisplayImage.load(filename: capture.imageFilename, store: services.imageStore)
            }
            .alert(
                "Couldn't Save Clip",
                isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
                presenting: errorMessage
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { message in
                Text(message)
            }
        }
    }

    private var hint: some View {
        Text(selection == nil ? "Drag over the part you want to keep." : "Drag the box to move it, or a corner to resize.")
            .font(.footnote)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .padding(.bottom, 24)
            .allowsHitTesting(false)
    }

    private func save() async {
        guard let selection else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let clip = try await services.clipService.createClip(from: capture, rect: selection)
            dismiss()
            onSaved(clip)
        } catch ClipService.ServiceError.regionTooSmall {
            errorMessage = "Select a larger area."
        } catch {
            errorMessage = "The clip couldn't be saved."
        }
    }
}
