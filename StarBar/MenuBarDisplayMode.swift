import Foundation
import CoreGraphics

enum MenuBarDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case status
    case latency
    case throughput
    case ping
    case events
    case power
    case satellite

    static let storageKey = "menuBarDisplayMode"
    static let orderedStorageKey = "menuBarDisplayModes"
    static let didChangeNotification = Notification.Name("com.brian.starbar.menuBarDisplayModesDidChange")
    static let defaultOrder: [MenuBarDisplayMode] = [.latency, .throughput, .ping]
    static let menuBarOptions: [MenuBarDisplayMode] = [.status, .latency, .throughput, .ping, .events, .power]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .status: "Status"
        case .latency: "Latency"
        case .throughput: "Throughput"
        case .ping: "Ping"
        case .events: "Events & outages"
        case .power: "Power"
        case .satellite: "Satellite"
        }
    }

    var detail: String {
        switch self {
        case .status: "Online, degraded, or current issue"
        case .latency: "Latest Starlink latency in ms"
        case .throughput: "Live down/up traffic"
        case .ping: "Recent ping success"
        case .events: "Recent outage event count"
        case .power: "Current terminal power draw"
        case .satellite: "Tracked satellite when available"
        }
    }

    var systemImage: String {
        switch self {
        case .status: "checkmark.seal"
        case .latency: "waveform.path.ecg"
        case .throughput: "arrow.up.arrow.down"
        case .ping: "checkmark.circle"
        case .events: "exclamationmark.triangle"
        case .power: "bolt"
        case .satellite: "antenna.radiowaves.left.and.right"
        }
    }

    var destinationScreen: StarBarScreen {
        switch self {
        case .status:
            return .home
        case .latency:
            return .latency
        case .throughput:
            return .throughput
        case .ping:
            return .pingSuccess
        case .events:
            return .events
        case .power:
            return .powerDraw
        case .satellite:
            return .hardware
        }
    }

    static var stored: MenuBarDisplayMode {
        get {
            let rawValue = UserDefaults.standard.string(forKey: storageKey)
            return rawValue.flatMap(MenuBarDisplayMode.init(rawValue:)) ?? .latency
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: storageKey)
            storedOrder = [newValue]
        }
    }

    static var storedOrder: [MenuBarDisplayMode] {
        get {
            if let rawValue = UserDefaults.standard.string(forKey: orderedStorageKey), rawValue.isEmpty == false {
                let modes = rawValue
                    .split(separator: ",")
                    .compactMap { MenuBarDisplayMode(rawValue: String($0)) }
                let normalizedModes = normalizedMenuBarOrder(modes, fallbackToDefault: false)
                if normalizedModes.isEmpty == false {
                    return normalizedModes
                }
            }

            if let legacyRawValue = UserDefaults.standard.string(forKey: storageKey),
               let legacyMode = MenuBarDisplayMode(rawValue: legacyRawValue),
               legacyMode.isMenuBarOption {
                return [legacyMode]
            }

            return defaultOrder
        }
        set {
            let savedModes = normalizedMenuBarOrder(newValue)
            UserDefaults.standard.set(savedModes.map(\.rawValue).joined(separator: ","), forKey: orderedStorageKey)
            UserDefaults.standard.set(savedModes.first?.rawValue ?? MenuBarDisplayMode.latency.rawValue, forKey: storageKey)
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    static func normalizedMenuBarOrder(
        _ modes: [MenuBarDisplayMode],
        fallbackToDefault: Bool = true
    ) -> [MenuBarDisplayMode] {
        let normalizedModes = modes.filter(\.isMenuBarOption).uniqued()
        if normalizedModes.isEmpty, fallbackToDefault {
            return defaultOrder
        }
        return normalizedModes
    }

    static func toggledMenuBarOrder(
        _ mode: MenuBarDisplayMode,
        in modes: [MenuBarDisplayMode]
    ) -> [MenuBarDisplayMode] {
        guard mode.isMenuBarOption else {
            return normalizedMenuBarOrder(modes)
        }

        var normalizedModes = normalizedMenuBarOrder(modes)
        if normalizedModes.contains(mode) {
            guard normalizedModes.count > 1 else {
                return normalizedModes
            }

            normalizedModes.removeAll { $0 == mode }
        } else {
            normalizedModes.append(mode)
        }

        return normalizedModes
    }

    static func visualMenuBarOrder(from storedModes: [MenuBarDisplayMode]) -> [MenuBarDisplayMode] {
        Array(storedModes.reversed())
    }

    static func storedMenuBarOrder(fromVisualOrder visualModes: [MenuBarDisplayMode]) -> [MenuBarDisplayMode] {
        Array(visualModes.reversed())
    }

    static func visualMenuBarPosition(of mode: MenuBarDisplayMode, in storedModes: [MenuBarDisplayMode]) -> Int? {
        guard let storedIndex = storedModes.firstIndex(of: mode) else {
            return nil
        }

        return storedModes.count - storedIndex
    }

    private var isMenuBarOption: Bool {
        Self.menuBarOptions.contains(self)
    }
}

enum MenuBarDisplayPresentation {
    static let eventsMenuBarWidth: CGFloat = 82

    static func stackedMenuBarTitle(for snapshot: StarlinkSnapshot, mode: MenuBarDisplayMode) -> String? {
        switch mode {
        case .latency:
            return snapshot.stackedLatencyMenuBarTitle
        case .ping:
            return snapshot.stackedPingMenuBarTitle
        case .throughput:
            return snapshot.stackedThroughputMenuBarTitle
        case .power:
            return "POWER\n\(snapshot.menuBarTitle(mode: .power))"
        case .status, .events, .satellite:
            return nil
        }
    }

    static func statusIconName(for snapshot: StarlinkSnapshot, mode: MenuBarDisplayMode) -> String {
        if mode != .status {
            return mode.systemImage
        }

        switch snapshot.health {
        case .healthy:
            return "checkmark.seal.fill"
        case .degraded:
            return "exclamationmark.triangle.fill"
        case .offline:
            return "wifi.slash"
        case .unavailable:
            return "questionmark.circle"
        }
    }
}

enum PingMenuBarColorBand: Equatable, Sendable {
    case good
    case warning
    case poor
    case unavailable

    static func band(forPingSuccessPercent percent: Double?) -> PingMenuBarColorBand {
        guard let percent, percent.isFinite else {
            return .unavailable
        }

        if percent >= 96 {
            return .good
        }
        if percent > 90 {
            return .warning
        }
        return .poor
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
