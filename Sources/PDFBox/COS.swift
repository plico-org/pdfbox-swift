import Foundation

public protocol COSObjectConvertible {
    var cosDescription: String { get }
}

public enum COSObject: Equatable, COSObjectConvertible {
    case null
    case boolean(Bool)
    case integer(Int)
    case real(Double)
    case name(COSName)
    case string(String)
    case hexString(String)
    case array([COSObject])
    case dictionary(COSDictionary)
    case indirect(COSObjectKey)

    public var cosDescription: String {
        switch self {
        case .null:
            return "null"
        case let .boolean(value):
            return value ? "true" : "false"
        case let .integer(value):
            return "\(value)"
        case let .real(value):
            return PDFSyntax.formatNumber(value)
        case let .name(name):
            return name.cosDescription
        case let .string(value):
            return "(\(PDFSyntax.escapeLiteralString(value)))"
        case let .hexString(value):
            return "<\(value)>"
        case let .array(values):
            return "[ " + values.map(\.cosDescription).joined(separator: " ") + " ]"
        case let .dictionary(dictionary):
            return dictionary.cosDescription
        case let .indirect(key):
            return "\(key.objectNumber) \(key.generationNumber) R"
        }
    }

    public var pdfScalarInt: Int? {
        switch self {
        case let .integer(n): return n
        case let .real(n): return Int(exactly: n)
        default: return nil
        }
    }

    public static func pdfScalarInt(from string: String) -> Int? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let n = Int(trimmed) { return n }
        guard let d = Double(trimmed), d.isFinite else { return nil }
        return Int(exactly: d)
    }

    public var referenceValue: COSObjectKey? {
        guard case let .indirect(key) = self else { return nil }
        return key
    }

    public var nameValue: String? {
        guard case let .name(name) = self else { return nil }
        return name.rawValue
    }

    public var arrayValue: [COSObject]? {
        guard case let .array(values) = self else { return nil }
        return values
    }

    public var intValue: Int? {
        guard case let .integer(n) = self else { return nil }
        return n
    }
}

public struct COSObjectKey: Hashable, Sendable {
    public let objectNumber: Int
    public let generationNumber: Int

    public init(objectNumber: Int, generationNumber: Int = 0) {
        self.objectNumber = objectNumber
        self.generationNumber = generationNumber
    }
}

public struct COSName: Hashable, Sendable, COSObjectConvertible, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: StringLiteralType) {
        self.init(value)
    }

    public var cosDescription: String {
        "/" + PDFSyntax.escapeName(rawValue)
    }

    public static let type: COSName = "Type"
    public static let catalog: COSName = "Catalog"
    public static let pages: COSName = "Pages"
    public static let page: COSName = "Page"
    public static let kids: COSName = "Kids"
    public static let count: COSName = "Count"
    public static let mediaBox: COSName = "MediaBox"
    public static let contents: COSName = "Contents"
    public static let resources: COSName = "Resources"
    public static let length: COSName = "Length"
    public static let font: COSName = "Font"
    public static let subtype: COSName = "Subtype"
    public static let baseFont: COSName = "BaseFont"
    public static let encoding: COSName = "Encoding"
    public static let parent: COSName = "Parent"
    public static let root: COSName = "Root"
}

public struct COSDictionary: Equatable, COSObjectConvertible {
    private var storage: [COSName: COSObject]

    public init(_ storage: [COSName: COSObject] = [:]) {
        self.storage = storage
    }

    public init(_ storage: [String: COSObject]) {
        self.storage = Dictionary(uniqueKeysWithValues: storage.map { (COSName($0.key), $0.value) })
    }

    public subscript(_ name: COSName) -> COSObject? {
        get { storage[name] }
        set { storage[name] = newValue }
    }

    public subscript(_ name: String) -> COSObject? {
        get { storage[COSName(name)] }
        set { storage[COSName(name)] = newValue }
    }

    public var keys: Dictionary<COSName, COSObject>.Keys {
        storage.keys
    }

    public mutating func removeValue(forKey name: COSName) {
        storage.removeValue(forKey: name)
    }

    public mutating func removeValue(forKey name: String) {
        storage.removeValue(forKey: COSName(name))
    }

    public func forEach(_ body: (COSName, COSObject) throws -> Void) rethrows {
        try storage.forEach { try body($0.key, $0.value) }
    }

    public var cosDescription: String {
        let body = storage
            .sorted { $0.key.rawValue < $1.key.rawValue }
            .map { "\($0.key.cosDescription) \($0.value.cosDescription)" }
            .joined(separator: "\n")
        return "<<\n\(body)\n>>"
    }
}

public enum PDFSyntax {
    public static func formatNumber(_ value: Double) -> String {
        if value.rounded() == value {
            return "\(Int(value))"
        }
        var text = String(format: "%.6f", value)
        while text.last == "0" {
            text.removeLast()
        }
        if text.last == "." {
            text.removeLast()
        }
        return text
    }

    public static func escapeLiteralString(_ value: String) -> String {
        var escaped = ""
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x08: escaped += "\\b"
            case 0x09: escaped += "\\t"
            case 0x0A: escaped += "\\n"
            case 0x0C: escaped += "\\f"
            case 0x0D: escaped += "\\r"
            case 0x28: escaped += "\\("
            case 0x29: escaped += "\\)"
            case 0x5C: escaped += "\\\\"
            case 0x20...0x7E: escaped.unicodeScalars.append(scalar)
            case 0x00...0xFF: escaped += String(format: "\\%03o", scalar.value)
            default: escaped.unicodeScalars.append(scalar)
            }
        }
        return escaped
    }

    public static func escapeName(_ value: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_+.")
        var output = ""
        for scalar in value.unicodeScalars {
            if allowed.contains(scalar) {
                output.unicodeScalars.append(scalar)
            } else {
                output += "#"
                output += String(format: "%02X", scalar.value)
            }
        }
        return output
    }
}
