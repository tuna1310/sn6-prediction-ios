import Foundation

public enum LogLevel: String, Codable, CaseIterable, Sendable {
    case debug = "DEBUG"
    case info = "INFO"
    case warning = "WARN"
    case error = "ERROR"

    public init(rawLevel: String) {
        switch rawLevel.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "DEBUG", "TRACE":
            self = .debug
        case "WARN", "WARNING":
            self = .warning
        case "ERR", "ERROR", "CRITICAL", "FATAL":
            self = .error
        default:
            self = .info
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = LogLevel(rawLevel: raw)
    }
}

public struct LogEntry: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let timestamp: Date?
    public let level: LogLevel
    public let message: String
    public let rawLine: String

    public init(
        id: String = UUID().uuidString,
        timestamp: Date? = nil,
        level: LogLevel = .info,
        message: String,
        rawLine: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.message = message
        self.rawLine = rawLine ?? message
    }

    enum CodingKeys: String, CodingKey {
        case id
        case timestamp
        case level
        case message
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let strID = try? container.decode(String.self, forKey: .id) {
            self.id = strID
        } else if let intID = try? container.decode(Int.self, forKey: .id) {
            self.id = String(intID)
        } else {
            self.id = UUID().uuidString
        }

        let rawTimestamp = try container.decodeIfPresent(String.self, forKey: .timestamp)
        self.timestamp = rawTimestamp.flatMap(DateParsing.parseISO8601)
        self.level = (try? container.decodeIfPresent(LogLevel.self, forKey: .level)) ?? .info
        self.message = try container.decode(String.self, forKey: .message)
        if let rawTimestamp, !rawTimestamp.isEmpty {
            self.rawLine = "\(rawTimestamp) [\(self.level.rawValue)] \(self.message)"
        } else {
            self.rawLine = "[\(self.level.rawValue)] \(self.message)"
        }
    }

    public static func parse(line: String, index: Int) -> LogEntry {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return LogEntry(id: "line-\(index)", timestamp: nil, level: .info, message: "", rawLine: line)
        }

        var parsedDate: Date?
        var remainder = trimmed

        let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        if parts.count == 2, let candidateDate = DateParsing.parseISO8601(String(parts[0])) {
            parsedDate = candidateDate
            remainder = String(parts[1]).trimmingCharacters(in: .whitespaces)
        }

        var level: LogLevel = .info
        if remainder.hasPrefix("["), let closing = remainder.firstIndex(of: "]") {
            let tag = String(remainder[remainder.index(after: remainder.startIndex)..<closing])
            level = LogLevel(rawLevel: tag)
            remainder = String(remainder[remainder.index(after: closing)...])
                .trimmingCharacters(in: .whitespaces)
        } else {
            let upper = remainder.uppercased()
            if upper.contains("ERROR") || upper.contains("CRITICAL") || upper.contains("TRACEBACK") {
                level = .error
            } else if upper.contains("WARN") {
                level = .warning
            } else if upper.contains("DEBUG") {
                level = .debug
            }
        }

        return LogEntry(
            id: "line-\(index)",
            timestamp: parsedDate,
            level: level,
            message: remainder.isEmpty ? trimmed : remainder,
            rawLine: trimmed
        )
    }
}

public struct LogsResponse: Decodable, Sendable {
    public let entries: [LogEntry]

    enum CodingKeys: String, CodingKey {
        case entries
        case lines
        case logs
    }

    public init(entries: [LogEntry]) {
        self.entries = entries
    }

    public init(from decoder: Decoder) throws {
        if let structured = try? decoder.singleValueContainer().decode([LogEntry].self) {
            self.entries = structured
            return
        }
        if let rawStrings = try? decoder.singleValueContainer().decode([String].self) {
            self.entries = rawStrings.enumerated().map { LogEntry.parse(line: $0.element, index: $0.offset) }
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let structured = try? container.decodeIfPresent([LogEntry].self, forKey: .entries) {
            self.entries = structured
            return
        }
        if let rawLines = try? container.decodeIfPresent([String].self, forKey: .lines) {
            self.entries = rawLines.enumerated().map { LogEntry.parse(line: $0.element, index: $0.offset) }
            return
        }
        if let structuredLogs = try? container.decodeIfPresent([LogEntry].self, forKey: .logs) {
            self.entries = structuredLogs
            return
        }
        if let rawLogs = try? container.decodeIfPresent([String].self, forKey: .logs) {
            self.entries = rawLogs.enumerated().map { LogEntry.parse(line: $0.element, index: $0.offset) }
            return
        }

        throw DecodingError.keyNotFound(
            CodingKeys.entries,
            DecodingError.Context(
                codingPath: decoder.codingPath,
                debugDescription: "Expected 'entries', 'lines', or 'logs' in logs response"
            )
        )
    }
}
