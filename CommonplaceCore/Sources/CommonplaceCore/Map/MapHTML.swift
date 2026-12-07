import Foundation

/// Renders a `MapDocument` and its images into the self-contained Collection Map page.
public enum MapHTML {
    public enum MapError: Error, Equatable {
        case templateMissing
        case dataMissing
    }

    static let dataOpenTag = #"<script type="application/json" id="cp-data">"#

    /// `images` maps image keys to JPEG bytes.
    public static func render(document: MapDocument, images: [String: Data]) throws -> String {
        guard let url = Bundle.module.url(forResource: "MapTemplate", withExtension: "html"),
              let template = try? String(contentsOf: url, encoding: .utf8) else {
            throw MapError.templateMissing
        }
        let encodedImages = images.mapValues { $0.base64EncodedString() }
        return fill(template, with: [
            "TITLE": escapeHTML(document.collection.name),
            "DATA": try scriptSafeJSON(document),
            "IMAGES": try scriptSafeJSON(encodedImages)
        ])
    }

    /// Reads the embedded document back out of a rendered page (used by tests).
    static func extractDocument(fromHTML html: String) throws -> MapDocument {
        guard let start = html.range(of: dataOpenTag),
              let end = html.range(of: "</script>", range: start.upperBound..<html.endIndex) else {
            throw MapError.dataMissing
        }
        let json = Data(html[start.upperBound..<end.lowerBound].utf8)
        return try decoder.decode(MapDocument.self, from: json)
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// JSON that can sit inside a `<script>` element: `<` is escaped so text can never close the tag.
    private static func scriptSafeJSON(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let json = String(decoding: try encoder.encode(value), as: UTF8.self)
        return json.replacingOccurrences(of: "<", with: "\\u003c")
    }

    private static func escapeHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// Replaces `{{NAME}}` tokens in one pass, so inserted text is never scanned for tokens again.
    private static func fill(_ template: String, with values: [String: String]) -> String {
        var output = ""
        var rest = template[...]
        while let open = rest.range(of: "{{") {
            output += rest[..<open.lowerBound]
            guard let close = rest.range(of: "}}", range: open.upperBound..<rest.endIndex) else {
                rest = rest[open.lowerBound...]
                break
            }
            let name = String(rest[open.upperBound..<close.lowerBound])
            output += values[name] ?? String(rest[open.lowerBound..<close.upperBound])
            rest = rest[close.upperBound...]
        }
        return output + rest
    }
}
