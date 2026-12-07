#if DEBUG
import CommonplaceCore
import SwiftData
import SwiftUI
import UIKit

/// In-memory container plus a few drawn screenshots for `#Preview`s. Not the Phase 9 SeedData helper.
@MainActor
enum PreviewData {
    static func makeServices(seeded: Bool) -> AppServices {
        do {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("CommonplacePreview-\(UUID().uuidString)", isDirectory: true)
            let services = AppServices(
                container: try makeModelContainer(inMemory: true),
                imageStore: ImageStore(directory: directory),
                ocrService: PreviewRecognizer()
            )
            if seeded { try seed(services) }
            return services
        } catch {
            fatalError("Preview setup failed: \(error)")
        }
    }

    private static func seed(_ services: AppServices) throws {
        let context = services.container.mainContext
        let filed = try CollectionService(context: context).createCollection(name: "Receipts 2026")
        let references = try services.collections.createCollection(name: "Desk references")
        let samples: [(String, UIColor, Collection?)] = [
            ("Corner Café\nOat latte  $5.25\nTOTAL  $5.25", .systemBrown, filed),
            ("Bookshop\nNotebook  $12.00", .systemOrange, filed),
            ("Market\nFruit  $8.20", .systemGreen, filed),
            ("Oak desk\nCompact · 105 cm", .systemTeal, references),
            ("Walnut desk\nStandard · 120 cm", .systemBrown, references),
            ("Walnut desk chair\n$340 · Pickup only", .systemTeal, nil),
            ("The Memex Revisited\nAs we may think…", .systemIndigo, nil),
            ("Flight AA 1234\nGate B12 · 7:45 PM", .systemOrange, nil),
            ("Recipe: miso soup\n4 cups dashi", .systemGreen, nil)
        ]
        for (text, color, collection) in samples {
            try services.importService.importImage(data: screenshot(text: text, color: color), collection: collection)
        }
        try services.collections.addStandaloneNote(body: "Keep these for reimbursement.", to: filed)
        if let receipt = OrderingService.orderedItems(in: filed).first {
            try services.collections.setReason("Work expense", for: receipt)
            if let capture = receipt.capture {
                for (title, y) in [("Oat latte", 0.35), ("Total", 0.395)] {
                    let rect = NormalizedRect(x: 0.05, y: y, width: 0.68, height: 0.045)
                    let clip = Clip(capture: capture, rect: rect)
                    clip.title = title
                    context.insert(clip)
                }
                try context.save()
            }
        }
    }

    private static func screenshot(text: String, color: UIColor) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 390, height: 844)
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            UIColor.systemBackground.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size.width, height: 220))
            (text as NSString).draw(
                in: CGRect(x: 24, y: 260, width: size.width - 48, height: 400),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 30), .foregroundColor: UIColor.label]
            )
        }
    }
}

private struct PreviewRecognizer: TextRecognizing {
    func recognizeText(in image: CGImage) async throws -> String { "Preview text" }
}

extension View {
    @MainActor
    func previewEnvironment(seeded: Bool = true) -> some View {
        let services = PreviewData.makeServices(seeded: seeded)
        return environment(services).modelContainer(services.container)
    }
}
#endif
