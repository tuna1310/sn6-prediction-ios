import Foundation
#if canImport(Combine)
import Combine
#endif

/// Manages non-secret settings in UserDefaults while storing the Bearer API token
/// strictly in Keychain via `TokenStoreProtocol`.
@MainActor
public final class SettingsStore: ObservableObject {
    public enum Keys {
        public static let serverBaseURL = "sn6monitor.serverBaseURL"
        public static let useMockData = "sn6monitor.useMockData"
        public static let alertsEnabled = "sn6monitor.alertsEnabled"
        public static let brierDegradationDelta = "sn6monitor.brierDegradationDelta"
        public static let brierMaxThreshold = "sn6monitor.brierMaxThreshold"
        public static let lastKnownOnline = "sn6monitor.lastKnownOnline"
        public static let lastKnownBrierScore = "sn6monitor.lastKnownBrierScore"
    }

    public static let defaultBrierDegradationDelta: Double = 0.05
    public static let defaultBrierMaxThreshold: Double = 0.25

    @Published public var serverBaseURL: String {
        didSet { userDefaults.set(serverBaseURL, forKey: Keys.serverBaseURL) }
    }

    /// Defaults to `true` so the app works immediately without a live VPS server.
    @Published public var useMockData: Bool {
        didSet { userDefaults.set(useMockData, forKey: Keys.useMockData) }
    }

    @Published public var alertsEnabled: Bool {
        didSet { userDefaults.set(alertsEnabled, forKey: Keys.alertsEnabled) }
    }

    @Published public var brierDegradationDelta: Double {
        didSet {
            let clamped = max(0.01, min(brierDegradationDelta, 0.50))
            if clamped != brierDegradationDelta {
                brierDegradationDelta = clamped
                return
            }
            userDefaults.set(clamped, forKey: Keys.brierDegradationDelta)
        }
    }

    @Published public var brierMaxThreshold: Double {
        didSet {
            let clamped = max(0.05, min(brierMaxThreshold, 1.00))
            if clamped != brierMaxThreshold {
                brierMaxThreshold = clamped
                return
            }
            userDefaults.set(clamped, forKey: Keys.brierMaxThreshold)
        }
    }

    @Published public private(set) var hasSavedToken: Bool

    private let userDefaults: UserDefaults
    private let tokenStore: TokenStoreProtocol
    private let mockClientFactory: () -> APIClientProtocol

    public init(
        userDefaults: UserDefaults = .standard,
        tokenStore: TokenStoreProtocol = KeychainService(),
        mockClientFactory: @escaping () -> APIClientProtocol = { MockAPIClient() }
    ) {
        self.userDefaults = userDefaults
        self.tokenStore = tokenStore
        self.mockClientFactory = mockClientFactory

        self.serverBaseURL = userDefaults.string(forKey: Keys.serverBaseURL) ?? ""
        if userDefaults.object(forKey: Keys.useMockData) != nil {
            self.useMockData = userDefaults.bool(forKey: Keys.useMockData)
        } else {
            self.useMockData = true
        }

        if userDefaults.object(forKey: Keys.alertsEnabled) != nil {
            self.alertsEnabled = userDefaults.bool(forKey: Keys.alertsEnabled)
        } else {
            self.alertsEnabled = true
        }

        let storedDelta = userDefaults.object(forKey: Keys.brierDegradationDelta) as? Double
        self.brierDegradationDelta = storedDelta ?? Self.defaultBrierDegradationDelta

        let storedMax = userDefaults.object(forKey: Keys.brierMaxThreshold) as? Double
        self.brierMaxThreshold = storedMax ?? Self.defaultBrierMaxThreshold

        let existingToken = (try? tokenStore.readToken()) ?? nil
        self.hasSavedToken = !(existingToken?.isEmpty ?? true)
    }

    public func readToken() throws -> String? {
        try tokenStore.readToken()
    }

    public func saveToken(_ token: String) throws {
        try tokenStore.saveToken(token)
        let current = try tokenStore.readToken()
        hasSavedToken = !(current?.isEmpty ?? true)
    }

    public func deleteToken() throws {
        try tokenStore.deleteToken()
        hasSavedToken = false
    }

    public func loadAlertSnapshot() -> AlertEvaluationSnapshot {
        let online: Bool? = userDefaults.object(forKey: Keys.lastKnownOnline) != nil
            ? userDefaults.bool(forKey: Keys.lastKnownOnline)
            : nil
        let brier: Double? = userDefaults.object(forKey: Keys.lastKnownBrierScore) as? Double
        return AlertEvaluationSnapshot(previousOnline: online, previousBrierScore: brier)
    }

    public func persistAlertSnapshot(from status: MinerStatus) {
        userDefaults.set(status.isOnline, forKey: Keys.lastKnownOnline)
        if let brierScore = status.brierScore {
            userDefaults.set(brierScore, forKey: Keys.lastKnownBrierScore)
        }
    }

    public func resetAlertSnapshot() {
        userDefaults.removeObject(forKey: Keys.lastKnownOnline)
        userDefaults.removeObject(forKey: Keys.lastKnownBrierScore)
    }

    public func makeAPIClient() -> APIClientProtocol {
        if useMockData {
            return mockClientFactory()
        }
        let token = (try? tokenStore.readToken()) ?? ""
        return LiveAPIClient(baseURLString: serverBaseURL, token: token)
    }
}
