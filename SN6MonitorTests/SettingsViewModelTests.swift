import XCTest
@testable import SN6Monitor

final class SettingsViewModelTests: XCTestCase {
    @MainActor
    func testDefaultsEnableMockDataAndConfigureExpectedBrierThresholds() {
        let defaults = makeIsolatedUserDefaults(testName: "settings-defaults")
        let tokenStore = InMemoryTokenStore()
        let store = SettingsStore(userDefaults: defaults, tokenStore: tokenStore)

        XCTAssertTrue(store.useMockData)
        XCTAssertEqual(store.brierDegradationDelta, 0.05, accuracy: 1e-6)
        XCTAssertEqual(store.brierMaxThreshold, 0.25, accuracy: 1e-6)
        XCTAssertFalse(store.hasSavedToken)
    }

    @MainActor
    func testSavingTokenUsesKeychainAndNeverWritesToUserDefaults() throws {
        let defaults = makeIsolatedUserDefaults(testName: "settings-keychain")
        let tokenStore = InMemoryTokenStore()
        let store = SettingsStore(userDefaults: defaults, tokenStore: tokenStore)
        let vm = SettingsViewModel(settingsStore: store, notificationService: SpyNotificationService())

        let secretToken = "sn6-super-secret-token-xyz"
        vm.useMockData = false
        vm.serverURLInput = "https://miner.myvps.example.com"
        vm.tokenInput = secretToken
        vm.brierDegradationDelta = 0.08
        vm.brierMaxThreshold = 0.22

        vm.saveSettings()

        XCTAssertNil(vm.errorFeedback)
        XCTAssertTrue(vm.hasSavedToken)
        XCTAssertEqual(vm.tokenInput, "")
        XCTAssertEqual(try tokenStore.readToken(), secretToken)
        XCTAssertEqual(store.brierDegradationDelta, 0.08, accuracy: 1e-6)
        XCTAssertEqual(store.brierMaxThreshold, 0.22, accuracy: 1e-6)

        // Verify token never leaked into any UserDefaults value
        let allDefaultsValues = defaults.dictionaryRepresentation().values.map { "\($0)" }
        XCTAssertFalse(allDefaultsValues.contains(where: { $0.contains(secretToken) }))

        vm.clearSavedToken()
        XCTAssertFalse(vm.hasSavedToken)
        XCTAssertNil(try tokenStore.readToken())
    }

    @MainActor
    func testInvalidURLBlockedWhenLiveModeEnabled() {
        let defaults = makeIsolatedUserDefaults(testName: "settings-invalid-url")
        let store = SettingsStore(userDefaults: defaults, tokenStore: InMemoryTokenStore())
        let vm = SettingsViewModel(settingsStore: store, notificationService: SpyNotificationService())

        vm.useMockData = false
        vm.serverURLInput = "not-a-valid-url"
        vm.saveSettings()

        XCTAssertNotNil(vm.errorFeedback)
    }
}
