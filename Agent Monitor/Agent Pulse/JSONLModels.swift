import Foundation

// MARK: - JSONL Record Types

struct JSONLRecord: Codable {
    let type: String
    let content: [AnyCodable]?
    let turnDuration: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case type
        case content
        case turnDuration = "turn_duration"
    }

    init(type: String, content: [AnyCodable]? = nil, turnDuration: TimeInterval? = nil) {
        self.type = type
        self.content = content
        self.turnDuration = turnDuration
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.content = try container.decodeIfPresent([AnyCodable].self, forKey: .content)
        self.turnDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .turnDuration)
    }
}

// MARK: - Tool Use

struct ToolUse: Codable {
    let type: String // "tool_use"
    let id: String
    let name: String
    let input: AnyCodable

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.input = try container.decode(AnyCodable.self, forKey: .input)
    }

    enum CodingKeys: String, CodingKey {
        case type, id, name, input
    }
}

// MARK: - Tool Result

struct ToolResult: Codable {
    let type: String // "tool_result"
    let toolUseId: String
    let content: String?

    enum CodingKeys: String, CodingKey {
        case type
        case toolUseId = "tool_use_id"
        case content
    }
}

// MARK: - AnyCodable Helper (for flexible JSON input)

enum AnyCodable: Codable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([AnyCodable])
    case dictionary([String: AnyCodable])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let int = try? container.decode(Int.self) {
            self = .int(int)
        } else if let double = try? container.decode(Double.self) {
            self = .double(double)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let array = try? container.decode([AnyCodable].self) {
            self = .array(array)
        } else if let dictionary = try? container.decode([String: AnyCodable].self) {
            self = .dictionary(dictionary)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "AnyCodable value cannot be decoded"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let bool):
            try container.encode(bool)
        case .int(let int):
            try container.encode(int)
        case .double(let double):
            try container.encode(double)
        case .string(let string):
            try container.encode(string)
        case .array(let array):
            try container.encode(array)
        case .dictionary(let dictionary):
            try container.encode(dictionary)
        }
    }

    // Helpers to extract values
    var asString: String? {
        if case .string(let str) = self { return str }
        return nil
    }

    var asDictionary: [String: AnyCodable]? {
        if case .dictionary(let dict) = self { return dict }
        return nil
    }

    var asArray: [AnyCodable]? {
        if case .array(let arr) = self { return arr }
        return nil
    }

    var asInt: Int? {
        if case .int(let int) = self { return int }
        return nil
    }

    var asBool: Bool? {
        if case .bool(let bool) = self { return bool }
        return nil
    }
}
