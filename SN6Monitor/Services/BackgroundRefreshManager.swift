import Foundation
#if canImport(BackgroundTasks)
import BackgroundTasks
#endif

/// Schedules best-effort iOS background refreshes via BGAppRefreshTask to check
/// miner online status and Brier Score degradation when the app is suspended.
public final class BackgroundRefreshManager: @unchecked Sendable {
    public static let taskIdentifier = "com.sn6monitor.app.refresh"

    private let evaluator = AlertEvaluator()
    private let notificationService: NotificationClientProtocol
    private let tokenStore: TokenStoreProtocol
    private let userDefaults: UserDefaults

    public init(
        notificationService: NotificationClientProtocol = NotificationService(),
        tokenStore: TokenStoreProtocol = KeychainService(),
        userDefaults: UserDefaults = .standard
    ) {
        self.notificationService = notificationService
        self.tokenStore = tokenStore
        self.userDefaults = userDefaults
    }

    public func register() {
        #if canImport(BackgroundTasks) && os(iOS)
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.taskIdentifier,
            using: nil
        ) { [weak self] task in
            guard let appRefreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self?.handle(task: appRefreshTask)
        }
        #endif
    }

    public func scheduleNextRefresh() {
        #if canImport(BackgroundTasks) && os(iOS)
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
        #endif
    }

    #if canImport(BackgroundTasks) && os(iOS)
    private func handle(task: BGAppRefreshTask) {
        scheduleNextRefresh()

        let operation = Task {
            let success = await self.performBackgroundCheck()
            task.setTaskCompleted(success: success)
        }

        task.expirationHandler = {
            operation.cancel()
        }
    }
    #endif

    public func performBackgroundCheck() async -> Bool {
        let alertsEnabled: Bool
        if userDefaults.object(forKey: SettingsStore.Keys.alertsEnabled) != nil {
            alertsEnabled = userDefaults.bool(forKey: SettingsStore.Keys.alertsEnabled)
        } else {
            alertsEnabled = true
        }
        guard alertsEnabled else { return true }

        let useMock: Bool
        if userDefaults.object(forKey: SettingsStore.Keys.useMockData) != nil {
            useMock = userDefaults.bool(forKey: SettingsStore.Keys.useMockData)
        } else {
            useMock = true
        }

        let client: APIClientProtocol
        if useMock {
            client = MockAPIClient(simulatedDelayNanoseconds: 0)
        } else {
            let baseURL = userDefaults.string(forKey: SettingsStore.Keys.serverBaseURL) ?? ""
            let token = (try? tokenStore.readToken()) ?? ""
            client = LiveAPIClient(baseURLString: baseURL, token: token)
        }

        do {
            let status = try await client.fetchStatus()
            let previousOnline: Bool? = userDefaults.object(forKey: SettingsStore.Keys.lastKnownOnline) != nil
                ? userDefaults.bool(forKey: SettingsStore.Keys.lastKnownOnline)
                : nil
            let previousBrier = userDefaults.object(forKey: SettingsStore.Keys.lastKnownBrierScore) as? Double

            let deltaThreshold = (userDefaults.object(forKey: SettingsStore.Keys.brierDegradationDelta) as? Double)
                ?? SettingsStore.defaultBrierDegradationDelta
            let maxThreshold = (userDefaults.object(forKey: SettingsStore.Keys.brierMaxThreshold) as? Double)
                ?? SettingsStore.defaultBrierMaxThreshold

            let alerts = evaluator.evaluate(
                current: status,
                snapshot: AlertEvaluationSnapshot(
                    previousOnline: previousOnline,
                    previousBrierScore: previousBrier
                ),
                brierDegradationDelta: deltaThreshold,
                brierMaxThreshold: maxThreshold
            )

            for alert in alerts {
                await notificationService.send(alert: alert)
            }

            userDefaults.set(status.isOnline, forKey: SettingsStore.Keys.lastKnownOnline)
            if let brierScore = status.brierScore {
                userDefaults.set(brierScore, forKey: SettingsStore.Keys.lastKnownBrierScore)
            }
            return true
        } catch {
            return false
        }
    }
}
