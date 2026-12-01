import Foundation
#if canImport(Combine)
import Combine
#endif

@MainActor
public final class SettingsViewModel: ObservableObject {
    @Published public var serverURLInput: String
    @Published public var tokenInput: String = ""
    @Published public var useMockData: Bool
    @Published public var alertsEnabled: Bool
    @Published public var brierDegradationDelta: Double
    @Published public var brierMaxThreshold: Double

    @Published public private(set) var hasSavedToken: Bool
    @Published public private(set) var notificationPermissionStatus: String = "Not checked"
    @Published public private(set) var statusFeedback: String?
    @Published public private(set) var errorFeedback: String?
    @Published public private(set) var isTestingConnection: Bool = false

    private let settingsStore: SettingsStore
    private let notificationService: NotificationClientProtocol
    private let testClientOverride: APIClientProtocol?

    public init(
        settingsStore: SettingsStore,
        notificationService: NotificationClientProtocol = NotificationService(),
        testClientOverride: APIClientProtocol? = nil
    ) {
        self.settingsStore = settingsStore
        self.notificationService = notificationService
        self.testClientOverride = testClientOverride

        self.serverURLInput = settingsStore.serverBaseURL
        self.useMockData = settingsStore.useMockData
        self.alertsEnabled = settingsStore.alertsEnabled
        self.brierDegradationDelta = settingsStore.brierDegradationDelta
        self.brierMaxThreshold = settingsStore.brierMaxThreshold
        self.hasSavedToken = settingsStore.hasSavedToken
    }

    public var insecureURLWarning: String? {
        guard !useMockData else { return nil }
        let trimmed = serverURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = trimmed.lowercased()
        let isHTTP = lowercased.hasPrefix("http://") || URL(string: trimmed)?.scheme?.lowercased() == "http"
        guard !trimmed.isEmpty, isHTTP else {
            return nil
        }
        return "Warning: HTTP is insecure and blocked in live mode. Use https:// to protect your Bearer API token."
    }

    public func saveSettings() {
        clearFeedback()

        let trimmedURL = serverURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !useMockData {
            guard !trimmedURL.isEmpty else {
                errorFeedback = APIError.missingServerConfiguration.localizedDescription
                return
            }
            guard let parsed = URL(string: trimmedURL),
                  let scheme = parsed.scheme?.lowercased(),
                  let host = parsed.host,
                  !host.isEmpty else {
                errorFeedback = APIError.invalidBaseURL(trimmedURL).localizedDescription
                return
            }
            if scheme == "http" {
                errorFeedback = APIError.insecureBaseURL(trimmedURL).localizedDescription
                return
            }
            guard scheme == "https" else {
                errorFeedback = APIError.invalidBaseURL(trimmedURL).localizedDescription
                return
            }
        }

        let previousMockMode = settingsStore.useMockData
        let previousURL = settingsStore.serverBaseURL

        settingsStore.serverBaseURL = trimmedURL
        settingsStore.useMockData = useMockData
        settingsStore.alertsEnabled = alertsEnabled
        settingsStore.brierDegradationDelta = brierDegradationDelta
        settingsStore.brierMaxThreshold = brierMaxThreshold

        // Sync clamped values back to UI state
        self.brierDegradationDelta = settingsStore.brierDegradationDelta
        self.brierMaxThreshold = settingsStore.brierMaxThreshold

        if previousMockMode != useMockData || previousURL != trimmedURL {
            settingsStore.resetAlertSnapshot()
        }

        let trimmedToken = tokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedToken.isEmpty {
            do {
                try settingsStore.saveToken(trimmedToken)
                tokenInput = ""
                hasSavedToken = settingsStore.hasSavedToken
            } catch {
                errorFeedback = error.localizedDescription
                return
            }
        }

        statusFeedback = "Settings saved. API token is stored securely in Keychain."
    }

    public func clearSavedToken() {
        clearFeedback()
        do {
            try settingsStore.deleteToken()
            tokenInput = ""
            hasSavedToken = settingsStore.hasSavedToken
            statusFeedback = "API token removed from Keychain."
        } catch {
            errorFeedback = error.localizedDescription
        }
    }

    public func refreshNotificationStatus() async {
        notificationPermissionStatus = await notificationService.authorizationStatusDescription()
    }

    public func requestNotificationPermission() async {
        clearFeedback()
        let granted = await notificationService.requestAuthorization()
        await refreshNotificationStatus()
        if granted {
            statusFeedback = "Local notifications enabled."
        } else {
            errorFeedback = "Notification permission was not granted. You can enable it in iOS Settings."
        }
    }

    public func testConnection() async {
        saveSettings()
        if errorFeedback != nil { return }

        isTestingConnection = true
        clearFeedback()
        defer { isTestingConnection = false }

        let client = testClientOverride ?? settingsStore.makeAPIClient()
        do {
            let status = try await client.fetchStatus()
            let modeLabel = useMockData ? "Mock" : "Live"
            let onlineLabel = status.isOnline ? "ONLINE" : "OFFLINE"
            statusFeedback = "[\(modeLabel)] Connected: \(onlineLabel), Brier \(status.formattedBrierScore), Rank \(status.formattedSubnetRank)"
        } catch {
            errorFeedback = error.localizedDescription
        }
    }

    private func clearFeedback() {
        statusFeedback = nil
        errorFeedback = nil
    }
}
