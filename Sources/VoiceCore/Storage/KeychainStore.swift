import Foundation
import Security
import os

public protocol SecretStore: Sendable {
    func read(account: String) -> String?
    func save(_ secret: String, account: String) throws
    func delete(account: String) throws
}

public enum SecretStoreError: LocalizedError, Sendable {
    case osStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .osStatus(let status):
            if let message = SecCopyErrorMessageString(status, nil) as String? {
                return "钥匙串操作失败：\(message)"
            }
            return "钥匙串操作失败（状态码 \(status)）"
        }
    }
}

public final class KeychainStore: SecretStore {
    public let service: String

    public init(service: String = "studio.butea.chirptype") {
        self.service = service
    }

    public func read(account: String) -> String? {
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAccount.isEmpty else { return nil }

        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: trimmedAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public func save(_ secret: String, account: String) throws {
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAccount.isEmpty else { return }

        let trimmedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedSecret.isEmpty {
            try delete(account: trimmedAccount)
            return
        }

        let data = Data(trimmedSecret.utf8)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: trimmedAccount
        ]

        let attributes: [CFString: Any] = [
            kSecValueData: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData] = data
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw SecretStoreError.osStatus(addStatus)
            }
            return
        }

        throw SecretStoreError.osStatus(updateStatus)
    }

    public func delete(account: String) throws {
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAccount.isEmpty else { return }

        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: trimmedAccount
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecretStoreError.osStatus(status)
        }
    }
}

public final class InMemorySecretStore: SecretStore {
    private let lock = OSAllocatedUnfairLock<[String: String]>(initialState: [:])

    public init(initialValues: [String: String] = [:]) {
        lock.withLock { $0 = initialValues }
    }

    public func read(account: String) -> String? {
        lock.withLock { $0[account] }
    }

    public func save(_ secret: String, account: String) throws {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        lock.withLock { storage in
            if trimmed.isEmpty {
                storage.removeValue(forKey: account)
            } else {
                storage[account] = trimmed
            }
        }
    }

    public func delete(account: String) throws {
        lock.withLock { _ = $0.removeValue(forKey: account) }
    }
}
