import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public protocol APIClientProtocol: Sendable {
    func fetchStatus() async throws -> MinerStatus
    func fetchPredictions(limit: Int) async throws -> [PredictionItem]
    func fetchLogs(lines: Int) async throws -> [LogEntry]
}

public extension APIClientProtocol {
    func fetchPredictions() async throws -> [PredictionItem] {
        try await fetchPredictions(limit: 50)
    }

    func fetchLogs() async throws -> [LogEntry] {
        try await fetchLogs(lines: 200)
    }
}

public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPTransport {
    #if canImport(FoundationNetworking)
    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            let task = self.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let data, let response else {
                    continuation.resume(throwing: APIError.invalidResponse)
                    return
                }
                continuation.resume(returning: (data, response))
            }
            task.resume()
        }
    }
    #endif
}
