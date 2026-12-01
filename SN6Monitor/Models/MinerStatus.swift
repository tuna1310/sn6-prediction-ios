import Foundation

public struct MinerStatus: Decodable, Equatable, Sendable {
    public let isOnline: Bool
    public let uptimeSeconds: Int?
    public let totalPredictions: Int?
    public let brierScore: Double?
    public let subnetRank: Int?
    public let minerUID: Int?
    public let netuid: Int?
    public let updatedAt: Date?

    public init(
        isOnline: Bool,
        uptimeSeconds: Int? = nil,
        totalPredictions: Int? = nil,
        brierScore: Double? = nil,
        subnetRank: Int? = nil,
        minerUID: Int? = nil,
        netuid: Int? = nil,
        updatedAt: Date? = nil
    ) {
        self.isOnline = isOnline
        self.uptimeSeconds = uptimeSeconds.map { max(0, $0) }
        self.totalPredictions = totalPredictions.map { max(0, $0) }
        if let brierScore, brierScore.isFinite {
            self.brierScore = brierScore
        } else {
            self.brierScore = nil
        }
        self.subnetRank = subnetRank
        self.minerUID = minerUID
        self.netuid = netuid
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case isOnline = "is_online"
        case uptimeSeconds = "uptime_seconds"
        case totalPredictions = "total_predictions"
        case brierScore = "brier_score"
        case subnetRank = "subnet_rank"
        case minerUID = "miner_uid"
        case netuid
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.isOnline = try container.decodeIfPresent(Bool.self, forKey: .isOnline) ?? false

        if let intUptime = try? container.decode(Int.self, forKey: .uptimeSeconds) {
            self.uptimeSeconds = max(0, intUptime)
        } else if let doubleUptime = try? container.decode(Double.self, forKey: .uptimeSeconds),
                  doubleUptime.isFinite {
            self.uptimeSeconds = max(0, Int(doubleUptime))
        } else {
            self.uptimeSeconds = nil
        }

        if let total = try container.decodeIfPresent(Int.self, forKey: .totalPredictions) {
            self.totalPredictions = max(0, total)
        } else {
            self.totalPredictions = nil
        }

        if let rawBrier = try container.decodeIfPresent(Double.self, forKey: .brierScore),
           rawBrier.isFinite {
            self.brierScore = rawBrier
        } else {
            self.brierScore = nil
        }

        self.subnetRank = try container.decodeIfPresent(Int.self, forKey: .subnetRank)
        self.minerUID = try container.decodeIfPresent(Int.self, forKey: .minerUID)
        self.netuid = try container.decodeIfPresent(Int.self, forKey: .netuid)
        if let rawDate = try container.decodeIfPresent(String.self, forKey: .updatedAt) {
            self.updatedAt = DateParsing.parseISO8601(rawDate)
        } else {
            self.updatedAt = nil
        }
    }

    public var formattedUptime: String {
        guard let uptimeSeconds else { return "N/A" }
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

    public var formattedTotalPredictions: String {
        guard let totalPredictions else { return "N/A" }
        return "\(totalPredictions)"
    }

    public var formattedBrierScore: String {
        guard let brierScore else { return "N/A" }
        return String(format: "%.4f", brierScore)
    }

    public var formattedSubnetRank: String {
        guard let subnetRank else { return "N/A" }
        return "#\(subnetRank)"
    }

    public var beatsBaseline5050: Bool {
        guard let brierScore else { return false }
        return brierScore < 0.25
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
