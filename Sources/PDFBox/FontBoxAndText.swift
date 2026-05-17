import Foundation

open class PDFont {
    public let name: String
    let resourceName: String

    public init(name: String, resourceName: String = "F1") {
        self.name = name
        self.resourceName = resourceName
    }
}

public final class PDType1Font: PDFont {
    public static let helvetica = PDType1Font(name: "Helvetica")
    public static let HELVETICA = PDType1Font.helvetica
    public static let timesRoman = PDType1Font(name: "Times-Roman")
    public static let courier = PDType1Font(name: "Courier")

    public override init(name: String, resourceName: String = "F1") {
        super.init(name: name, resourceName: resourceName)
    }
}

public final class PDType0Font: PDFont {
    public static func load(_ document: PDDocument, _ data: Data, name: String = "EmbeddedFont") throws -> PDType0Font {
        PDType0Font(name: name)
    }

    public static func load(_ document: PDDocument, _ inputStream: InputStream, name: String = "EmbeddedFont") throws -> PDType0Font {
        inputStream.open()
        defer { inputStream.close() }
        return PDType0Font(name: name)
    }
}

public struct AFMFontMetrics: Equatable {
    public let fontName: String
    public let fullName: String?
    public let familyName: String?
    public let characterWidths: [String: Double]
}

public enum AFMParser {
    public static func parse(_ text: String) -> AFMFontMetrics {
        var fontName = ""
        var fullName: String?
        var familyName: String?
        var widths: [String: Double] = [:]

        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard let first = parts.first else {
                continue
            }
            switch first {
            case "FontName":
                fontName = parts.dropFirst().joined(separator: " ")
            case "FullName":
                fullName = parts.dropFirst().joined(separator: " ")
            case "FamilyName":
                familyName = parts.dropFirst().joined(separator: " ")
            case "C":
                let fields = line.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
                var width: Double?
                var name: String?
                for field in fields {
                    if field.hasPrefix("WX ") {
                        width = Double(field.dropFirst(3).trimmingCharacters(in: .whitespaces))
                    } else if field.hasPrefix("N ") {
                        name = String(field.dropFirst(2).trimmingCharacters(in: .whitespaces))
                    }
                }
                if let width, let name {
                    widths[name] = width
                }
            default:
                continue
            }
        }

        return AFMFontMetrics(fontName: fontName, fullName: fullName, familyName: familyName, characterWidths: widths)
    }
}

public struct CMap: Equatable {
    public let name: String
    public let writingMode: Int
}

public enum CMapParser {
    public static func parse(name: String, data: Data) -> CMap {
        let text = String(decoding: data, as: UTF8.self)
        let writingMode = text.contains("/WMode 1") ? 1 : 0
        return CMap(name: name, writingMode: writingMode)
    }
}

public final class PDFTextStripper {
    public init() {}

    public func getText(_ document: PDDocument) throws -> String {
        let source: String
        if let data = document.sourceData {
            source = String(decoding: data, as: UTF8.self)
        } else {
            source = String(decoding: try document.dataRepresentation(), as: UTF8.self)
        }

        let streams = PDFParser.extractStreams(from: source)
        let text = streams.flatMap(Self.extractLiteralStrings(from:)).joined(separator: "\n")
        return text.isEmpty ? Self.extractLiteralStrings(from: source).joined(separator: "\n") : text
    }

    static func extractLiteralStrings(from text: String) -> [String] {
        var strings: [String] = []
        var index = text.startIndex

        while index < text.endIndex {
            guard text[index] == "(" else {
                index = text.index(after: index)
                continue
            }

            var current = ""
            var depth = 1
            index = text.index(after: index)

            while index < text.endIndex, depth > 0 {
                let character = text[index]
                if character == "\\" {
                    let nextIndex = text.index(after: index)
                    guard nextIndex < text.endIndex else {
                        break
                    }
                    let escaped = text[nextIndex]
                    switch escaped {
                    case "n":
                        current.append("\n")
                    case "r":
                        current.append("\r")
                    case "t":
                        current.append("\t")
                    case "b":
                        current.append("\u{08}")
                    case "f":
                        current.append("\u{0C}")
                    default:
                        current.append(escaped)
                    }
                    index = text.index(after: nextIndex)
                    continue
                }
                if character == "(" {
                    depth += 1
                    current.append(character)
                } else if character == ")" {
                    depth -= 1
                    if depth > 0 {
                        current.append(character)
                    }
                } else {
                    current.append(character)
                }
                index = text.index(after: index)
            }

            if !current.isEmpty {
                strings.append(current)
            }
        }

        return strings
    }
}
