import Foundation

public final class PDDocument {
    private var closed = false
    private var loadedData: Data?
    private var protectionPolicy: StandardProtectionPolicy?

    public private(set) var pages: [PDPage]
    public let documentCatalog: PDDocumentCatalog

    public init() {
        self.pages = []
        self.documentCatalog = PDDocumentCatalog()
    }

    private init(loadedData: Data, pages: [PDPage]) {
        self.loadedData = loadedData
        self.pages = pages
        self.documentCatalog = PDDocumentCatalog()
    }

    public static func load(_ data: Data) throws -> PDDocument {
        let pages = PDFParser.parsePages(from: data)
        return PDDocument(loadedData: data, pages: pages.isEmpty ? [PDPage()] : pages)
    }

    public static func load(_ url: URL) throws -> PDDocument {
        try load(Data(contentsOf: url))
    }

    public static func load(_ inputStream: InputStream) throws -> PDDocument {
        inputStream.open()
        defer { inputStream.close() }

        var data = Data()
        let bufferSize = 16 * 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }

        while inputStream.hasBytesAvailable {
            let read = inputStream.read(buffer, maxLength: bufferSize)
            if read < 0 {
                throw inputStream.streamError ?? PDFBoxError.malformedPDF("Unable to read stream.")
            }
            if read == 0 {
                break
            }
            data.append(buffer, count: read)
        }

        return try load(data)
    }

    public func addPage(_ page: PDPage) {
        pages.append(page)
    }

    public func page(at index: Int) throws -> PDPage {
        guard pages.indices.contains(index) else {
            throw PDFBoxError.invalidPageIndex(index)
        }
        return pages[index]
    }

    public func save(_ path: String) throws {
        try save(URL(fileURLWithPath: path))
    }

    public func save(_ url: URL) throws {
        guard !closed else {
            throw PDFBoxError.documentClosed
        }
        let data = try PDFWriter(document: self).write()
        try data.write(to: url)
    }

    public func dataRepresentation() throws -> Data {
        guard !closed else {
            throw PDFBoxError.documentClosed
        }
        return try PDFWriter(document: self).write()
    }

    public func close() {
        closed = true
    }

    public func protect(_ policy: StandardProtectionPolicy) throws {
        protectionPolicy = policy
        throw PDFBoxError.unsupportedFeature("Encrypted output requires the security handler milestone.")
    }

    var sourceData: Data? {
        loadedData
    }
}

public final class PDPage {
    public var mediaBox: PDRectangle
    var contentData = Data()

    public init(mediaBox: PDRectangle = .letter) {
        self.mediaBox = mediaBox
    }
}

public struct PDRectangle: Equatable, Sendable {
    public let lowerLeftX: Double
    public let lowerLeftY: Double
    public let width: Double
    public let height: Double

    public init(lowerLeftX: Double = 0, lowerLeftY: Double = 0, width: Double, height: Double) {
        self.lowerLeftX = lowerLeftX
        self.lowerLeftY = lowerLeftY
        self.width = width
        self.height = height
    }

    public static let letter = PDRectangle(width: 612, height: 792)
    public static let a4 = PDRectangle(width: 595, height: 842)

    var mediaBoxObject: COSObject {
        .array([
            .real(lowerLeftX),
            .real(lowerLeftY),
            .real(lowerLeftX + width),
            .real(lowerLeftY + height)
        ])
    }
}

public final class PDDocumentCatalog {
    private let acroForm = PDAcroForm()

    public init() {}

    public func getAcroForm() -> PDAcroForm {
        acroForm
    }
}

public final class PDPageContentStream {
    public enum AppendMode {
        case overwrite
        case append
        case prepend
    }

    private let page: PDPage
    private var buffer = ""
    private var isClosed = false

    public init(_ document: PDDocument, _ page: PDPage, appendMode: AppendMode = .overwrite, compress: Bool = true) {
        self.page = page
        if appendMode == .append {
            self.buffer = String(decoding: page.contentData, as: UTF8.self)
        }
    }

    public func beginText() {
        append("BT")
    }

    public func endText() {
        append("ET")
    }

    public func setFont(_ font: PDFont, _ size: Double) {
        append("/\(font.resourceName) \(PDFSyntax.formatNumber(size)) Tf")
    }

    public func newLineAtOffset(_ x: Double, _ y: Double) {
        append("\(PDFSyntax.formatNumber(x)) \(PDFSyntax.formatNumber(y)) Td")
    }

    public func showText(_ text: String) {
        append("(\(PDFSyntax.escapeLiteralString(text))) Tj")
    }

    public func setNonStrokingColor(_ red: Int, _ green: Int, _ blue: Int) {
        setNonStrokingColor(Double(red) / 255, Double(green) / 255, Double(blue) / 255)
    }

    public func setNonStrokingColor(_ red: Double, _ green: Double, _ blue: Double) {
        append("\(PDFSyntax.formatNumber(red)) \(PDFSyntax.formatNumber(green)) \(PDFSyntax.formatNumber(blue)) rg")
    }

    public func setNonStrokingColor(_ gray: Double) {
        append("\(PDFSyntax.formatNumber(gray)) g")
    }

    public func setStrokingColor(_ red: Double, _ green: Double, _ blue: Double) {
        append("\(PDFSyntax.formatNumber(red)) \(PDFSyntax.formatNumber(green)) \(PDFSyntax.formatNumber(blue)) RG")
    }

    public func setStrokingColor(_ gray: Double) {
        append("\(PDFSyntax.formatNumber(gray)) G")
    }

    public func addRect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) {
        append("\(PDFSyntax.formatNumber(x)) \(PDFSyntax.formatNumber(y)) \(PDFSyntax.formatNumber(width)) \(PDFSyntax.formatNumber(height)) re")
    }

    public func fill() {
        append("f")
    }

    public func drawImage(_ image: PDImageXObject, _ x: Double, _ y: Double) throws {
        throw PDFBoxError.unsupportedFeature("Image drawing is not implemented in the first native Swift port.")
    }

    public func close() {
        guard !isClosed else {
            return
        }
        isClosed = true
        page.contentData = Data(buffer.utf8)
    }

    private func append(_ operatorText: String) {
        if !buffer.isEmpty {
            buffer.append("\n")
        }
        buffer.append(operatorText)
    }
}

struct PDFWriter {
    let document: PDDocument

    func write() throws -> Data {
        var objects: [String] = []
        let catalogID = append("<< /Type /Catalog /Pages 2 0 R >>", to: &objects)
        let pageIDsStart = 3
        let fontObjectNumber = pageIDsStart + document.pages.count
        let firstContentObjectNumber = fontObjectNumber + 1

        let kids = document.pages.indices
            .map { "\(pageIDsStart + $0) 0 R" }
            .joined(separator: " ")
        append("<< /Type /Pages /Kids [\(kids)] /Count \(document.pages.count) >>", to: &objects)

        for index in document.pages.indices {
            let page = document.pages[index]
            let contentObjectNumber = firstContentObjectNumber + index
            let dictionary = COSDictionary([
                .type: .name(.page),
                .parent: .indirect(COSObjectKey(objectNumber: 2)),
                .mediaBox: page.mediaBox.mediaBoxObject,
                .resources: .dictionary(COSDictionary([
                    .font: .dictionary(COSDictionary([
                        COSName("F1"): .indirect(COSObjectKey(objectNumber: fontObjectNumber))
                    ]))
                ])),
                .contents: .indirect(COSObjectKey(objectNumber: contentObjectNumber))
            ])
            append(dictionary.cosDescription, to: &objects)
        }

        append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>", to: &objects)

        for page in document.pages {
            let stream = String(decoding: page.contentData, as: UTF8.self)
            let escapedLength = Data(stream.utf8).count
            append("<< /Length \(escapedLength) >>\nstream\n\(stream)\nendstream", to: &objects)
        }

        var output = "%PDF-1.4\n%\u{00E2}\u{00E3}\u{00CF}\u{00D3}\n"
        var offsets = [0]
        for (index, object) in objects.enumerated() {
            offsets.append(Data(output.utf8).count)
            output += "\(index + 1) 0 obj\n\(object)\nendobj\n"
        }

        let xrefOffset = Data(output.utf8).count
        output += "xref\n0 \(objects.count + 1)\n"
        output += "0000000000 65535 f \n"
        for offset in offsets.dropFirst() {
            output += String(format: "%010d 00000 n \n", offset)
        }
        output += "trailer\n<< /Size \(objects.count + 1) /Root \(catalogID) 0 R >>\n"
        output += "startxref\n\(xrefOffset)\n%%EOF\n"
        return Data(output.utf8)
    }

    @discardableResult
    private func append(_ object: String, to objects: inout [String]) -> Int {
        objects.append(object)
        return objects.count
    }
}

enum PDFParser {
    static func parsePages(from data: Data) -> [PDPage] {
        let text = String(decoding: data, as: UTF8.self)
        let pageCount = max(1, text.components(separatedBy: "/Type /Page").count - text.components(separatedBy: "/Type /Pages").count)
        let streams = extractStreams(from: text)
        return (0..<pageCount).map { index in
            let page = PDPage()
            if streams.indices.contains(index) {
                page.contentData = Data(streams[index].utf8)
            }
            return page
        }
    }

    static func extractStreams(from text: String) -> [String] {
        var streams: [String] = []
        var searchStart = text.startIndex
        while let streamRange = text.range(of: "stream", range: searchStart..<text.endIndex),
              let endRange = text.range(of: "endstream", range: streamRange.upperBound..<text.endIndex) {
            var contentStart = streamRange.upperBound
            if contentStart < text.endIndex, text[contentStart] == "\r" {
                contentStart = text.index(after: contentStart)
            }
            if contentStart < text.endIndex, text[contentStart] == "\n" {
                contentStart = text.index(after: contentStart)
            }
            var contentEnd = endRange.lowerBound
            if contentEnd > contentStart, text[text.index(before: contentEnd)] == "\n" {
                contentEnd = text.index(before: contentEnd)
            }
            if contentEnd > contentStart, text[text.index(before: contentEnd)] == "\r" {
                contentEnd = text.index(before: contentEnd)
            }
            streams.append(String(text[contentStart..<contentEnd]))
            searchStart = endRange.upperBound
        }
        return streams
    }
}
