import Foundation
#if canImport(Combine)
import Combine
#endif

public enum LogLevelFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case error = "ERROR"
    case warning = "WARN"
    case info = "INFO"
    case debug = "DEBUG"

    public var id: String { rawValue }
}

@MainActor
public final class LogsViewModel: ObservableObject {
    @Published public private(set) var entries: [LogEntry] = []
    @Published public var selectedLevel: LogLevelFilter = .all
    @Published public var searchText: String = ""
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var errorMessage: String?
    @Published public private(set) var lastRefreshedAt: Date?

    private let settingsStore: SettingsStore
    private let clientOverride: APIClientProtocol?
    private let defaultLines: Int

    public init(
        settingsStore: SettingsStore,
        clientOverride: APIClientProtocol? = nil,
        defaultLines: Int = 200
    ) {
        self.settingsStore = settingsStore
        self.clientOverride = clientOverride
        self.defaultLines = defaultLines
    }

    public var isUsingMockData: Bool {
        settingsStore.useMockData
    }

    public var filteredEntries: [LogEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.filter { entry in
            let matchesLevel: Bool
            switch selectedLevel {
            case .all:
                matchesLevel = true
            case .error:
                matchesLevel = entry.level == .error
            case .warning:
                matchesLevel = entry.level == .warning
            case .info:
                matchesLevel = entry.level == .info
            case .debug:
                matchesLevel = entry.level == .debug
            }
            guard matchesLevel else { return false }
            guard !query.isEmpty else { return true }
            return entry.message.lowercased().contains(query) || entry.rawLine.lowercased().contains(query)
        }
    }

    public func loadIfNeeded() async {
        guard entries.isEmpty && !isLoading else { return }
        await refresh()
    }

    public func refresh(lines: Int? = nil) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let client = clientOverride ?? settingsStore.makeAPIClient()
        do {
            self.entries = try await client.fetchLogs(lines: lines ?? defaultLines)
            self.lastRefreshedAt = Date()
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
}
