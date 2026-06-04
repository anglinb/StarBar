import Foundation

enum StarBarAppSettings {
    static let demoModeKey = "com.brian.starbar.demoMode.enabled.v1"
    static let demoModeDidChangeNotification = Notification.Name("com.brian.starbar.demoModeDidChange")
    static let starlinkTroubleshootingURL = URL(string: "https://starlink.com/support/article/8c2013d8-844d-75bc-ed2b-2d696a5834ed")!
    static let forgotLicenseURL = URL(string: "https://starbar.app/forgot-license")!
    static let purchaseURL = URL(string: "https://starbar.app/purchase")!
    static let publicRepositoryURL = URL(string: "https://github.com/anglinb/StarBar")!
    static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/anglinb/StarBar/releases/latest")!
    static let releasesURL = URL(string: "https://github.com/anglinb/StarBar/releases")!

    #if DEBUG
    static let allowsDebugDemoModeSettings = true
    #else
    static let allowsDebugDemoModeSettings = false
    #endif

    static var isDemoModeEnabled: Bool {
        get {
            UserDefaults.standard.bool(forKey: demoModeKey)
        }
        set {
            let previousValue = isDemoModeEnabled
            UserDefaults.standard.set(newValue, forKey: demoModeKey)

            guard previousValue != newValue else {
                return
            }

            NotificationCenter.default.post(
                name: demoModeDidChangeNotification,
                object: nil,
                userInfo: ["isDemoModeEnabled": newValue]
            )
        }
    }
}
