import CoreGraphics
import Foundation
import Vision

public protocol TextRecognizing: Sendable {
    func recognizeText(in image: CGImage) async throws -> String
}

public struct OCRService: TextRecognizing {
    public init() {}

    public func recognizeText(in image: CGImage) async throws -> String {
        try await Task.detached(priority: .utility) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            try VNImageRequestHandler(cgImage: image, orientation: .up).perform([request])
            return (request.results ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
        }.value
    }
}
