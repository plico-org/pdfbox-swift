import Foundation

public enum PDFBoxError: Error, Equatable, LocalizedError {
    case resourceLoaderNotInitialized
    case resourceNotFound(String)
    case unsupportedFeature(String)
    case malformedPDF(String)
    case documentClosed
    case invalidPageIndex(Int)

    public var errorDescription: String? {
        switch self {
        case .resourceLoaderNotInitialized:
            return "PDFBoxResourceLoader is not initialized."
        case let .resourceNotFound(path):
            return "PDFBox resource not found: \(path)"
        case let .unsupportedFeature(feature):
            return "Unsupported PDFBox feature: \(feature)"
        case let .malformedPDF(reason):
            return "Malformed PDF: \(reason)"
        case .documentClosed:
            return "The PDF document is already closed."
        case let .invalidPageIndex(index):
            return "Invalid page index: \(index)"
        }
    }
}
