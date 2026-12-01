import Foundation

public enum APIError: Error, LocalizedError, Equatable, Sendable {
    case invalidBaseURL(String)
    case insecureBaseURL(String)
    case missingServerConfiguration
    case missingToken
    case unauthorized
    case forbidden
    case serverError(statusCode: Int, message: String?)
    case unexpectedStatusCode(Int)
    case invalidResponse
    case networkFailure(String)
    case decodingFailure(String)

    public var errorDescription: String? {
        switch self {
        case .invalidBaseURL(let url):
            return "Invalid server URL: \(url). Use a full HTTPS URL such as https://miner.example.com"
        case .insecureBaseURL(let url):
            return "Insecure HTTP URL is not allowed in live mode: \(url). Use https:// to protect your Bearer API token."
        case .missingServerConfiguration:
            return "Server API URL is not configured. Open Settings or enable 'Use mock data'."
        case .missingToken:
            return "API token is missing. Save your Bearer token in Settings."
        case .unauthorized:
            return "Authentication failed (HTTP 401). Check your API token in Settings."
        case .forbidden:
            return "Access denied (HTTP 403). Verify token permissions on the VPS."
        case .serverError(let statusCode, let message):
            if let message, !message.isEmpty {
                return "Server error (HTTP \(statusCode)): \(message)"
            }
            return "Server error (HTTP \(statusCode)). Check your VPS miner API."
        case .unexpectedStatusCode(let statusCode):
            return "Unexpected HTTP status code: \(statusCode)."
        case .invalidResponse:
            return "Received an invalid HTTP response from server."
        case .networkFailure(let details):
            return "Network error: \(details)"
        case .decodingFailure(let details):
            return "Failed to parse server JSON: \(details)"
        }
    }
}
