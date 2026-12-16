import Foundation

/// Valor JSON genérico. Guardamos os documentos do Firebase assim para nunca perder
/// campos que o app web conhece e o app do iPhone ainda não.
enum JSON: Equatable, Hashable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSON])
    case object([String: JSON])

    // MARK: acesso

    var string: String? { if case .string(let s) = self { return s }; return nil }
    var bool: Bool? { if case .bool(let b) = self { return b }; return nil }
    var int: Int? {
        switch self {
        case .int(let i): return Int(i)
        case .double(let d): return d.isFinite ? Int(d.rounded()) : nil
        case .string(let s): return Int(s)
        default: return nil
        }
    }
    var double: Double? {
        switch self {
        case .int(let i): return Double(i)
        case .double(let d): return d
        default: return nil
        }
    }
    var array: [JSON]? { if case .array(let a) = self { return a }; return nil }
    var object: [String: JSON]? { if case .object(let o) = self { return o }; return nil }
    var isNull: Bool { if case .null = self { return true }; return false }
    /// "verdadeiro" no sentido do JavaScript
    var truthy: Bool {
        switch self {
        case .null: return false
        case .bool(let b): return b
        case .int(let i): return i != 0
        case .double(let d): return d != 0 && !d.isNaN
        case .string(let s): return !s.isEmpty
        case .array, .object: return true
        }
    }

    subscript(key: String) -> JSON? {
        get { object?[key] }
        set {
            guard case .object(var o) = self else { return }
            o[key] = newValue
            self = .object(o)
        }
    }

    // MARK: conversão de/para Any (JSONSerialization)

    init(any: Any?) {
        switch any {
        case nil: self = .null
        case is NSNull: self = .null
        case let n as NSNumber:
            #if canImport(Darwin)
            let isBool = CFGetTypeID(n) == CFBooleanGetTypeID()
            let isFloat = CFNumberIsFloatType(n)
            #else
            let tipo = String(cString: n.objCType)
            let isBool = tipo == "c" || tipo == "B"
            let isFloat = tipo == "d" || tipo == "f"
            #endif
            if isBool { self = .bool(n.boolValue) }
            else if isFloat {
                let d = n.doubleValue
                if d.rounded() == d && abs(d) < 9e15 { self = .int(Int64(d)) } else { self = .double(d) }
            } else { self = .int(n.int64Value) }
        case let s as String: self = .string(s)
        case let a as [Any]: self = .array(a.map { JSON(any: $0) })
        case let o as [String: Any]: self = .object(o.mapValues { JSON(any: $0) })
        default: self = .null
        }
    }

    var any: Any {
        switch self {
        case .null: return NSNull()
        case .bool(let b): return b
        case .int(let i): return i
        case .double(let d): return d
        case .string(let s): return s
        case .array(let a): return a.map { $0.any }
        case .object(let o): return o.mapValues { $0.any }
        }
    }

    func data() -> Data {
        (try? JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed])) ?? Data()
    }

    static func parse(_ data: Data) -> JSON? {
        guard let o = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        return JSON(any: o)
    }
}

extension JSON: Codable {
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let i = try? c.decode(Int64.self) { self = .int(i) }
        else if let d = try? c.decode(Double.self) { self = .double(d) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSON].self) { self = .array(a) }
        else if let o = try? c.decode([String: JSON].self) { self = .object(o) }
        else { self = .null }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .int(let i): try c.encode(i)
        case .double(let d): try c.encode(d)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }
}

// MARK: - Impressão estável (igual ao app web)

/// Reproduz `estavel()` do app web: JSON com chaves em ordem, sem `up` e `_h`.
/// Serve para calcular a impressão (`_h`) de cada lançamento igualzinho ao navegador.
enum Stable {
    static func string(_ v: JSON, top: Bool = true) -> String {
        switch v {
        case .null: return "null"
        case .bool(let b): return b ? "true" : "false"
        case .int(let i): return String(i)
        case .double(let d): return jsNumber(d)
        case .string(let s): return quote(s)
        case .array(let a): return "[" + a.map { string($0, top: false) }.joined(separator: ",") + "]"
        case .object(let o):
            let keys = o.keys.filter { $0 != "up" && $0 != "_h" }.sorted { Array($0.utf16).lexicographicallyPrecedes(Array($1.utf16)) }
            return "{" + keys.map { quote($0) + ":" + string(o[$0]!, top: false) }.joined(separator: ",") + "}"
        }
    }

    static func jsNumber(_ d: Double) -> String {
        if !d.isFinite { return "null" }
        if d == d.rounded() && abs(d) < 1e21 { return String(Int64(d)) }
        var s = "\(d)"
        if s.hasSuffix(".0") { s.removeLast(2) }
        // o JavaScript escreve 1e-7 (sem zero à esquerda no expoente)
        s = s.replacingOccurrences(of: "e-0", with: "e-").replacingOccurrences(of: "e+0", with: "e+")
        return s
    }

    static func quote(_ s: String) -> String {
        var out = "\""
        let units = Array(s.utf16)
        var i = 0
        while i < units.count {
            let c = units[i]
            switch c {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x0C: out += "\\f"
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            default:
                if c < 0x20 {
                    out += String(format: "\\u%04x", c)
                } else if c >= 0xD800 && c <= 0xDBFF, i + 1 < units.count, units[i + 1] >= 0xDC00 && units[i + 1] <= 0xDFFF {
                    out += String(utf16CodeUnits: [c, units[i + 1]], count: 2)
                    i += 1
                } else if c >= 0xD800 && c <= 0xDFFF {
                    out += String(format: "\\u%04x", c)
                } else {
                    out += String(utf16CodeUnits: [c], count: 1)
                }
            }
            i += 1
        }
        return out + "\""
    }

    /// Mesmo hash do app web (djb2 com xor, em base 36)
    static func hash(_ v: JSON) -> String {
        var h: UInt32 = 5381
        for u in string(v).utf16 {
            h = (h &* 33) ^ UInt32(u)
        }
        return String(h, radix: 36)
    }
}
