import Foundation
#if canImport(Combine)
import Combine
#endif

@MainActor
public final class DashboardViewModel: ObservableObject {
    @Published public private(set) var status: MinerStatus?
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var errorMessage: String?
    @Published public private(set) var lastRefreshedAt: Date?
    @Published public private(set) var triggeredAlerts: [MinerAlert] = []

    private let settingsStore: SettingsStore
    private let notificationService: NotificationClientProtocol
    private let alertEvaluator: AlertEvaluator
    private let clientOverride: APIClientProtocol?

    public init(
        settingsStore: SettingsStore,
        notificationService: NotificationClientProtocol = NotificationService(),
        alertEvaluator: AlertEvaluator = AlertEvaluator(),
        clientOverride: APIClientProtocol? = nil
    ) {
        self.settingsStore = settingsStore
        self.notificationService = notificationService
        self.alertEvaluator = alertEvaluator
        self.clientOverride = clientOverride
    }

    public var isUsingMockData: Bool {
        settingsStore.useMockData
    }

    public func loadIfNeeded() async {
        guard status == nil && !isLoading else { return }
        await refresh()
    }

    public func refresh() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let client = clientOverride ?? settingsStore.makeAPIClient()
        do {
            let fetched = try await client.fetchStatus()
            let snapshot = settingsStore.loadAlertSnapshot()
            let alerts = alertEvaluator.evaluate(
                current: fetched,
                snapshot: snapshot,
                brierDegradationDelta: settingsStore.brierDegradationDelta,
                brierMaxThreshold: settingsStore.brierMaxThreshold
            )

            self.status = fetched
            self.lastRefreshedAt = Date()
            self.triggeredAlerts = alerts

            if settingsStore.alertsEnabled {
                for alert in alerts {
                    await notificationService.send(alert: alert)
                }
            }

            settingsStore.persistAlertSnapshot(from: fetched)
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
}
