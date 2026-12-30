import Foundation
import LocalAuthentication
import ScreensCompatibility
import Security

/// API keys live in the login keychain, never in the library or show.json.
enum Keychain {
    private static let service = "com.churchfront.cuescreens"
    private static let accessLock = NSRecursiveLock()

    /// File-based macOS keychains do not honor LAContext's interactionNotAllowed.
    /// Scope the legacy switch and serialize our keychain calls so another request cannot
    /// accidentally inherit it. Failure to suppress interaction must never fall back to a dialog.
    /// https://developer.apple.com/documentation/security/seckeychainsetuserinteractionallowed(_:)
    static func withoutInteraction<T>(unavailable: T, _ body: () -> T) -> T {
        accessLock.lock()
        defer { accessLock.unlock() }
        var previous = DarwinBoolean(true)
        guard screensGetKeychainInteraction(&previous) == errSecSuccess,
              screensSetKeychainInteraction(false) == errSecSuccess else { return unavailable }
        defer { screensSetKeychainInteraction(previous.boolValue) }
        return body()
    }

    static func getSilently(_ account: String) -> String? {
        withoutInteraction(unavailable: nil) { get(account, migrate: false) }
    }

    /// Connection badges need only existence, never the secret or an authentication prompt.
    static func contains(_ account: String) -> Bool {
        withoutInteraction(unavailable: false) { containsWithoutInteraction(account) }
    }

    private static func containsWithoutInteraction(_ account: String) -> Bool {
        let services = [service] + (UserDefaults.standard.bool(forKey: "keychainMigrated." + account) ? [] : Migration.oldBundleIDs)
        return services.contains { name in
            let context = LAContext()
            context.interactionNotAllowed = true
            // https://developer.apple.com/documentation/security/ksecreturnattributes
            // https://developer.apple.com/documentation/security/ksecuseauthenticationcontext
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: name,
                kSecAttrAccount as String: account,
                kSecReturnAttributes as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne,
                kSecUseAuthenticationContext as String: context,
            ]
            let status = SecItemCopyMatching(query as CFDictionary, nil)
            return status == errSecSuccess || status == errSecInteractionNotAllowed
                || status == errSecInteractionRequired || status == errSecAuthFailed
        }
    }

    static func get(_ account: String) -> String? {
        get(account, migrate: true)
    }

    private static func get(_ account: String, migrate: Bool) -> String? {
        accessLock.lock()
        defer { accessLock.unlock() }
        let current = read(account, service: service)
        if let s = current.value { return s }
        // A denied or cancelled read must not start another prompt for an older service name.
        guard current.status == errSecItemNotFound else { return nil }
        // Saved before the rename: copy it under the new name, once (the old entry stays,
        // and a key cleared later doesn't come back from it).
        let flag = "keychainMigrated." + account
        guard !UserDefaults.standard.bool(forKey: flag) else { return nil }
        for name in Migration.oldBundleIDs {
            let old = read(account, service: name)
            if let s = old.value {
                if migrate {
                    set(account, s)
                    UserDefaults.standard.set(true, forKey: flag)
                }
                return s
            }
            guard old.status == errSecItemNotFound else { return nil }
        }
        if migrate { UserDefaults.standard.set(true, forKey: flag) }
        return nil
    }

    private static func read(_ account: String, service: String) -> (value: String?, status: OSStatus) {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        guard status == errSecSuccess,
              let data = out as? Data, let s = String(data: data, encoding: .utf8), !s.isEmpty else { return (nil, status) }
        return (s, status)
    }

    static func set(_ account: String, _ value: String) {
        accessLock.lock()
        defer { accessLock.unlock() }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { SecItemDelete(base as CFDictionary); return }
        // Updating the value retains the item's existing access permissions.
        let changes = [kSecValueData as String: Data(v.utf8)]
        let status = SecItemUpdate(base as CFDictionary, changes as CFDictionary)
        guard status == errSecItemNotFound else { return }
        var add = base
        add[kSecValueData as String] = Data(v.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }

    static let anthropic = "anthropic-api-key"
    static let webRemote = "web-remote-password"
    static let openAI = "openai-api-key"
}

/// Assistant preferences that are not secrets.
enum AssistantPrefs {
    static var claudeModel: String {
        get { UserDefaults.standard.string(forKey: "claudeModel") ?? "claude-opus-5-5" }
        set { UserDefaults.standard.set(newValue, forKey: "claudeModel") }
    }
    static var effort: String {
        get { UserDefaults.standard.string(forKey: "claudeEffort") ?? "medium" }
        set { UserDefaults.standard.set(newValue, forKey: "claudeEffort") }
    }
    static var imageModel: String {
        // OpenAI retired gpt-image-1 on; a library still set to it gets the current model.
        get {
            let saved = UserDefaults.standard.string(forKey: "imageModel")?.trimmingCharacters(in: .whitespaces) ?? ""
            return saved.isEmpty || saved == "gpt-image-1" ? "gpt-image-2.6-sunburst" : saved
        }
        set { UserDefaults.standard.set(newValue, forKey: "imageModel") }
    }
}
