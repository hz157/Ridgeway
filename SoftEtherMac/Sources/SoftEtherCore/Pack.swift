import Foundation

/// The `PACK` wire format used by the SoftEther protocol.
///
/// Layout (all integers are big-endian 32-bit):
///   uint32 elementCount
///   for each element:
///     string name (uint32 length including NUL, then bytes without NUL)
///     uint32 type
///     uint32 valueCount
///     values...
public struct Pack: Equatable, Sendable {
    public enum Value: Equatable, Sendable {
        case int(UInt32)
        case data(Data)
        case string(String)
        case unicodeString(String)
        case int64(UInt64)
    }

    public struct Element: Equatable, Sendable {
        public var name: String
        public var values: [Value]

        public init(name: String, values: [Value]) {
            self.name = name
            self.values = values
        }
    }

    public private(set) var elements: [Element]

    public init() {
        elements = []
    }

    public init(elements: [Element]) {
        self.elements = elements
    }

    public mutating func addInt(_ name: String, _ value: UInt32) {
        elements.append(Element(name: name, values: [.int(value)]))
    }

    public mutating func addData(_ name: String, _ value: Data) {
        elements.append(Element(name: name, values: [.data(value)]))
    }

    public mutating func addString(_ name: String, _ value: String) {
        elements.append(Element(name: name, values: [.string(value)]))
    }

    public mutating func addUnicodeString(_ name: String, _ value: String) {
        elements.append(Element(name: name, values: [.unicodeString(value)]))
    }

    public func value(for name: String) -> Value? {
        elements.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })?.values.first
    }

    public func int(_ name: String) -> UInt32? {
        if case .int(let value)? = value(for: name) { return value }
        return nil
    }

    public func data(_ name: String) -> Data? {
        if case .data(let value)? = value(for: name) { return value }
        return nil
    }

    public func string(_ name: String) -> String? {
        guard let value = value(for: name) else { return nil }
        switch value {
        case .string(let s), .unicodeString(let s):
            return s
        case .int(let i):
            return String(i)
        case .int64(let i):
            return String(i)
        case .data:
            return nil
        }
    }

    public var encoded: Data {
        var data = Data()
        data.appendUInt32BE(UInt32(elements.count))
        for element in elements {
            let nameBytes = Array(element.name.utf8)
            data.appendUInt32BE(UInt32(nameBytes.count + 1))
            data.append(contentsOf: nameBytes)

            let type = element.values.first.map(Self.typeCode) ?? 0
            data.appendUInt32BE(type)
            data.appendUInt32BE(UInt32(element.values.count))
            for value in element.values {
                switch value {
                case .int(let int):
                    data.appendUInt32BE(int)
                case .int64(let int):
                    data.appendUInt64BE(int)
                case .data(let bytes):
                    data.appendUInt32BE(UInt32(bytes.count))
                    data.append(bytes)
                case .string(let string):
                    let bytes = Array(string.utf8)
                    data.appendUInt32BE(UInt32(bytes.count))
                    data.append(contentsOf: bytes)
                case .unicodeString(let string):
                    var bytes = Array(string.utf8)
                    bytes.append(0)
                    data.appendUInt32BE(UInt32(bytes.count))
                    data.append(contentsOf: bytes)
                }
            }
        }
        return data
    }

    public static func decode(_ data: Data) throws -> Pack {
        var reader = ByteReader(data)
        let count = try reader.uint32()
        guard count <= 65_536 else { throw PackError.tooManyElements }
        var elements: [Element] = []
        elements.reserveCapacity(Int(count))

        for _ in 0..<count {
            let nameLength = try reader.uint32()
            guard nameLength > 0, nameLength <= 64 else { throw PackError.invalidElementName }
            let nameBytes = try reader.bytes(Int(nameLength) - 1)
            guard let name = String(data: nameBytes, encoding: .utf8) else { throw PackError.invalidElementName }

            let type = try reader.uint32()
            let valueCount = try reader.uint32()
            guard valueCount <= 65_536 else { throw PackError.tooManyValues }
            var values: [Value] = []
            values.reserveCapacity(Int(valueCount))

            for _ in 0..<valueCount {
                switch type {
                case 0:
                    values.append(.int(try reader.uint32()))
                case 1:
                    let size = try reader.uint32()
                    guard size <= 16 * 1024 * 1024 else { throw PackError.valueTooLarge }
                    values.append(.data(try reader.bytes(Int(size))))
                case 2:
                    let size = try reader.uint32()
                    guard size <= 1 * 1024 * 1024 else { throw PackError.valueTooLarge }
                    let bytes = try reader.bytes(Int(size))
                    guard let string = String(data: bytes, encoding: .utf8) else { throw PackError.invalidString }
                    values.append(.string(string))
                case 3:
                    let size = try reader.uint32()
                    guard size <= 1 * 1024 * 1024 else { throw PackError.valueTooLarge }
                    var bytes = try reader.bytes(Int(size))
                    if bytes.last == 0 { bytes.removeLast() }
                    guard let string = String(data: bytes, encoding: .utf8) else { throw PackError.invalidString }
                    values.append(.unicodeString(string))
                case 4:
                    values.append(.int64(try reader.uint64()))
                default:
                    throw PackError.unknownType(type)
                }
            }
            elements.append(Element(name: name, values: values))
        }
        return Pack(elements: elements)
    }

    private static func typeCode(_ value: Value) -> UInt32 {
        switch value {
        case .int: return 0
        case .data: return 1
        case .string: return 2
        case .unicodeString: return 3
        case .int64: return 4
        }
    }
}

public enum PackError: Error, LocalizedError, Equatable, Sendable {
    case truncated
    case tooManyElements
    case tooManyValues
    case invalidElementName
    case invalidString
    case valueTooLarge
    case unknownType(UInt32)

    public var errorDescription: String? {
        switch self {
        case .truncated:
            return L10n.s("服务器返回的数据不完整。", "The server returned truncated data.")
        case .tooManyElements, .tooManyValues:
            return L10n.s("服务器返回的数据结构过大。", "The server returned an oversized structure.")
        case .invalidElementName:
            return L10n.s("服务器返回了无效的字段名。", "The server returned an invalid element name.")
        case .invalidString:
            return L10n.s("服务器返回了无效的字符串。", "The server returned an invalid string.")
        case .valueTooLarge:
            return L10n.s("服务器返回的字段过大。", "The server returned an oversized value.")
        case .unknownType(let type):
            return L10n.s("服务器返回了未知字段类型 \(type)。", "The server returned unknown value type \(type).")
        }
    }
}

struct ByteReader {
    private let data: Data
    private var offset = 0

    init(_ data: Data) {
        self.data = data
    }

    var remaining: Int { data.count - offset }

    mutating func uint8() throws -> UInt8 {
        guard remaining >= 1 else { throw PackError.truncated }
        defer { offset += 1 }
        return data[data.startIndex + offset]
    }

    mutating func uint32() throws -> UInt32 {
        guard remaining >= 4 else { throw PackError.truncated }
        let start = data.startIndex + offset
        let value =
            UInt32(data[start]) << 24
            | UInt32(data[start + 1]) << 16
            | UInt32(data[start + 2]) << 8
            | UInt32(data[start + 3])
        offset += 4
        return value
    }

    mutating func uint64() throws -> UInt64 {
        let high = try uint32()
        let low = try uint32()
        return UInt64(high) << 32 | UInt64(low)
    }

    mutating func bytes(_ count: Int) throws -> Data {
        guard count >= 0, remaining >= count else { throw PackError.truncated }
        let start = data.startIndex + offset
        let result = data.subdata(in: start..<(start + count))
        offset += count
        return result
    }
}

extension Data {
    mutating func appendUInt32BE(_ value: UInt32) {
        append(UInt8((value >> 24) & 0xff))
        append(UInt8((value >> 16) & 0xff))
        append(UInt8((value >> 8) & 0xff))
        append(UInt8(value & 0xff))
    }

    mutating func appendUInt64BE(_ value: UInt64) {
        appendUInt32BE(UInt32(value >> 32))
        appendUInt32BE(UInt32(value & 0xffff_ffff))
    }
}
