/// Reads the subset of TOML that `config.toml` uses: comments, bare keys, basic and literal
/// strings, integers, booleans, string arrays (single or multi-line, trailing comma allowed),
/// `[table]` headers, and `[[array-of-tables]]` headers. Anything else is an error.
struct TOMLReader {
    private let chars: [Character]
    private var index = 0

    static func parse(_ text: String) throws -> [String: Value] {
        var reader = TOMLReader(chars: Array(text))
        return try reader.document()
    }

    private init(chars: [Character]) {
        self.chars = chars
    }

    private enum Target {
        case root
        case table(String)
        case arrayElement(String)
    }

    private mutating func document() throws -> [String: Value] {
        var root: [String: Value] = [:]
        var target = Target.root
        while true {
            skipBlank()
            guard let char = peek else { return root }
            if char == "[" {
                target = try header(into: &root)
            } else {
                let key = try bareKey()
                skipSpaces()
                guard peek == "=" else { throw fail("expected '=' after key '\(key)'") }
                index += 1
                skipSpaces()
                let value = try value()
                try endOfLine()
                try assign(key, value, in: &root, target: target)
            }
        }
    }

    private mutating func header(into root: inout [String: Value]) throws -> Target {
        index += 1
        let isArray = peek == "["
        if isArray { index += 1 }
        skipSpaces()
        let name = try bareKey()
        skipSpaces()
        guard peek == "]" else { throw fail("unterminated table header") }
        index += 1
        if isArray {
            guard peek == "]" else { throw fail("unterminated table header") }
            index += 1
        }
        try endOfLine()
        if isArray {
            guard case .array(var items) = root[name] ?? .array([]) else {
                throw fail("'\(name)' is not an array of tables")
            }
            items.append(.table([:]))
            root[name] = .array(items)
            return .arrayElement(name)
        }
        guard root[name] == nil else { throw fail("duplicate table '\(name)'") }
        root[name] = .table([:])
        return .table(name)
    }

    private func assign(_ key: String, _ value: Value, in root: inout [String: Value], target: Target) throws {
        switch target {
        case .root:
            guard root[key] == nil else { throw fail("duplicate key '\(key)'") }
            root[key] = value
        case .table(let name):
            guard case .table(var table)? = root[name], table[key] == nil else {
                throw fail("duplicate key '\(key)'")
            }
            table[key] = value
            root[name] = .table(table)
        case .arrayElement(let name):
            guard case .array(var items)? = root[name], case .table(var table)? = items.last, table[key] == nil else {
                throw fail("duplicate key '\(key)'")
            }
            table[key] = value
            items[items.count - 1] = .table(table)
            root[name] = .array(items)
        }
    }

    private mutating func value() throws -> Value {
        guard let char = peek else { throw fail("missing value") }
        switch char {
        case "\"": return .string(try basicString())
        case "'": return .string(try literalString())
        case "[": return try array()
        default: return try scalar()
        }
    }

    private mutating func scalar() throws -> Value {
        var word = ""
        while let char = peek, !char.isWhitespace, char != ",", char != "]", char != "#" {
            word.append(char)
            index += 1
        }
        if word == "true" { return .bool(true) }
        if word == "false" { return .bool(false) }
        if let number = Int(word.replacingOccurrences(of: "_", with: "")) { return .int(number) }
        if word.isEmpty { throw fail("missing value") }
        return .other
    }

    private mutating func array() throws -> Value {
        index += 1
        var items: [Value] = []
        while true {
            skipBlank()
            guard let char = peek else { throw fail("unterminated array") }
            if char == "]" {
                index += 1
                return .array(items)
            }
            items.append(try value())
            skipBlank()
            if peek == "," { index += 1 } else if peek != "]" { throw fail("expected ',' or ']' in array") }
        }
    }

    private mutating func basicString() throws -> String {
        index += 1
        var result = ""
        while let char = peek {
            index += 1
            switch char {
            case "\"": return result
            case "\\": result.append(try escape())
            case "\n", "\r\n": throw fail("newline in string")
            default: result.append(char)
            }
        }
        throw fail("unterminated string")
    }

    private mutating func escape() throws -> Character {
        guard let char = peek else { throw fail("unterminated string") }
        index += 1
        switch char {
        case "\"": return "\""
        case "\\": return "\\"
        case "n": return "\n"
        case "t": return "\t"
        case "r": return "\r"
        case "b": return "\u{08}"
        case "f": return "\u{0C}"
        case "u": return try unicode(length: 4)
        case "U": return try unicode(length: 8)
        default: throw fail("invalid escape '\\\(char)'")
        }
    }

    private mutating func unicode(length: Int) throws -> Character {
        let end = index + length
        guard end <= chars.count,
              let code = UInt32(String(chars[index..<end]), radix: 16),
              let scalar = Unicode.Scalar(code)
        else { throw fail("invalid unicode escape") }
        index = end
        return Character(scalar)
    }

    private mutating func literalString() throws -> String {
        index += 1
        var result = ""
        while let char = peek {
            index += 1
            if char == "'" { return result }
            if char.isNewline { break }
            result.append(char)
        }
        throw fail("unterminated string")
    }

    private mutating func bareKey() throws -> String {
        var key = ""
        while let char = peek, char.isLetter || char.isNumber || char == "_" || char == "-" {
            key.append(char)
            index += 1
        }
        if key.isEmpty { throw fail("expected a key") }
        return key
    }

    private mutating func endOfLine() throws {
        skipSpaces()
        if peek == "#" { skipComment() }
        guard peek == nil || peek?.isNewline == true else { throw fail("unexpected text after value") }
    }

    private var peek: Character? { index < chars.count ? chars[index] : nil }

    private mutating func skipSpaces() {
        while let char = peek, char == " " || char == "\t" { index += 1 }
    }

    private mutating func skipComment() {
        while let char = peek, !char.isNewline { index += 1 }
    }

    private mutating func skipBlank() {
        while let char = peek {
            if char.isWhitespace { index += 1 } else if char == "#" { skipComment() } else { break }
        }
    }

    private func fail(_ message: String) -> CoreError {
        let line = chars[..<min(index, chars.count)].filter { $0.isNewline }.count + 1
        return CoreError("invalid TOML at line \(line): \(message)")
    }
}
