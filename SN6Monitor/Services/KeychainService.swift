import Foundation
#if canImport(Security)
import Security
#endif

public enum KeychainError: Error, LocalizedError, Equatable, Sendable {
    case encodingFailed
    case unexpectedStatus(Int32)

    public var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Unable to encode API token for Keychain storage."
        case .unexpectedStatus(let status):
            return "Keychain operation failed with status code \(status)."
        }
    }
}

public protocol TokenStoreProtocol: Sendable {
    func saveToken(_ token: String) throws
    func readToken() throws -> String?
    func deleteToken() throws
}

/// Stores the VPS Bearer API token strictly in Apple Keychain (never in UserDefaults).
public final class KeychainService: TokenStoreProtocol, @unchecked Sendable {
    private let service: String
    private let account: String

    #if !canImport(Security)
    private let lock = NSLock()
    private var linuxFallbackToken: String?
    #endif

    public init(
        service: String = "com.sn6monitor.app.keychain",
        account: String = "vps_api_token"
    ) {
        self.service = service
        self.account = account
    }

    public func saveToken(_ token: String) throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            try deleteToken()
            return
        }

        #if canImport(Security)
        guard let data = trimmed.data(using: .utf8) else {
            throw KeychainError.encodingFailed
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus != errSecItemNotFound {
            throw KeychainError.unexpectedStatus(updateStatus)
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        // AfterFirstUnlockThisDeviceOnly allows BGAppRefreshTask checks while screen is locked.
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainError.unexpectedStatus(addStatus)
        }
        #else
        lock.lock()
        defer { lock.unlock() }
        linuxFallbackToken = trimmed
        #endif
    }

    public func readToken() throws -> String? {
        #if canImport(Security)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
        guard let data = item as? Data,
              let token = String(data: data, encoding: .utf8) else {
            return nil
        }
        return token
        #else
        lock.lock()
        defer { lock.unlock() }
        return linuxFallbackToken
        #endif
    }

    public func deleteToken() throws {
        #if canImport(Security)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
        #else
        lock.lock()
        defer { lock.unlock() }
        linuxFallbackToken = nil
        #endif
    }
}
