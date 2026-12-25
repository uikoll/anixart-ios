// language: Swift 5.9, file: JSONValue.swift, target: iOS 16+
import Foundation

/// Dynamic JSON value. The Anixart API mixes types (numbers as strings, null vs missing,
/// polymorphic notifications), so every DTO is parsed through this instead of brittle Codable structs.
enum JSON: Codable, Hashable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSON])
    case object([String: JSON])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? c.decode(Double.self) {
            self = .number(n)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else if let a = try? c.decode([JSON].self) {
            self = .array(a)
        } else if let o = try? c.decode([String: JSON].self) {
            self = .object(o)
        } else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported JSON value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n):
            if n.rounded() == n, abs(n) < 9_007_199_254_740_992 { try c.encode(Int(n)) } else { try c.encode(n) }
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    static func parse(_ data: Data) throws -> JSON {
        try JSONDecoder().decode(JSON.self, from: data)
    }

    var exists: Bool {
        if case .null = self { return false }
        return true
    }

    var stringValue: String? {
        switch self {
        case .string(let s): return s
        case .number(let n):
            if n.rounded() == n, abs(n) < 1e15 { return String(Int(n)) }
            return String(n)
        case .bool(let b): return b ? "true" : "false"
        default: return nil
        }
    }

    var intValue: Int? {
        switch self {
        case .number(let n): return Int(exactly: n.rounded(.towardZero))
        case .string(let s):
            if let i = Int(s) { return i }
            if let d = Double(s) { return Int(exactly: d.rounded(.towardZero)) }
            return nil
        case .bool(let b): return b ? 1 : 0
        default: return nil
        }
    }

    var doubleValue: Double? {
        switch self {
        case .number(let n): return n
        case .string(let s): return Double(s)
        case .bool(let b): return b ? 1 : 0
        default: return nil
        }
    }

    var boolValue: Bool? {
        switch self {
        case .bool(let b): return b
        case .number(let n): return n != 0
        case .string(let s):
            switch s.lowercased() {
            case "true", "1", "yes": return true
            case "false", "0", "no", "": return false
            default: return nil
            }
        default: return nil
        }
    }

    var arrayValue: [JSON]? {
        if case .array(let a) = self { return a }
        return nil
    }

    var objectValue: [String: JSON]? {
        if case .object(let o) = self { return o }
        return nil
    }

    var isNull: Bool {
        if case .null = self { return true }
        return false
    }

    subscript(key: String) -> JSON {
        if case .object(let o) = self { return o[key] ?? .null }
        return .null
    }

    subscript(index: Int) -> JSON {
        if case .array(let a) = self, index >= 0, index < a.count { return a[index] }
        return .null
    }

    // MARK: typed accessors with defaults

    func str(_ key: String, _ fallback: String = "") -> String {
        self[key].stringValue ?? fallback
    }

    func optStr(_ key: String) -> String? {
        let v = self[key]
        if case .null = v { return nil }
        return v.stringValue
    }

    func int(_ key: String, _ fallback: Int = 0) -> Int {
        self[key].intValue ?? fallback
    }

    func optInt(_ key: String) -> Int? {
        self[key].intValue
    }

    func dbl(_ key: String, _ fallback: Double = 0) -> Double {
        self[key].doubleValue ?? fallback
    }

    func bool(_ key: String, _ fallback: Bool = false) -> Bool {
        self[key].boolValue ?? fallback
    }

    func arr(_ key: String) -> [JSON] {
        self[key].arrayValue ?? []
    }

    func strings(_ key: String) -> [String] {
        arr(key).compactMap { $0.stringValue }
    }

    // MARK: builders

    static func dict(_ pairs: [(String, JSON)]) -> JSON {
        var o: [String: JSON] = [:]
        for (k, v) in pairs { o[k] = v }
        return .object(o)
    }

    static func num(_ i: Int) -> JSON { .number(Double(i)) }
    static func num(_ d: Double) -> JSON { .number(d) }

    var nsObject: Any {
        switch self {
        case .null: return NSNull()
        case .bool(let b): return b
        case .number(let n): return n
        case .string(let s): return s
        case .array(let a): return a.map { $0.nsObject }
        case .object(let o): return o.mapValues { $0.nsObject }
        }
    }
}

extension JSON: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral, ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral, ExpressibleByNilLiteral {
    init(stringLiteral value: String) { self = .string(value) }
    init(integerLiteral value: Int) { self = .number(Double(value)) }
    init(floatLiteral value: Double) { self = .number(value) }
    init(booleanLiteral value: Bool) { self = .bool(value) }
    init(arrayLiteral elements: JSON...) { self = .array(elements) }
    init(dictionaryLiteral elements: (String, JSON)...) {
        var o: [String: JSON] = [:]
        for (k, v) in elements { o[k] = v }
        self = .object(o)
    }
    init(nilLiteral: ()) { self = .null }
}
