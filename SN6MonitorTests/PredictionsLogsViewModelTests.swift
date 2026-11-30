import XCTest
@testable import SN6Monitor

final class PredictionsLogsViewModelTests: XCTestCase {
    @MainActor
    func testPredictionsViewModelFiltersAndSearches() async {
        let defaults = makeIsolatedUserDefaults(testName: "predictions-vm")
        let settingsStore = SettingsStore(userDefaults: defaults, tokenStore: InMemoryTokenStore())
        let items = [
            PredictionItem(id: "1", question: "Will BTC pass 120k?", probability: 0.62, status: .pending),
            PredictionItem(id: "2", question: "Will Fed cut rates?", probability: 0.80, status: .resolved, actualOutcome: true),
            PredictionItem(id: "3", question: "Will oil pass $90?", probability: 0.15, status: .resolved, actualOutcome: false)
        ]
        let client = SequenceAPIClient(predictionsResponse: .success(items))
        let vm = PredictionsViewModel(settingsStore: settingsStore, clientOverride: client)

        await vm.refresh()

        XCTAssertEqual(vm.predictions.count, 3)
        XCTAssertEqual(vm.pendingCount, 1)
        XCTAssertEqual(vm.resolvedCount, 2)
        XCTAssertNil(vm.errorMessage)

        vm.selectedFilter = .pending
        XCTAssertEqual(vm.filteredPredictions.map(\.id), ["1"])

        vm.selectedFilter = .resolved
        XCTAssertEqual(vm.filteredPredictions.map(\.id), ["2", "3"])

        vm.selectedFilter = .all
        vm.searchText = "fed"
        XCTAssertEqual(vm.filteredPredictions.map(\.id), ["2"])
    }

    @MainActor
    func testLogsViewModelFiltersByLevelAndHandlesError() async {
        let defaults = makeIsolatedUserDefaults(testName: "logs-vm")
        let settingsStore = SettingsStore(userDefaults: defaults, tokenStore: InMemoryTokenStore())
        let entries = [
            LogEntry(id: "1", level: .info, message: "Miner online"),
            LogEntry(id: "2", level: .warning, message: "RSS 429 retry"),
            LogEntry(id: "3", level: .error, message: "RPC timeout")
        ]
        let okClient = SequenceAPIClient(logsResponse: .success(entries))
        let vm = LogsViewModel(settingsStore: settingsStore, clientOverride: okClient)

        await vm.refresh()
        XCTAssertEqual(vm.entries.count, 3)
        XCTAssertNotNil(vm.lastRefreshedAt)

        vm.selectedLevel = .error
        XCTAssertEqual(vm.filteredEntries.map(\.id), ["3"])

        vm.selectedLevel = .all
        vm.searchText = "429"
        XCTAssertEqual(vm.filteredEntries.map(\.id), ["2"])

        let failingClient = SequenceAPIClient(logsResponse: .failure(APIError.serverError(statusCode: 503, message: "Unavailable")))
        let failingVM = LogsViewModel(settingsStore: settingsStore, clientOverride: failingClient)
        await failingVM.refresh()
        XCTAssertTrue(failingVM.entries.isEmpty)
        XCTAssertNotNil(failingVM.errorMessage)
    }
}
