import Foundation

public class PDField {
    public let name: String
    public private(set) var value: String
    public private(set) var isReadOnly: Bool

    public init(name: String, value: String = "") {
        self.name = name
        self.value = value
        self.isReadOnly = false
    }

    public func setValue(_ value: String) {
        self.value = value
    }

    public func setReadOnly(_ readOnly: Bool) {
        self.isReadOnly = readOnly
    }
}

public final class PDTextField: PDField {}

public class PDButton: PDField {}

public final class PDCheckBox: PDButton {
    public private(set) var isChecked = false

    public func check() {
        isChecked = true
        setValue("Yes")
    }

    public func unCheck() {
        isChecked = false
        setValue("Off")
    }
}

public final class PDRadioButton: PDButton {}

public class PDChoice: PDField {
    public private(set) var selectedOptionsIndex: [Int] = []

    public func setSelectedOptionsIndex(_ indexes: [Int]) {
        selectedOptionsIndex = indexes
    }
}

public final class PDListBox: PDChoice {}
public final class PDComboBox: PDChoice {}

public final class PDAcroForm {
    private var fields: [String: PDField] = [:]

    public init() {}

    public func addField(_ field: PDField) {
        fields[field.name] = field
    }

    public func getField(_ name: String) -> PDField? {
        if let field = fields[name] {
            return field
        }
        let field = PDTextField(name: name)
        fields[name] = field
        return field
    }

    public var allFields: [PDField] {
        fields.values.sorted { $0.name < $1.name }
    }
}

public struct AccessPermission: Equatable, Sendable {
    public var canPrint: Bool
    public var canModify: Bool
    public var canExtractContent: Bool

    public init(canPrint: Bool = true, canModify: Bool = true, canExtractContent: Bool = true) {
        self.canPrint = canPrint
        self.canModify = canModify
        self.canExtractContent = canExtractContent
    }
}

public struct StandardProtectionPolicy: Equatable, Sendable {
    public let ownerPassword: String
    public let userPassword: String
    public let permissions: AccessPermission
    public var encryptionKeyLength: Int

    public init(ownerPassword: String, userPassword: String, permissions: AccessPermission) {
        self.ownerPassword = ownerPassword
        self.userPassword = userPassword
        self.permissions = permissions
        self.encryptionKeyLength = 128
    }

    public mutating func setEncryptionKeyLength(_ length: Int) {
        encryptionKeyLength = length
    }
}

public enum ImageType: Sendable {
    case rgb
    case argb
    case gray
}

public final class PDImageXObject {
    public let data: Data
    public let contentType: String

    public init(data: Data, contentType: String) {
        self.data = data
        self.contentType = contentType
    }
}

public enum JPEGFactory {
    public static func createFromStream(_ document: PDDocument, _ inputStream: InputStream) throws -> PDImageXObject {
        let data = try readAll(inputStream)
        return PDImageXObject(data: data, contentType: "image/jpeg")
    }
}

public enum LosslessFactory {
    public static func createFromData(_ document: PDDocument, _ data: Data) -> PDImageXObject {
        PDImageXObject(data: data, contentType: "image/png")
    }
}

public final class PDFRenderer {
    private let document: PDDocument

    public init(_ document: PDDocument) {
        self.document = document
    }

    public func renderImage(_ pageIndex: Int, scale: Double = 1, imageType: ImageType = .rgb) throws -> Data {
        _ = try document.page(at: pageIndex)
        throw PDFBoxError.unsupportedFeature("Rendering requires the CoreGraphics renderer milestone.")
    }
}

private func readAll(_ inputStream: InputStream) throws -> Data {
    inputStream.open()
    defer { inputStream.close() }

    var data = Data()
    let bufferSize = 16 * 1024
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
    defer { buffer.deallocate() }

    while inputStream.hasBytesAvailable {
        let count = inputStream.read(buffer, maxLength: bufferSize)
        if count < 0 {
            throw inputStream.streamError ?? PDFBoxError.malformedPDF("Unable to read image stream.")
        }
        if count == 0 {
            break
        }
        data.append(buffer, count: count)
    }
    return data
}
