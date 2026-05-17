import XCTest
@testable import PDFBox

final class PDFBoxTests: XCTestCase {
    override func setUp() {
        super.setUp()
        PDFBoxResourceLoader.initialize()
        PDFBoxConfig.setFontLoadLevel(.minimum)
        PDFBoxConfig.setDebugLoggingEnabled(false)
    }

    func testResourceLoaderFindsAndroidStylePaths() throws {
        XCTAssertTrue(PDFBoxResourceLoader.isReady)

        let afm = try PDFBoxResourceLoader.string(forResource: "com/tom_roush/pdfbox/resources/afm/Helvetica.afm")
        XCTAssertTrue(afm.contains("FontName Helvetica"))

        let cmapData = try PDFBoxResourceLoader.data(forResource: "com/tom_roush/fontbox/resources/cmap/Identity-H")
        let cmap = CMapParser.parse(name: "Identity-H", data: cmapData)
        XCTAssertEqual(cmap.name, "Identity-H")
        XCTAssertEqual(cmap.writingMode, 0)
    }

    func testConfigMirrorsAndroidDefaults() {
        XCTAssertEqual(PDFBoxConfig.getFontLoadLevel(), .minimum)
        XCTAssertFalse(PDFBoxConfig.isDebugEnabled())

        PDFBoxConfig.setFontLoadLevel(.full)
        PDFBoxConfig.setDebugLoggingEnabled(true)

        XCTAssertEqual(PDFBoxConfig.getFontLoadLevel(), .full)
        XCTAssertTrue(PDFBoxConfig.isDebugEnabled())
    }

    func testCOSObjectsSerializeToPDFSyntax() {
        let dictionary = COSDictionary([
            .type: .name(.page),
            .mediaBox: .array([.integer(0), .integer(0), .integer(612), .integer(792)])
        ])

        XCTAssertTrue(dictionary.cosDescription.contains("/Type /Page"))
        XCTAssertTrue(dictionary.cosDescription.contains("/MediaBox"))
        XCTAssertEqual(dictionary[.mediaBox], .array([.integer(0), .integer(0), .integer(612), .integer(792)]))
    }

    func testFiltersRoundTripCommonEncodings() throws {
        let original = Data("Hello PDFBox Swift".utf8)

        for filter in [ASCIIHexFilter(), ASCII85Filter(), RunLengthFilter()] as [PDFFilter] {
            let encoded = try filter.encode(original)
            let decoded = try filter.decode(encoded)
            XCTAssertEqual(decoded, original, "Filter \(filter.name) should round-trip")
        }
    }

    func testCreateSaveLoadAndExtractText() throws {
        let document = PDDocument()
        let page = PDPage()
        document.addPage(page)

        let contentStream = PDPageContentStream(document, page)
        contentStream.beginText()
        contentStream.setNonStrokingColor(15, 38, 192)
        contentStream.setFont(PDType1Font.HELVETICA, 12)
        contentStream.newLineAtOffset(100, 700)
        contentStream.showText("Hello World")
        contentStream.endText()
        contentStream.close()

        let data = try document.dataRepresentation()
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("%PDF-1.4"))

        let loaded = try PDDocument.load(data)
        XCTAssertEqual(loaded.pages.count, 1)
        XCTAssertEqual(try PDFTextStripper().getText(loaded), "Hello World")
    }

    func testAFMParserAndFormFields() throws {
        let afm = try PDFBoxResourceLoader.string(forResource: "com/tom_roush/pdfbox/resources/afm/Helvetica.afm")
        let metrics = AFMParser.parse(afm)

        XCTAssertEqual(metrics.fontName, "Helvetica")
        XCTAssertEqual(metrics.characterWidths["A"], 667)

        let form = PDAcroForm()
        let checkbox = PDCheckBox(name: "Checkbox")
        form.addField(checkbox)
        checkbox.check()

        XCTAssertEqual((form.getField("Checkbox") as? PDCheckBox)?.isChecked, true)
        XCTAssertEqual(form.getField("Checkbox")?.value, "Yes")
    }

    func testRendererReportsExplicitUnsupportedFeature() throws {
        let document = PDDocument()
        document.addPage(PDPage())
        let renderer = PDFRenderer(document)

        XCTAssertThrowsError(try renderer.renderImage(0)) { error in
            XCTAssertEqual(error as? PDFBoxError, .unsupportedFeature("Rendering requires the CoreGraphics renderer milestone."))
        }
    }

    func testEncryptionReportsExplicitUnsupportedFeature() throws {
        let document = PDDocument()
        let policy = StandardProtectionPolicy(
            ownerPassword: "owner",
            userPassword: "user",
            permissions: AccessPermission(canPrint: false)
        )

        XCTAssertThrowsError(try document.protect(policy)) { error in
            XCTAssertEqual(error as? PDFBoxError, .unsupportedFeature("Encrypted output requires the security handler milestone."))
        }
    }
}
