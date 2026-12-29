#if DEBUG
import Foundation
import Security

@MainActor
enum PlanningCenterCredentialsSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        let first = SettingsSectionRequest(section: .planningCenter)
        let second = SettingsSectionRequest(section: .planningCenter)
        check("settings.sectionRequestRoundTrips", SettingsSectionRequest(rawValue: first.rawValue) == first)
        check("settings.repeatedSectionRequestsDiffer", first.id != second.id && first.rawValue != second.rawValue)
        check("settings.legacySectionRequest", SettingsSectionRequest(rawValue: "planningCenter")?.section == .planningCenter)
        check("settings.invalidSectionIgnored", SettingsSectionRequest(rawValue: "unknown") == nil
              && SettingsSectionRequest(rawValue: "planningCenter:invalid") == nil)
        var highlight = SettingsSectionHighlight()
        highlight.show(first)
        highlight.show(second)
        highlight.clear(ifMatching: first.id)
        check("settings.oldTimeoutKeepsNewHighlight", highlight.request == second)
        highlight.clear(ifMatching: second.id)
        check("settings.currentTimeoutClearsHighlight", highlight.request == nil)
        highlight.show(first)
        highlight.clear()
        check("settings.leavingClearsHighlight", highlight.request == nil)

        check("pco.credentials.missingRoutesToSettings", PlanningCenter.Problem(
            message: PlanningCenter.credentialsUnavailableMessage, credentialAccessRequired: true).requiresCredentialAccess)
        check("pco.credentials.rejectedRoutesToSettings", PlanningCenter.Problem(message: "Rejected", statusCode: 401).requiresCredentialAccess)
        check("pco.credentials.permissionRoutesToSettings", PlanningCenter.Problem(message: "Forbidden", statusCode: 403).requiresCredentialAccess)
        check("pco.credentials.networkErrorDoesNotRouteToSettings", !PlanningCenter.Problem(message: "Unavailable", statusCode: 503).requiresCredentialAccess)

        // Exercise the real macOS legacy interaction switch, not only a mock credential reader.
        var before = DarwinBoolean(true)
        let beforeStatus = SecKeychainGetUserInteractionAllowed(&before)
        let suppressed = Keychain.withoutInteraction(unavailable: false) {
            var state = DarwinBoolean(true)
            return SecKeychainGetUserInteractionAllowed(&state) == errSecSuccess && !state.boolValue
                && Keychain.withoutInteraction(unavailable: false) {
                    var nested = DarwinBoolean(true)
                    return SecKeychainGetUserInteractionAllowed(&nested) == errSecSuccess && !nested.boolValue
                }
        }
        var after = DarwinBoolean(false)
        let afterStatus = SecKeychainGetUserInteractionAllowed(&after)
        check("pco.credentials.legacyInteractionSuppressed", beforeStatus == errSecSuccess && suppressed)
        check("pco.credentials.legacyInteractionRestored", afterStatus == errSecSuccess && before.boolValue == after.boolValue)

        Keychain.withoutInteraction(unavailable: ()) { lockedKeychainCheck(check) }
        let session = PlanningCenter.CredentialSession()
        var presenceReads = 0
        var secretReads = 0
        func contains(_ key: String) -> Bool { presenceReads += 1; return true }
        func read(_ key: String) -> String? {
            secretReads += 1
            return key == PlanningCenter.appIDKey ? "fixture-id" : "fixture-secret"
        }
        for _ in 0..<100 { _ = session.isSaved(contains: contains) }
        check("pco.credentials.statusDoesNotReadSecrets", presenceReads == 2 && secretReads == 0)
        var credentials: PlanningCenter.Credentials?
        for _ in 0..<100 { credentials = session.load(read: read) }
        check("pco.credentials.oncePerSession", secretReads == 2 && credentials?.appID == "fixture-id" && credentials?.secret == "fixture-secret")
        session.replace(appID: " replacement-id ", secret: " replacement-secret ")
        credentials = session.load(read: read)
        check("pco.credentials.savedTokenReplacesCache", secretReads == 2 && credentials?.appID == "replacement-id" && credentials?.secret == "replacement-secret")
        session.replace(appID: "", secret: "")
        check("pco.credentials.clearedTokenStaysCleared", session.load(read: read) == nil && !session.isSaved(contains: contains) && secretReads == 2)

        let denied = PlanningCenter.CredentialSession()
        var deniedReads = 0
        for _ in 0..<100 {
            _ = denied.isSaved(contains: { _ in true })
            _ = denied.load(read: { _ in deniedReads += 1; return nil })
        }
        check("pco.credentials.denialDoesNotReprompt", deniedReads == 1)
        denied.retry()
        let retried = denied.load(read: read)
        check("pco.credentials.explicitRetry", retried?.secret == "fixture-secret" && secretReads == 4)

        let deniedSecret = PlanningCenter.CredentialSession()
        var partialReads = 0
        for _ in 0..<100 {
            _ = deniedSecret.load(read: { key in
                partialReads += 1
                return key == PlanningCenter.appIDKey ? "fixture-id" : nil
            })
        }
        check("pco.credentials.partialDenialDoesNotReprompt", partialReads == 2)
    }

    private static func lockedKeychainCheck(_ check: (String, Bool) -> Void) {
        // Only an isolated fixture keychain is created or locked; never the user's login keychain.
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("screens-keychain-" + UUID().uuidString + ".keychain-db").path
        let password = UUID().uuidString
        var keychain: SecKeychain?
        let created = password.withCString {
            SecKeychainCreate(path, UInt32(password.utf8.count), $0, false, nil, &keychain)
        }
        guard created == errSecSuccess, let keychain else {
            check("pco.credentials.lockedKeychainNoDialog", false)
            return
        }
        defer {
            password.withCString { pointer in
                _ = SecKeychainUnlock(keychain, UInt32(password.utf8.count), pointer, true)
            }
            SecKeychainDelete(keychain)
        }
        var item: SecKeychainItem?
        let added = SecKeychainAddGenericPassword(keychain, 7, "fixture", 7, "fixture", 7, "fixture", &item)
        guard item != nil else {
            check("pco.credentials.lockedKeychainNoDialog", false)
            return
        }
        let locked = SecKeychainLock(keychain)
        let start = Date()
        let status = Keychain.withoutInteraction(unavailable: errSecParam) {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "fixture",
                kSecAttrAccount as String: "fixture",
                kSecMatchSearchList as String: [keychain],
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne,
            ]
            var value: AnyObject?
            return SecItemCopyMatching(query as CFDictionary, &value)
        }
        check("pco.credentials.lockedKeychainNoDialog", added == errSecSuccess && locked == errSecSuccess
              && (status == errSecInteractionNotAllowed || status == errSecInteractionRequired || status == errSecAuthFailed)
              && Date().timeIntervalSince(start) < 2)
    }
}
#endif
