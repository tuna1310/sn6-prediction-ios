import XCTest
@testable import SN6Monitor

final class DashboardViewModelTests: XCTestCase {
    @MainActor
    func testRefreshLoadsStatusAndPersistsSnapshot() async {
        let defaults = makeIsolatedUserDefaults(testName: "dashboard-load")
        let settingsStore = SettingsStore(userDefaults: defaults, tokenStore: InMemoryTokenStore())
        let notifications = SpyNotificationService()
        let expected = MinerStatus(
            isOnline: true,
            uptimeSeconds: 7200,
            totalPredictions: 99,
            brierScore: 0.175,
            subnetRank: 8
        )
        let client = SequenceAPIClient(statusResponses: [.success(expected)])
        let vm = DashboardViewModel(
            settingsStore: settingsStore,
            notificationService: notifications,
            clientOverride: client
        )

        await vm.refresh()

        XCTAssertEqual(vm.status, expected)
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
        XCTAssertTrue(notifications.recordedAlerts().isEmpty)
        XCTAssertEqual(settingsStore.loadAlertSnapshot().previousOnline, true)
        XCTAssertEqual(settingsStore.loadAlertSnapshot().previousBrierScore ?? -1, 0.175, accuracy: 1e-6)
    }

    @MainActor
    func testAlertsTriggerOnOfflineTransitionAndBrierDegradationOrThreshold() async {
        let defaults = makeIsolatedUserDefaults(testName: "dashboard-alerts")
        let settingsStore = SettingsStore(userDefaults: defaults, tokenStore: InMemoryTokenStore())
        settingsStore.alertsEnabled = true
        settingsStore.brierDegradationDelta = 0.05
        settingsStore.brierMaxThreshold = 0.25

        let notifications = SpyNotificationService()

        let healthy = MinerStatus(isOnline: true, uptimeSeconds: 5000, totalPredictions: 100, brierScore: 0.18, subnetRank: 10)
        // Jump of +0.08 (>= 0.05) AND crosses > 0.25 AND goes offline!
        let degradedOffline = MinerStatus(isOnline: false, uptimeSeconds: 0, totalPredictions: 101, brierScore: 0.26, subnetRank: 45)
        // Still offline and unchanged Brier: should NOT spam duplicate offline/threshold alerts
        let stillOffline = MinerStatus(isOnline: false, uptimeSeconds: 0, totalPredictions: 101, brierScore: 0.26, subnetRank: 46)

        let client = SequenceAPIClient(statusResponses: [
            .success(healthy),
            .success(degradedOffline),
            .success(stillOffline)
        ])

        let vm = DashboardViewModel(
            settingsStore: settingsStore,
            notificationService: notifications,
            clientOverride: client
        )

        await vm.refresh()
        XCTAssertTrue(notifications.recordedAlerts().isEmpty)

        await vm.refresh()
        let secondRefreshAlerts = notifications.recordedAlerts()
        XCTAssertEqual(secondRefreshAlerts.count, 3)
        XCTAssertTrue(secondRefreshAlerts.contains(.minerOffline))
        XCTAssertTrue(secondRefreshAlerts.contains(where: {
            if case .brierScoreDegraded = $0 { return true }
            return false
        }))
        XCTAssertTrue(secondRefreshAlerts.contains(where: {
            if case .brierThresholdExceeded = $0 { return true }
            return false
        }))

        await vm.refresh()
        // No new duplicate alerts fired on third refresh
        XCTAssertEqual(notifications.recordedAlerts().count, 3)
    }

    @MainActor
    func testRefreshSurfacesErrorWhenNetworkFails() async {
        let defaults = makeIsolatedUserDefaults(testName: "dashboard-error")
        let settingsStore = SettingsStore(userDefaults: defaults, tokenStore: InMemoryTokenStore())
        let client = SequenceAPIClient(statusResponses: [.failure(APIError.networkFailure("Timed out"))])
        let vm = DashboardViewModel(settingsStore: settingsStore, clientOverride: client)

        await vm.refresh()

        XCTAssertNil(vm.status)
        XCTAssertNotNil(vm.errorMessage)
        XCTAssertTrue(vm.errorMessage?.contains("Timed out") == true)
        XCTAssertFalse(vm.isLoading)
    }

    @MainActor
    func testRefreshWithNullMetricsDisplaysNAAndStillTriggersOfflineAlert() async {
        let defaults = makeIsolatedUserDefaults(testName: "dashboard-null-metrics")
        let settingsStore = SettingsStore(userDefaults: defaults, tokenStore: InMemoryTokenStore())
        settingsStore.alertsEnabled = true
        let notifications = SpyNotificationService()

        let onlineSparse = MinerStatus(
            isOnline: true,
            uptimeSeconds: nil,
            totalPredictions: nil,
            brierScore: nil,
            subnetRank: nil
        )
        let offlineSparse = MinerStatus(
            isOnline: false,
            uptimeSeconds: nil,
            totalPredictions: nil,
            brierScore: nil,
            subnetRank: nil
        )

        let client = SequenceAPIClient(statusResponses: [
            .success(onlineSparse),
            .success(offlineSparse)
        ])
        let vm = DashboardViewModel(
            settingsStore: settingsStore,
            notificationService: notifications,
            clientOverride: client
        )

        await vm.refresh()
        XCTAssertNil(vm.errorMessage)
        XCTAssertEqual(vm.status?.formattedUptime, "N/A")
        XCTAssertEqual(vm.status?.formattedTotalPredictions, "N/A")
        XCTAssertEqual(vm.status?.formattedBrierScore, "N/A")
        XCTAssertEqual(vm.status?.formattedSubnetRank, "N/A")
        XCTAssertTrue(notifications.recordedAlerts().isEmpty)

        await vm.refresh()
        XCTAssertEqual(notifications.recordedAlerts(), [.minerOffline])
    }
}
