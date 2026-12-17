import CryptoKit
import Foundation
import Security

// 令牌只持久化在设备钥匙串中。旧版缓存只在 H5 成功接收后清理。
final class DeviceStorage {
    // 本地调试与线上安装可能使用同一 Bundle ID，不能混用会话、草稿或迁移标记。
    #if DEBUG && MOKI_LOCAL
    private let defaults = UserDefaults(suiteName: "com.moki.dinner.local")!
    private let service = (Bundle.main.bundleIdentifier ?? "com.moki.dinner") + ".local"
    #else
    private let defaults = UserDefaults.standard
    private let service = Bundle.main.bundleIdentifier ?? "com.moki.dinner"
    #endif
    private let installed = "moki.hasDeviceSession"
    private let draftStored = "moki.hasRegistrationDraft"
    private let legacyToken = "moki.authToken"
    private let legacyNotes = "moki.settings.savedRequests"
    private let legacyBlocked = "moki.settings.blockedPeople"
    private let importOwner = "moki.legacyStorageOwner"
    private var legacyChatKey: String?
    private func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    func load() throws -> String {
        if let old = defaults.string(forKey: legacyToken)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !old.isEmpty {
            // 旧版的笔记和黑名单未分账号，只有原登录凭证通过服务端验证后才允许迁入。
            defaults.set(cacheKey(old), forKey: importOwner)
            try save(old)
            return old
        }
        // 卸载应用不会同步移除钥匙串项目，新安装时不复用上次登录。
        guard defaults.bool(forKey: installed) else { return "" }
        return try read("moki.session")
    }

    // 草稿和会话使用不同的钥匙串项目，临时凭证不可作为访问令牌。
    func loadDraft() throws -> String {
        guard defaults.bool(forKey: draftStored) else { return "" }
        return try read("moki.registration")
    }

    func saveDraft(_ draft: String) throws {
        guard draft.utf8.count <= 32768 else { throw BridgeError.invalid }
        if draft.isEmpty {
            try remove("moki.registration")
            defaults.removeObject(forKey: draftStored)
            return
        }
        try write(draft, to: "moki.registration")
        defaults.set(true, forKey: draftStored)
    }

    private func read(_ account: String) throws -> String {
        var lookup = query(account)
        lookup[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &item)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else { throw BridgeError.storage }
        return value
    }

    func save(_ token: String) throws {
        guard !token.isEmpty, token.utf8.count <= 4096 else { throw BridgeError.invalid }
        try write(token, to: "moki.session")
        defaults.set(true, forKey: installed)
        defaults.removeObject(forKey: legacyToken)
    }

    private func write(_ value: String, to account: String) throws {
        let query = query(account)
        let values: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            for (key, value) in values { item[key] = value }
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw BridgeError.storage }
    }

    func clear() throws {
        defaults.removeObject(forKey: installed)
        defaults.removeObject(forKey: legacyToken)
        legacyChatKey = nil
        try remove("moki.session")
    }

    private func remove(_ account: String) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw BridgeError.storage }
    }

    private func cacheKey(_ token: String) -> String {
        let digest = SHA256.hash(data: Data(token.utf8))
        return "moki.chatSessionCache." + digest.map { String(format: "%02x", $0) }.joined()
    }

    func readLegacy() throws -> [String: Any] {
        let token = try load()
        guard !token.isEmpty else { throw BridgeError.invalid }
        var result: [String: Any] = [:]
        let key = cacheKey(token)
        guard defaults.string(forKey: importOwner) == key else { return [:] }
        if let data = defaults.data(forKey: key) {
            let cache = try PropertyListSerialization.propertyList(from: data, format: nil)
            guard JSONSerialization.isValidJSONObject(cache) else { throw BridgeError.storage }
            result["chat"] = cache
        }
        legacyChatKey = key
        if let data = defaults.data(forKey: legacyNotes) { result["notes"] = String(data: data, encoding: .utf8) }
        if let data = defaults.data(forKey: legacyBlocked) { result["blocked"] = String(data: data, encoding: .utf8) }
        return result
    }

    func finishImport() {
        guard let legacyChatKey else { return }
        defaults.removeObject(forKey: legacyChatKey)
        defaults.removeObject(forKey: importOwner)
        defaults.removeObject(forKey: legacyNotes)
        defaults.removeObject(forKey: legacyBlocked)
        self.legacyChatKey = nil
    }
}
