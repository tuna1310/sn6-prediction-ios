import Foundation

public enum MinerAlert: Equatable, Sendable {
    case minerOffline
    case brierScoreDegraded(previous: Double, current: Double, delta: Double)
    case brierThresholdExceeded(current: Double, threshold: Double)

    public var identifier: String {
        switch self {
        case .minerOffline:
            return "sn6monitor.alert.offline"
        case .brierScoreDegraded:
            return "sn6monitor.alert.brier_degraded"
        case .brierThresholdExceeded:
            return "sn6monitor.alert.brier_threshold"
        }
    }

    public var title: String {
        switch self {
        case .minerOffline:
            return "SN6 Miner Offline"
        case .brierScoreDegraded:
            return "Brier Score Degraded"
        case .brierThresholdExceeded:
            return "Brier Score Above Threshold"
        }
    }

    public var body: String {
        switch self {
        case .minerOffline:
            return "Your Bittensor Subnet 6 miner is currently reporting OFFLINE. Check your VPS immediately."
        case .brierScoreDegraded(let previous, let current, let delta):
            return String(
                format: "Brier Score worsened by +%.4f (from %.4f to %.4f). Lower is better.",
                delta, previous, current
            )
        case .brierThresholdExceeded(let current, let threshold):
            return String(
                format: "Current Brier Score is %.4f, exceeding your alert limit of %.4f.",
                current, threshold
            )
        }
    }
}

public struct AlertEvaluationSnapshot: Equatable, Sendable {
    public let previousOnline: Bool?
    public let previousBrierScore: Double?

    public init(previousOnline: Bool?, previousBrierScore: Double?) {
        self.previousOnline = previousOnline
        self.previousBrierScore = previousBrierScore
    }
}

public struct AlertEvaluator: Sendable {
    private static let epsilon = 1e-9

    public init() {}

    /// Evaluates miner status changes against user-configured thresholds.
    /// Lower Brier Score is better: alerts trigger if miner goes offline,
    /// Brier Score worsens (increases) by >= deltaThreshold, or crosses > maxThreshold.
    public func evaluate(
        current: MinerStatus,
        snapshot: AlertEvaluationSnapshot,
        brierDegradationDelta: Double,
        brierMaxThreshold: Double
    ) -> [MinerAlert] {
        var alerts: [MinerAlert] = []

        if !current.isOnline && snapshot.previousOnline != false {
            alerts.append(.minerOffline)
        }

        if let currentBrier = current.brierScore {
            if let previousBrier = snapshot.previousBrierScore {
                let delta = currentBrier - previousBrier
                if delta + Self.epsilon >= brierDegradationDelta && brierDegradationDelta > 0 {
                    alerts.append(
                        .brierScoreDegraded(
                            previous: previousBrier,
                            current: currentBrier,
                            delta: delta
                        )
                    )
                }
            }

            let crossedThreshold: Bool
            if let previousBrier = snapshot.previousBrierScore {
                crossedThreshold = previousBrier <= brierMaxThreshold && currentBrier > brierMaxThreshold
            } else {
                crossedThreshold = currentBrier > brierMaxThreshold
            }

            if crossedThreshold && brierMaxThreshold > 0 {
                alerts.append(
                    .brierThresholdExceeded(
                        current: currentBrier,
                        threshold: brierMaxThreshold
                    )
                )
            }
        }

        return alerts
    }
}
