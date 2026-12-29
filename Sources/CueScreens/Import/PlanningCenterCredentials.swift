import Foundation

extension PlanningCenter {
    struct Credentials {
        var appID: String
        var secret: String
    }

    /// Keep both successful and denied reads for this process. Redrawing a view or requesting another
    /// page must not bring back an authentication dialog; Settings' Test button explicitly retries.
    @MainActor final class CredentialSession {
        private var presence: Bool?
        private var loaded = false
        private var cached: Credentials?

        func isSaved(contains: (String) -> Bool) -> Bool {
            if let presence { return presence }
            let saved = contains(appIDKey) && contains(secretKey)
            presence = saved
            return saved
        }

        func load(read: (String) -> String?) -> Credentials? {
            if loaded { return cached }
            loaded = true
            guard let appID = read(appIDKey), !appID.isEmpty,
                  let secret = read(secretKey), !secret.isEmpty else { return nil }
            cached = Credentials(appID: appID, secret: secret)
            presence = true
            return cached
        }

        func replace(appID: String, secret: String) {
            let id = appID.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = secret.trimmingCharacters(in: .whitespacesAndNewlines)
            cached = id.isEmpty || value.isEmpty ? nil : Credentials(appID: id, secret: value)
            loaded = true
            presence = cached != nil
        }

        func retry() {
            cached = nil
            loaded = false
            presence = nil
        }
    }

    static let credentialSession = CredentialSession()

    /// Only the explicit Settings action may open an authorization dialog.
    static func retryCredentialAccess() {
        credentialSession.retry()
        _ = credentialSession.load(read: Keychain.get)
    }
}
