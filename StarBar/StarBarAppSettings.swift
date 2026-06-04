import Foundation

enum StarBarAppSettings {
    static let demoModeKey = "com.brian.starbar.demoMode.enabled.v1"
    static let demoModeDidChangeNotification = Notification.Name("com.brian.starbar.demoModeDidChange")
    static let forceRealAccessKey = "com.brian.starbar.forceRealAccess.enabled.v1"
    static let forceRealAccessDidChangeNotification = Notification.Name("com.brian.starbar.forceRealAccessDidChange")
    static let pingMenuBarColorCodingKey = "com.brian.starbar.menuBar.pingColorCoding.enabled.v1"
    static let pingMenuBarColorCodingDidChangeNotification = Notification.Name("com.brian.starbar.pingMenuBarColorCodingDidChange")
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
            isStoredDemoModeEnabled && !isRealAccessUnlockedForTesting
        }
        set {
            let previousValue = isDemoModeEnabled
            UserDefaults.standard.set(newValue, forKey: demoModeKey)
            postDemoModeChangeIfNeeded(previousValue: previousValue)
        }
    }

    static var isRealAccessUnlockedForTesting: Bool {
        get {
            #if DEBUG
            if let override = ProcessInfo.processInfo.environment["STARBAR_FORCE_REAL_ACCESS"],
               ["1", "true", "yes"].contains(override.lowercased()) {
                return true
            }

            return UserDefaults.standard.bool(forKey: forceRealAccessKey)
            #else
            return false
            #endif
        }
        set {
            #if DEBUG
            let previousDemoMode = isDemoModeEnabled
            let previousValue = isRealAccessUnlockedForTesting
            UserDefaults.standard.set(newValue, forKey: forceRealAccessKey)

            if previousValue != newValue {
                NotificationCenter.default.post(
                    name: forceRealAccessDidChangeNotification,
                    object: nil,
                    userInfo: ["isRealAccessUnlockedForTesting": newValue]
                )
            }

            postDemoModeChangeIfNeeded(previousValue: previousDemoMode)
            #endif
        }
    }

    static var isStoredDemoModeEnabled: Bool {
        UserDefaults.standard.bool(forKey: demoModeKey)
    }

    static var isPingMenuBarColorCodingEnabled: Bool {
        get {
            UserDefaults.standard.bool(forKey: pingMenuBarColorCodingKey)
        }
        set {
            let previousValue = isPingMenuBarColorCodingEnabled
            UserDefaults.standard.set(newValue, forKey: pingMenuBarColorCodingKey)

            guard previousValue != newValue else {
                return
            }

            NotificationCenter.default.post(
                name: pingMenuBarColorCodingDidChangeNotification,
                object: nil,
                userInfo: ["isPingMenuBarColorCodingEnabled": newValue]
            )
        }
    }

    private static func postDemoModeChangeIfNeeded(previousValue: Bool) {
        let nextValue = isDemoModeEnabled
        guard previousValue != nextValue else {
            return
        }

        NotificationCenter.default.post(
            name: demoModeDidChangeNotification,
            object: nil,
            userInfo: ["isDemoModeEnabled": nextValue]
        )
    }
}
