import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct LiveAPIClient: APIClientProtocol, Sendable {
    private let baseURLString: String
    private let token: String
    private let transport: HTTPTransport
    private let timeoutInterval: TimeInterval

    public init(
        baseURLString: String,
        token: String,
        transport: HTTPTransport = URLSession.shared,
        timeoutInterval: TimeInterval = 20
    ) {
        self.baseURLString = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        self.transport = transport
        self.timeoutInterval = timeoutInterval
    }

    public func fetchStatus() async throws -> MinerStatus {
        let request = try buildRequest(path: "status", queryItems: [])
        return try await execute(request, as: MinerStatus.self)
    }

    public func fetchPredictions(limit: Int = 50) async throws -> [PredictionItem] {
        let clampedLimit = max(1, min(limit, 500))
        let request = try buildRequest(
            path: "predictions",
            queryItems: [URLQueryItem(name: "limit", value: String(clampedLimit))]
        )
        let response = try await execute(request, as: PredictionsResponse.self)
        return response.predictions
    }

    public func fetchLogs(lines: Int = 200) async throws -> [LogEntry] {
        let clampedLines = max(1, min(lines, 2_000))
        let request = try buildRequest(
            path: "logs",
            queryItems: [URLQueryItem(name: "lines", value: String(clampedLines))]
        )
        let response = try await execute(request, as: LogsResponse.self)
        return response.entries
    }

    func buildRequest(path: String, queryItems: [URLQueryItem]) throws -> URLRequest {
        guard !baseURLString.isEmpty else {
            throw APIError.missingServerConfiguration
        }
        guard !token.isEmpty else {
            throw APIError.missingToken
        }

        guard let baseURL = URL(string: baseURLString),
              let scheme = baseURL.scheme?.lowercased(),
              let host = baseURL.host,
              !host.isEmpty else {
            throw APIError.invalidBaseURL(baseURLString)
        }
        if scheme == "http" {
            throw APIError.insecureBaseURL(baseURLString)
        }
        guard scheme == "https" else {
            throw APIError.invalidBaseURL(baseURLString)
        }

        let endpointURL = baseURL.appendingPathComponent(path)
        guard var components = URLComponents(url: endpointURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidBaseURL(baseURLString)
        }
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let finalURL = components.url else {
            throw APIError.invalidBaseURL(baseURLString)
        }

        var request = URLRequest(url: finalURL)
        request.httpMethod = "GET"
        request.timeoutInterval = timeoutInterval
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func execute<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.networkFailure(redactToken(in: error.localizedDescription))
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        switch httpResponse.statusCode {
        case 200...299:
            do {
                let decoder = JSONDecoder()
                return try decoder.decode(T.self, from: data)
            } catch {
                throw APIError.decodingFailure(redactToken(in: error.localizedDescription))
            }
        case 401:
            throw APIError.unauthorized
        case 403:
            throw APIError.forbidden
        case 500...599:
            let message = Self.extractErrorMessage(from: data).map(redactToken(in:))
            throw APIError.serverError(statusCode: httpResponse.statusCode, message: message)
        default:
            throw APIError.unexpectedStatusCode(httpResponse.statusCode)
        }
    }

    private func redactToken(in text: String) -> String {
        guard !token.isEmpty else { return text }
        return text.replacingOccurrences(of: token, with: "[REDACTED]")
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        guard !data.isEmpty,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let detail = json["detail"] as? String { return detail }
        if let error = json["error"] as? String { return error }
        if let message = json["message"] as? String { return message }
        return nil
    }
}

extension LiveAPIClient: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String {
        "LiveAPIClient(baseURL: \(baseURLString), token: <redacted>)"
    }

    public var debugDescription: String {
        description
    }
}
