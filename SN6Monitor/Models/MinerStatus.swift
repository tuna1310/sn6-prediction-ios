import Foundation

public struct MinerStatus: Decodable, Equatable, Sendable {
    public let isOnline: Bool
    public let uptimeSeconds: Int
    public let totalPredictions: Int
    public let brierScore: Double
    public let subnetRank: Int
    public let minerUID: Int?
    public let updatedAt: Date?

    public init(
        isOnline: Bool,
        uptimeSeconds: Int,
        totalPredictions: Int,
        brierScore: Double,
        subnetRank: Int,
        minerUID: Int? = nil,
        updatedAt: Date? = nil
    ) {
        self.isOnline = isOnline
        self.uptimeSeconds = max(0, uptimeSeconds)
        self.totalPredictions = max(0, totalPredictions)
        self.brierScore = brierScore
        self.subnetRank = subnetRank
        self.minerUID = minerUID
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case isOnline = "is_online"
        case uptimeSeconds = "uptime_seconds"
        case totalPredictions = "total_predictions"
        case brierScore = "brier_score"
        case subnetRank = "subnet_rank"
        case minerUID = "miner_uid"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.isOnline = try container.decode(Bool.self, forKey: .isOnline)
        self.uptimeSeconds = max(0, try container.decode(Int.self, forKey: .uptimeSeconds))
        self.totalPredictions = max(0, try container.decode(Int.self, forKey: .totalPredictions))
        self.brierScore = try container.decode(Double.self, forKey: .brierScore)
        self.subnetRank = try container.decode(Int.self, forKey: .subnetRank)
        self.minerUID = try container.decodeIfPresent(Int.self, forKey: .minerUID)
        if let rawDate = try container.decodeIfPresent(String.self, forKey: .updatedAt) {
            self.updatedAt = DateParsing.parseISO8601(rawDate)
        } else {
            self.updatedAt = nil
        }
    }

    public var formattedUptime: String {
        guard isOnline else { return "0m" }
        let days = uptimeSeconds / 86_400
        let hours = (uptimeSeconds % 86_400) / 3_600
        let minutes = (uptimeSeconds % 3_600) / 60
        if days > 0 {
            return "\(days)d \(hours)h \(minutes)m"
        }
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

    public var formattedBrierScore: String {
        String(format: "%.4f", brierScore)
    }

    public var beatsBaseline5050: Bool {
        brierScore < 0.25
    }
}

public enum DateParsing {
    public static func parseISO8601(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: trimmed) {
            return date
        }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        if let date = standard.date(from: trimmed) {
            return date
        }

        let fallback = DateFormatter()
        fallback.locale = Locale(identifier: "en_US_POSIX")
        fallback.timeZone = TimeZone(secondsFromGMT: 0)
        for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss"] {
            fallback.dateFormat = format
            if let date = fallback.date(from: trimmed) {
                return date
            }
        }
        return nil
    }
}
