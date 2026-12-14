import Foundation

/// A parsed configuration value, shared by the TOML reader and the JSON files.
enum Value: Equatable, Decodable {
    case string(String)
    case int(Int)
    case bool(Bool)
    case array([Value])
    case table([String: Value])
    case other

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([Value].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: Value].self) {
            self = .table(value)
        } else {
            self = .other
        }
    }
}

public struct CoreError: Error, Equatable, CustomStringConvertible, LocalizedError {
    public let description: String

    init(_ description: String) {
        self.description = description
    }

    public var errorDescription: String? { description }
}
