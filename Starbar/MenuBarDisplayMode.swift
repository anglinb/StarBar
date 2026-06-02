import Foundation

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
        case .throughput: "arrow.down.arrow.up"
        case .ping: "checkmark.circle"
        case .events: "exclamationmark.triangle"
        case .power: "bolt"
        case .satellite: "antenna.radiowaves.left.and.right"
        }
    }

    var destinationScreen: StarbarScreen {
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
                    .filter(\.isMenuBarOption)
                    .uniqued()
                if modes.isEmpty == false {
                    return modes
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
            let modes = newValue.filter(\.isMenuBarOption).uniqued()
            let savedModes = modes.isEmpty ? defaultOrder : modes
            UserDefaults.standard.set(savedModes.map(\.rawValue).joined(separator: ","), forKey: orderedStorageKey)
            UserDefaults.standard.set(savedModes.first?.rawValue ?? MenuBarDisplayMode.latency.rawValue, forKey: storageKey)
        }
    }

    private var isMenuBarOption: Bool {
        Self.menuBarOptions.contains(self)
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
