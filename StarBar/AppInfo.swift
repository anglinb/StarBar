import Foundation

enum AppInfo {
    static let displayName = "StarBar"
    static let statusIconName = "star.fill"
    static let bundleIdentifier = "com.brian.starbar"
    static let version = bundleString("CFBundleShortVersionString", fallback: "1.0.0")
    static let buildNumber = bundleString("CFBundleVersion", fallback: "1")

    private static func bundleString(_ key: String, fallback: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              value.isEmpty == false else {
            return fallback
        }

        return value
    }
}
