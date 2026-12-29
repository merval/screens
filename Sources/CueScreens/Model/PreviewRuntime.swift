import Foundation

/// Xcode Canvas runs in its own process. Detect it before any shared library or
/// app services initialize, including when a view is created outside a preview host.
enum PreviewRuntime {
    static var isActive: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        #else
        return false
        #endif
    }

    static var preferences: UserDefaults {
        #if DEBUG
        if isActive { return previewPreferences }
        #endif
        return .standard
    }

    #if DEBUG
    static let libraryURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("Screens-Canvas-\(UUID().uuidString)", isDirectory: true)
    static let previewPreferences = UserDefaults(suiteName: "com.churchfront.cuescreens.canvas.\(UUID().uuidString)")!
    #endif
}
