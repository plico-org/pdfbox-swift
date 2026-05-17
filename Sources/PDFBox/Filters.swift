import Foundation
#if canImport(Compression)
import Compression
#endif

public protocol PDFFilter {
    var name: String { get }
    func decode(_ data: Data) throws -> Data
    func encode(_ data: Data) throws -> Data
}

public enum FilterFactory {
    public static func filter(named name: String) throws -> PDFFilter {
        switch name {
        case "FlateDecode", "Fl":
            return FlateFilter()
        case "ASCIIHexDecode", "AHx":
            return ASCIIHexFilter()
        case "ASCII85Decode", "A85":
            return ASCII85Filter()
        case "RunLengthDecode", "RL":
            return RunLengthFilter()
        case "DCTDecode", "DCT":
            return PassthroughFilter(name: "DCTDecode")
        default:
            throw PDFBoxError.unsupportedFeature("Filter \(name)")
        }
    }
}

public struct PassthroughFilter: PDFFilter {
    public let name: String

    public init(name: String) {
        self.name = name
    }

    public func decode(_ data: Data) throws -> Data {
        data
    }

    public func encode(_ data: Data) throws -> Data {
        data
    }
}

public struct ASCIIHexFilter: PDFFilter {
    public let name = "ASCIIHexDecode"

    public init() {}

    public func decode(_ data: Data) throws -> Data {
        let text = String(decoding: data, as: UTF8.self)
        var output = Data()
        var nibble: UInt8?

        for char in text {
            if char == ">" {
                break
            }
            if char.isWhitespace {
                continue
            }
            guard let value = UInt8(String(char), radix: 16) else {
                throw PDFBoxError.malformedPDF("Invalid ASCIIHex character \(char).")
            }
            if let high = nibble {
                output.append((high << 4) | value)
                nibble = nil
            } else {
                nibble = value
            }
        }

        if let high = nibble {
            output.append(high << 4)
        }
        return output
    }

    public func encode(_ data: Data) throws -> Data {
        let encoded = data.map { String(format: "%02X", $0) }.joined() + ">"
        return Data(encoded.utf8)
    }
}

public struct ASCII85Filter: PDFFilter {
    public let name = "ASCII85Decode"

    public init() {}

    public func decode(_ data: Data) throws -> Data {
        var text = String(decoding: data, as: UTF8.self).filter { !$0.isWhitespace }
        if text.hasPrefix("<~") {
            text.removeFirst(2)
        }
        if text.hasSuffix("~>") {
            text.removeLast(2)
        }
        var tuple: [UInt32] = []
        var output = Data()
        var iterator = text.makeIterator()

        while let char = iterator.next() {
            if char == "z" {
                guard tuple.isEmpty else {
                    throw PDFBoxError.malformedPDF("ASCII85 z inside a tuple.")
                }
                output.append(contentsOf: [0, 0, 0, 0])
                continue
            }
            guard let scalar = char.unicodeScalars.first, scalar.value >= 33, scalar.value <= 117 else {
                throw PDFBoxError.malformedPDF("Invalid ASCII85 character \(char).")
            }
            tuple.append(scalar.value - 33)
            if tuple.count == 5 {
                appendASCII85Tuple(tuple, bytesToWrite: 4, to: &output)
                tuple.removeAll(keepingCapacity: true)
            }
        }

        if !tuple.isEmpty {
            let bytesToWrite = tuple.count - 1
            while tuple.count < 5 {
                tuple.append(84)
            }
            appendASCII85Tuple(tuple, bytesToWrite: bytesToWrite, to: &output)
        }

        return output
    }

    public func encode(_ data: Data) throws -> Data {
        var output = "<~"
        var index = data.startIndex
        while index < data.endIndex {
            var chunkEnd = data.index(index, offsetBy: 4, limitedBy: data.endIndex) ?? data.endIndex
            if chunkEnd > data.endIndex {
                chunkEnd = data.endIndex
            }
            let chunk = data[index..<chunkEnd]
            var value: UInt32 = 0
            for byte in chunk {
                value = (value << 8) | UInt32(byte)
            }
            let padding = 4 - chunk.count
            value <<= UInt32(padding * 8)

            if value == 0, chunk.count == 4 {
                output.append("z")
            } else {
                var encoded = Array(repeating: Character("!"), count: 5)
                var working = value
                for offset in stride(from: 4, through: 0, by: -1) {
                    encoded[offset] = Character(UnicodeScalar((working % 85) + 33)!)
                    working /= 85
                }
                output.append(contentsOf: encoded.prefix(5 - padding))
            }
            index = chunkEnd
        }
        output.append("~>")
        return Data(output.utf8)
    }

    private func appendASCII85Tuple(_ tuple: [UInt32], bytesToWrite: Int, to output: inout Data) {
        let value = tuple.reduce(UInt32(0)) { $0 * 85 + $1 }
        let bytes = [
            UInt8((value >> 24) & 0xff),
            UInt8((value >> 16) & 0xff),
            UInt8((value >> 8) & 0xff),
            UInt8(value & 0xff)
        ]
        output.append(contentsOf: bytes.prefix(bytesToWrite))
    }
}

public struct RunLengthFilter: PDFFilter {
    public let name = "RunLengthDecode"

    public init() {}

    public func decode(_ data: Data) throws -> Data {
        var output = Data()
        var index = data.startIndex
        while index < data.endIndex {
            let length = Int(data[index])
            index = data.index(after: index)
            if length == 128 {
                break
            } else if length <= 127 {
                let count = length + 1
                guard data.distance(from: index, to: data.endIndex) >= count else {
                    throw PDFBoxError.malformedPDF("RunLength literal exceeds input.")
                }
                output.append(data[index..<data.index(index, offsetBy: count)])
                index = data.index(index, offsetBy: count)
            } else {
                guard index < data.endIndex else {
                    throw PDFBoxError.malformedPDF("RunLength repeat missing byte.")
                }
                output.append(contentsOf: repeatElement(data[index], count: 257 - length))
                index = data.index(after: index)
            }
        }
        return output
    }

    public func encode(_ data: Data) throws -> Data {
        var output = Data()
        var index = data.startIndex
        while index < data.endIndex {
            let runStart = index
            var runEnd = data.index(after: index)
            while runEnd < data.endIndex, data[runEnd] == data[runStart], data.distance(from: runStart, to: runEnd) < 128 {
                runEnd = data.index(after: runEnd)
            }

            let runLength = data.distance(from: runStart, to: runEnd)
            if runLength > 1 {
                output.append(UInt8(257 - runLength))
                output.append(data[runStart])
                index = runEnd
            } else {
                var literalEnd = data.index(after: index)
                while literalEnd < data.endIndex, data.distance(from: index, to: literalEnd) < 128 {
                    let next = data.index(after: literalEnd)
                    if next < data.endIndex, data[literalEnd] == data[next] {
                        break
                    }
                    literalEnd = next
                }
                let count = data.distance(from: index, to: literalEnd)
                output.append(UInt8(count - 1))
                output.append(data[index..<literalEnd])
                index = literalEnd
            }
        }
        output.append(128)
        return output
    }
}

public struct FlateFilter: PDFFilter {
    public let name = "FlateDecode"

    public init() {}

    public func decode(_ data: Data) throws -> Data {
        #if canImport(Compression)
        return try perform(data, operation: COMPRESSION_STREAM_DECODE)
        #else
        throw PDFBoxError.unsupportedFeature("FlateDecode requires Compression framework.")
        #endif
    }

    public func encode(_ data: Data) throws -> Data {
        #if canImport(Compression)
        return try perform(data, operation: COMPRESSION_STREAM_ENCODE)
        #else
        throw PDFBoxError.unsupportedFeature("FlateDecode requires Compression framework.")
        #endif
    }

    #if canImport(Compression)
    private func perform(_ data: Data, operation: compression_stream_operation) throws -> Data {
        guard !data.isEmpty else {
            return Data()
        }

        return try data.withUnsafeBytes { inputBuffer in
            guard let inputBase = inputBuffer.bindMemory(to: UInt8.self).baseAddress else {
                return Data()
            }

            let bufferSize = 64 * 1024
            let destination = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
            defer { destination.deallocate() }

            var stream = compression_stream(
                dst_ptr: destination,
                dst_size: bufferSize,
                src_ptr: inputBase,
                src_size: data.count,
                state: nil
            )
            let status = compression_stream_init(&stream, operation, COMPRESSION_ZLIB)
            guard status != COMPRESSION_STATUS_ERROR else {
                throw PDFBoxError.malformedPDF("Unable to initialize Flate stream.")
            }
            defer { compression_stream_destroy(&stream) }

            var output = Data()
            while true {
                let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                switch status {
                case COMPRESSION_STATUS_OK:
                    output.append(destination, count: bufferSize - stream.dst_size)
                    stream.dst_ptr = destination
                    stream.dst_size = bufferSize
                case COMPRESSION_STATUS_END:
                    output.append(destination, count: bufferSize - stream.dst_size)
                    return output
                default:
                    throw PDFBoxError.malformedPDF("Flate stream failed.")
                }
            }
        }
    }
    #endif
}
