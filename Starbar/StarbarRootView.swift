import SwiftUI

enum StarbarScreen: String, CaseIterable, Identifiable {
    case home
    case menuBar
    case statistics
    case pingSuccess
    case latency
    case powerDraw
    case throughput
    case events
    case network
    case subscription
    case hardware
    case obstructions
    case alignment
    case speedTest
    case settings
    case support

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Starbar"
        case .menuBar: "Menu Bar"
        case .statistics: "Statistics"
        case .pingSuccess: "Ping success"
        case .latency: "Latency"
        case .powerDraw: "Power draw"
        case .throughput: "Throughput"
        case .events: "Events"
        case .network: "Network"
        case .subscription: "Subscription"
        case .hardware: "Hardware"
        case .obstructions: "Obstructions"
        case .alignment: "Alignment"
        case .speedTest: "Speed test"
        case .settings: "Settings"
        case .support: "Support"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "star.fill"
        case .menuBar: "menubar.rectangle"
        case .statistics: "chart.bar"
        case .pingSuccess: "checkmark.circle"
        case .latency: "waveform.path.ecg"
        case .powerDraw: "bolt"
        case .throughput: "arrow.down.arrow.up"
        case .events: "exclamationmark.triangle"
        case .network: "wifi"
        case .subscription: "creditcard"
        case .hardware: "shippingbox"
        case .obstructions: "circle.dotted"
        case .alignment: "location.north.line"
        case .speedTest: "gauge.with.dots.needle.50percent"
        case .settings: "gearshape"
        case .support: "questionmark.circle"
        }
    }
}

struct StarbarRootView: View {
    @ObservedObject var store: StarbarStore
    let openSystemSettings: () -> Void
    let quit: () -> Void
    var initialScreen: StarbarScreen = .home

    @State private var navigationPath: [StarbarScreen]

    init(
        store: StarbarStore,
        openSystemSettings: @escaping () -> Void,
        quit: @escaping () -> Void,
        initialScreen: StarbarScreen = .home
    ) {
        self.store = store
        self.openSystemSettings = openSystemSettings
        self.quit = quit
        self.initialScreen = initialScreen
        _navigationPath = State(initialValue: [initialScreen])
    }

    var body: some View {
        VStack(spacing: 0) {
            StarbarHeader(
                screen: screen,
                snapshot: store.snapshot,
                goBack: goBack
            )

            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(spacing: 0) {
                        switch screen {
                        case .home:
                            MenuBarConfigurablePage(
                                mode: .status,
                                snapshot: store.snapshot,
                                panelHorizontalPadding: 18,
                                showMenuBarConfiguration: { navigate(.menuBar) }
                            ) {
                                HomeDashboardView(snapshot: store.snapshot, navigate: navigate)
                            }
                            .padding(.top, 16)
                        case .menuBar:
                            MenuBarDisplayScreen(snapshot: store.snapshot)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .statistics:
                            StatisticsScreen(snapshot: store.snapshot, navigate: navigate)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .pingSuccess:
                            MenuBarConfigurablePage(mode: .ping, snapshot: store.snapshot, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                PingSuccessDetailScreen(snapshot: store.snapshot)
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .latency:
                            MenuBarConfigurablePage(mode: .latency, snapshot: store.snapshot, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                LatencyDetailScreen(snapshot: store.snapshot)
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .powerDraw:
                            MenuBarConfigurablePage(mode: .power, snapshot: store.snapshot, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                PowerDrawDetailScreen(snapshot: store.snapshot)
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .throughput:
                            MenuBarConfigurablePage(mode: .throughput, snapshot: store.snapshot, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                ThroughputDetailScreen(snapshot: store.snapshot, navigate: navigate)
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .events:
                            MenuBarConfigurablePage(mode: .events, snapshot: store.snapshot, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                EventsScreen(
                                    snapshot: store.snapshot,
                                    scrollToEvent: { eventID in
                                        withAnimation(.snappy(duration: 0.28)) {
                                            scrollProxy.scrollTo(eventID, anchor: .center)
                                        }
                                    }
                                )
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .network:
                            NetworkScreen(snapshot: store.snapshot)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .subscription:
                            SubscriptionScreen(snapshot: store.snapshot)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .hardware:
                            MenuBarConfigurablePage(mode: .satellite, snapshot: store.snapshot, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                HardwareModelsScreen(snapshot: store.snapshot)
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .obstructions:
                            ObstructionsScreen(snapshot: store.snapshot, navigate: navigate)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .alignment:
                            AlignmentScreen(snapshot: store.snapshot, navigate: navigate)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .speedTest:
                            SpeedTestScreen(store: store)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .settings:
                            DiagnosticSettingsScreen(
                                snapshot: store.snapshot,
                                openSystemSettings: openSystemSettings,
                                quit: quit
                            )
                            .padding(.horizontal, 18)
                            .padding(.vertical, 16)
                        case .support:
                            SupportScreen(snapshot: store.snapshot, navigate: navigate)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        }
                    }
                }
            }
        }
        .frame(width: 430, height: 620)
        .background(StarbarTheme.background)
        .foregroundStyle(StarbarTheme.primaryText)
        .preferredColorScheme(.dark)
    }

    private var screen: StarbarScreen {
        navigationPath.last ?? .home
    }

    private func navigate(_ next: StarbarScreen) {
        navigationPath.append(next)
        if next == .obstructions {
            store.refresh(includeObstructionMap: true)
        }
    }

    private func goBack() {
        if navigationPath.count > 1 {
            navigationPath.removeLast()
        } else if screen != .home {
            navigationPath = [.home]
        }
    }
}

private struct MenuBarConfigurablePage<Content: View>: View {
    var mode: MenuBarDisplayMode
    var snapshot: StarlinkSnapshot
    var panelHorizontalPadding: CGFloat = 0
    var showMenuBarConfiguration: () -> Void = {}
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MenuBarDisplayPanel(mode: mode, snapshot: snapshot, showMenuBarConfiguration: showMenuBarConfiguration)
                .padding(.horizontal, panelHorizontalPadding)

            content()
        }
    }
}

private struct StarbarHeader: View {
    var screen: StarbarScreen
    var snapshot: StarlinkSnapshot
    var goBack: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: goBack) {
                ZStack {
                    Circle()
                        .stroke(StarbarTheme.border, lineWidth: 1)
                        .frame(width: 30, height: 30)
                    Image(systemName: screen == .home ? "line.3.horizontal" : "chevron.left")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(StarbarTheme.primaryText)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 0) {
                Text(screen == .home ? snapshot.dishDisplayId : screen.title)
                    .font(StarbarTypography.headerTitle)
                    .lineLimit(1)
                Text(screen == .home ? snapshot.productLabel : (snapshot.refreshedAt.map { "Updated \($0.formatted(date: .omitted, time: .shortened))" } ?? "Waiting for telemetry"))
                    .font(StarbarTypography.headerSubtitle)
                    .foregroundStyle(StarbarTheme.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.leading, 11)
        .padding(.trailing, 18)
        .padding(.top, 9)
        .padding(.bottom, 5)
    }
}

struct MenuBarView: View {
    @ObservedObject var store: StarbarStore
    let openSettings: () -> Void
    let quit: () -> Void
    var initialScreen: StarbarScreen = .home

    var body: some View {
        StarbarRootView(
            store: store,
            openSystemSettings: openSettings,
            quit: quit,
            initialScreen: initialScreen
        )
    }
}

#Preview {
    MenuBarView(store: StarbarStore(), openSettings: {}, quit: {})
}
