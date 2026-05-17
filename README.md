# PDFBox Swift

PDFBox Swift is a native Swift package that mirrors the public concepts of
PdfBox-Android for iOS and macOS applications.

```swift
import PDFBox

PDFBoxResourceLoader.initialize()

let document = PDDocument()
let page = PDPage()
document.addPage(page)

let content = PDPageContentStream(document, page)
content.beginText()
content.setFont(PDType1Font.HELVETICA, 12)
content.newLineAtOffset(100, 700)
content.showText("Hello World")
content.endText()
content.close()

try document.save(outputURL)
document.close()
```

## Installation

### Local Development

Add this repository as a local Swift Package dependency and link the `PDFBox`
library product. Applications then import the module with:

```swift
import PDFBox
```

### Remote Swift Package

After this project is pushed to a Git host, iOS apps can add it as a remote
Swift Package dependency using the repository URL:

```text
https://github.com/<owner>/<repo>.git
```

Choose the `PDFBox` package product in Xcode, then import it normally:

```swift
import PDFBox
```

For versioned use, tag releases with semantic versions:

```sh
git tag 0.1.0
git push origin 0.1.0
```

Consumers can then depend on `0.1.0` or newer compatible versions from Xcode or
their own `Package.swift`:

```swift
.package(url: "https://github.com/<owner>/<repo>.git", from: "0.1.0")
```

## Current Port Status

This package establishes the iOS import surface, resource bootstrap,
configuration API, COS primitives, common filters, simple PDF creation and
writing, basic loading, text extraction from literal text streams, AFM/CMap
resource parsing, form field models, and explicit placeholders for rendering
and encryption.

The Android reference remains in `PdfBox-Android/`; behavior should continue to
be ported subsystem by subsystem against those sources and fixtures.
