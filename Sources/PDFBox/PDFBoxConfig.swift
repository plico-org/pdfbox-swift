import Foundation

public enum PDFBoxConfig {
    public enum FontLoadLevel: String, Sendable {
        case full
        case minimum
        case none
    }

    private static let lock = NSLock()
    private static var storedFontLoadLevel: FontLoadLevel = .minimum
    private static var storedDebugLoggingEnabled = false

    public static var fontLoadLevel: FontLoadLevel {
        get {
            lock.withLock { storedFontLoadLevel }
        }
        set {
            lock.withLock { storedFontLoadLevel = newValue }
        }
    }

    public static var isDebugLoggingEnabled: Bool {
        get {
            lock.withLock { storedDebugLoggingEnabled }
        }
        set {
            lock.withLock { storedDebugLoggingEnabled = newValue }
        }
    }

    public static func setFontLoadLevel(_ fontLoadLevel: FontLoadLevel) {
        self.fontLoadLevel = fontLoadLevel
    }

    public static func getFontLoadLevel() -> FontLoadLevel {
        fontLoadLevel
    }

    public static func setDebugLoggingEnabled(_ enabled: Bool) {
        isDebugLoggingEnabled = enabled
    }

    public static func isDebugEnabled() -> Bool {
        isDebugLoggingEnabled
    }
}

private extension NSLock {
    func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}
