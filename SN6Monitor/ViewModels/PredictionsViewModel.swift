import Foundation
#if canImport(Combine)
import Combine
#endif

public enum PredictionFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case pending = "Pending"
    case resolved = "Resolved"

    public var id: String { rawValue }
}

@MainActor
public final class PredictionsViewModel: ObservableObject {
    @Published public private(set) var predictions: [PredictionItem] = []
    @Published public var selectedFilter: PredictionFilter = .all
    @Published public var searchText: String = ""
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var errorMessage: String?

    private let settingsStore: SettingsStore
    private let clientOverride: APIClientProtocol?
    private let defaultLimit: Int

    public init(
        settingsStore: SettingsStore,
        clientOverride: APIClientProtocol? = nil,
        defaultLimit: Int = 50
    ) {
        self.settingsStore = settingsStore
        self.clientOverride = clientOverride
        self.defaultLimit = defaultLimit
    }

    public var isUsingMockData: Bool {
        settingsStore.useMockData
    }

    public var filteredPredictions: [PredictionItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return predictions.filter { item in
            let matchesFilter: Bool
            switch selectedFilter {
            case .all:
                matchesFilter = true
            case .pending:
                matchesFilter = item.status == .pending
            case .resolved:
                matchesFilter = item.status == .resolved
            }
            guard matchesFilter else { return false }
            guard !query.isEmpty else { return true }
            return item.question.lowercased().contains(query) || item.id.lowercased().contains(query)
        }
    }

    public var pendingCount: Int {
        predictions.filter { $0.status == .pending }.count
    }

    public var resolvedCount: Int {
        predictions.filter { $0.status == .resolved }.count
    }

    public func loadIfNeeded() async {
        guard predictions.isEmpty && !isLoading else { return }
        await refresh()
    }

    public func refresh(limit: Int? = nil) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let client = clientOverride ?? settingsStore.makeAPIClient()
        do {
            self.predictions = try await client.fetchPredictions(limit: limit ?? defaultLimit)
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
}
