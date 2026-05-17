import Foundation

public final class PDFBoxResourceLoader {
    private static let lock = NSLock()
    private static var configuredBundle: Bundle?

    private init() {}

    public static func initialize() {
        initialize(bundle: .module)
    }

    public static func initialize(bundle: Bundle) {
        lock.withLock {
            configuredBundle = bundle
        }
    }

    public static func `init`() {
        initialize()
    }

    public static func `init`(bundle: Bundle) {
        initialize(bundle: bundle)
    }

    public static var isReady: Bool {
        lock.withLock { configuredBundle != nil }
    }

    public static func stream(forResource path: String) throws -> InputStream {
        let data = try data(forResource: path)
        return InputStream(data: data)
    }

    public static func data(forResource path: String) throws -> Data {
        guard let bundle = lock.withLock({ configuredBundle }) else {
            throw PDFBoxError.resourceLoaderNotInitialized
        }

        let normalizedPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if let url = bundle.url(forResource: normalizedPath, withExtension: nil) {
            return try Data(contentsOf: url)
        }

        let resourceURL = bundle.resourceURL?.appendingPathComponent(normalizedPath)
        if let resourceURL, FileManager.default.fileExists(atPath: resourceURL.path) {
            return try Data(contentsOf: resourceURL)
        }

        let fileName = URL(fileURLWithPath: normalizedPath).lastPathComponent
        if let url = bundle.url(forResource: fileName, withExtension: nil) {
            return try Data(contentsOf: url)
        }

        throw PDFBoxError.resourceNotFound(path)
    }

    public static func string(forResource path: String, encoding: String.Encoding = .utf8) throws -> String {
        let data = try data(forResource: path)
        guard let text = String(data: data, encoding: encoding) else {
            throw PDFBoxError.malformedPDF("Resource \(path) is not valid \(encoding).")
        }
        return text
    }
}
