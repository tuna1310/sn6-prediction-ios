import Foundation

public enum PredictionStatus: String, Codable, CaseIterable, Sendable {
    case pending
    case resolved

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch raw {
        case "pending", "open", "active":
            self = .pending
        case "resolved", "closed", "settled":
            self = .resolved
        default:
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported prediction status: \(raw)"
            )
        }
    }

    public var displayTitle: String {
        switch self {
        case .pending: return "Pending"
        case .resolved: return "Resolved"
        }
    }
}

public struct PredictionItem: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let question: String
    public let probability: Double?
    public let status: PredictionStatus
    public let actualOutcome: Bool?
    public let createdAt: Date?
    public let resolvedAt: Date?

    public init(
        id: String,
        question: String,
        probability: Double?,
        status: PredictionStatus,
        actualOutcome: Bool? = nil,
        createdAt: Date? = nil,
        resolvedAt: Date? = nil
    ) {
        self.id = id
        self.question = question
        if let probability, probability.isFinite {
            self.probability = min(1.0, max(0.0, probability))
        } else {
            self.probability = nil
        }
        self.status = status
        self.actualOutcome = actualOutcome
        self.createdAt = createdAt
        self.resolvedAt = resolvedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case question
        case probability
        case status
        case actualOutcome = "actual_outcome"
        case createdAt = "created_at"
        case resolvedAt = "resolved_at"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let stringID = try? container.decode(String.self, forKey: .id),
           !stringID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.id = stringID
        } else if let intID = try? container.decode(Int.self, forKey: .id) {
            self.id = String(intID)
        } else {
            self.id = UUID().uuidString
        }

        if let rawQuestion = try container.decodeIfPresent(String.self, forKey: .question)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !rawQuestion.isEmpty {
            self.question = rawQuestion
        } else {
            self.question = "N/A"
        }

        if let rawProbability = try container.decodeIfPresent(Double.self, forKey: .probability) {
            guard rawProbability.isFinite else {
                throw DecodingError.dataCorruptedError(
                    forKey: .probability,
                    in: container,
                    debugDescription: "Probability must be finite"
                )
            }
            self.probability = min(1.0, max(0.0, rawProbability))
        } else {
            self.probability = nil
        }

        self.actualOutcome = try Self.decodeOptionalOutcome(from: container)

        if let decodedStatus = try container.decodeIfPresent(PredictionStatus.self, forKey: .status) {
            self.status = decodedStatus
        } else {
            self.status = (self.actualOutcome != nil) ? .resolved : .pending
        }

        if let rawCreated = try container.decodeIfPresent(String.self, forKey: .createdAt) {
            self.createdAt = DateParsing.parseISO8601(rawCreated)
        } else {
            self.createdAt = nil
        }

        if let rawResolved = try container.decodeIfPresent(String.self, forKey: .resolvedAt) {
            self.resolvedAt = DateParsing.parseISO8601(rawResolved)
        } else {
            self.resolvedAt = nil
        }
    }

    private static func decodeOptionalOutcome(from container: KeyedDecodingContainer<CodingKeys>) throws -> Bool? {
        guard container.contains(.actualOutcome) else { return nil }
        if try container.decodeNil(forKey: .actualOutcome) {
            return nil
        }
        if let boolVal = try? container.decode(Bool.self, forKey: .actualOutcome) {
            return boolVal
        }
        if let intVal = try? container.decode(Int.self, forKey: .actualOutcome) {
            if intVal == 1 { return true }
            if intVal == 0 { return false }
        }
        if let strVal = try? container.decode(String.self, forKey: .actualOutcome) {
            switch strVal.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "yes", "true", "1":
                return true
            case "no", "false", "0":
                return false
            case "", "null", "none":
                return nil
            default:
                break
            }
        }
        throw DecodingError.dataCorruptedError(
            forKey: .actualOutcome,
            in: container,
            debugDescription: "Unsupported actual_outcome value"
        )
    }

    public var formattedProbability: String {
        guard let probability else { return "N/A" }
        return String(format: "%.2f (%.0f%%)", probability, probability * 100.0)
    }

    public var outcomeLabel: String? {
        guard let actualOutcome else { return nil }
        return actualOutcome ? "Yes" : "No"
    }

    public var itemBrierError: Double? {
        guard status == .resolved, let actualOutcome, let probability else { return nil }
        let y = actualOutcome ? 1.0 : 0.0
        let diff = probability - y
        return diff * diff
    }
}

public struct PredictionsResponse: Decodable, Sendable {
    public let predictions: [PredictionItem]

    enum CodingKeys: String, CodingKey {
        case predictions
        case items
    }

    public init(predictions: [PredictionItem]) {
        self.predictions = predictions
    }

    public init(from decoder: Decoder) throws {
        if let singleArray = try? decoder.singleValueContainer().decode([PredictionItem].self) {
            self.predictions = singleArray
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.predictions) {
            self.predictions = (try container.decodeIfPresent([PredictionItem].self, forKey: .predictions)) ?? []
        } else if container.contains(.items) {
            self.predictions = (try container.decodeIfPresent([PredictionItem].self, forKey: .items)) ?? []
        } else {
            throw DecodingError.keyNotFound(
                CodingKeys.predictions,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected top-level array or object with 'predictions' key"
                )
            )
        }
    }
}
