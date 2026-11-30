import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import SN6Monitor

final class InMemoryTokenStore: TokenStoreProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    init(initialToken: String? = nil) {
        self.token = initialToken
    }

    func saveToken(_ token: String) throws {
        lock.lock()
        defer { lock.unlock() }
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        self.token = trimmed.isEmpty ? nil : trimmed
    }

    func readToken() throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }

    func deleteToken() throws {
        lock.lock()
        defer { lock.unlock() }
        token = nil
    }
}

final class SpyNotificationService: NotificationClientProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var sentAlerts: [MinerAlert] = []
    var permissionGranted: Bool = true
    var permissionStatusText: String = "Allowed"

    func requestAuthorization() async -> Bool {
        permissionGranted
    }

    func authorizationStatusDescription() async -> String {
        permissionStatusText
    }

    func send(alert: MinerAlert) async {
        lock.lock()
        defer { lock.unlock() }
        sentAlerts.append(alert)
    }

    func recordedAlerts() -> [MinerAlert] {
        lock.lock()
        defer { lock.unlock() }
        return sentAlerts
    }
}

final class StubHTTPTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var handler: @Sendable (URLRequest) throws -> (Data, URLResponse)
    private var capturedRequests: [URLRequest] = []

    init(handler: @escaping @Sendable (URLRequest) throws -> (Data, URLResponse)) {
        self.handler = handler
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lock.lock()
        capturedRequests.append(request)
        let currentHandler = handler
        lock.unlock()
        return try currentHandler(request)
    }

    func allRequests() -> [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return capturedRequests
    }
}

final class SequenceAPIClient: APIClientProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var statusResponses: [Result<MinerStatus, Error>]
    private var predictionsResponse: Result<[PredictionItem], Error>
    private var logsResponse: Result<[LogEntry], Error>

    init(
        statusResponses: [Result<MinerStatus, Error>] = [.success(MockAPIClient.defaultStatus)],
        predictionsResponse: Result<[PredictionItem], Error> = .success(MockAPIClient.defaultPredictions),
        logsResponse: Result<[LogEntry], Error> = .success(MockAPIClient.defaultLogs)
    ) {
        self.statusResponses = statusResponses
        self.predictionsResponse = predictionsResponse
        self.logsResponse = logsResponse
    }

    func fetchStatus() async throws -> MinerStatus {
        lock.lock()
        let next: Result<MinerStatus, Error>
        if statusResponses.count > 1 {
            next = statusResponses.removeFirst()
        } else {
            next = statusResponses.first ?? .success(MockAPIClient.defaultStatus)
        }
        lock.unlock()
        return try next.get()
    }

    func fetchPredictions(limit: Int) async throws -> [PredictionItem] {
        let items = try predictionsResponse.get()
        return Array(items.prefix(limit))
    }

    func fetchLogs(lines: Int) async throws -> [LogEntry] {
        let entries = try logsResponse.get()
        return Array(entries.suffix(lines))
    }
}

func makeIsolatedUserDefaults(testName: String = UUID().uuidString) -> UserDefaults {
    let suiteName = "com.sn6monitor.tests.\(testName).\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
}
