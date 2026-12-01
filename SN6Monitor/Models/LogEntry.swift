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
        if let strID = try? container.decode(String.self, forKey: .id),
           !strID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.id = strID
        } else if let intID = try? container.decode(Int.self, forKey: .id) {
            self.id = String(intID)
        } else {
            self.id = UUID().uuidString
        }

        let rawTimestamp = try container.decodeIfPresent(String.self, forKey: .timestamp)
        self.timestamp = rawTimestamp.flatMap(DateParsing.parseISO8601)
        self.level = (try? container.decode(LogLevel.self, forKey: .level)) ?? .info
        if let rawMessage = try container.decodeIfPresent(String.self, forKey: .message)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !rawMessage.isEmpty {
            self.message = rawMessage
        } else {
            self.message = "N/A"
        }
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

        let oneSplit = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        if oneSplit.count == 2, let candidateDate = DateParsing.parseISO8601(String(oneSplit[0])) {
            parsedDate = candidateDate
            remainder = String(oneSplit[1]).trimmingCharacters(in: .whitespaces)
        } else {
            let twoSplit = trimmed.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            if twoSplit.count == 3,
               let candidateDate = DateParsing.parseISO8601("\(twoSplit[0]) \(twoSplit[1])") {
                parsedDate = candidateDate
                remainder = String(twoSplit[2]).trimmingCharacters(in: .whitespaces)
            }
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
        if container.contains(.entries) {
            if (try? container.decodeNil(forKey: .entries)) == true {
                self.entries = []
                return
            }
            if let structured = try? container.decode([LogEntry].self, forKey: .entries) {
                self.entries = structured
                return
            }
        }
        if container.contains(.lines) {
            if (try? container.decodeNil(forKey: .lines)) == true {
                self.entries = []
                return
            }
            if let rawLines = try? container.decode([String].self, forKey: .lines) {
                self.entries = rawLines.enumerated().map { LogEntry.parse(line: $0.element, index: $0.offset) }
                return
            }
        }
        if container.contains(.logs) {
            if (try? container.decodeNil(forKey: .logs)) == true {
                self.entries = []
                return
            }
            if let structuredLogs = try? container.decode([LogEntry].self, forKey: .logs) {
                self.entries = structuredLogs
                return
            }
            if let rawLogs = try? container.decode([String].self, forKey: .logs) {
                self.entries = rawLogs.enumerated().map { LogEntry.parse(line: $0.element, index: $0.offset) }
                return
            }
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
