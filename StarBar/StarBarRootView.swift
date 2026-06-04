import SwiftUI

enum StarBarScreen: String, CaseIterable, Identifiable, Hashable {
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
        case .home: "StarBar"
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
        case .throughput: "arrow.up.arrow.down"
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

struct StarBarRootView: View {
    @ObservedObject var store: StarBarStore
    @ObservedObject var licenseController: StarBarLicenseController
    let openSystemSettings: () -> Void
    let openLicenseKeyWindow: () -> Void
    let openFeedbackWindow: () -> Void
    let quit: () -> Void
    var initialScreen: StarBarScreen = .home
    var showsMenuBarConfigurationPanel: Bool = true

    @State private var navigationPath: [StarBarScreen]

    init(
        store: StarBarStore,
        licenseController: StarBarLicenseController = StarBarLicenseController(),
        openSystemSettings: @escaping () -> Void,
        openLicenseKeyWindow: @escaping () -> Void = {},
        openFeedbackWindow: @escaping () -> Void = {},
        quit: @escaping () -> Void,
        initialScreen: StarBarScreen = .home,
        showsMenuBarConfigurationPanel: Bool = true
    ) {
        self.store = store
        self.licenseController = licenseController
        self.openSystemSettings = openSystemSettings
        self.openLicenseKeyWindow = openLicenseKeyWindow
        self.openFeedbackWindow = openFeedbackWindow
        self.quit = quit
        self.initialScreen = initialScreen
        self.showsMenuBarConfigurationPanel = showsMenuBarConfigurationPanel
        _navigationPath = State(initialValue: [initialScreen])
    }

    var body: some View {
        VStack(spacing: 0) {
            StarBarHeader(
                screen: screen,
                snapshot: store.snapshot,
                isDemoMode: store.isDemoModeEnabled,
                openLicenseKeyWindow: openLicenseKeyWindow,
                goBack: goBack
            )

            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: 0)
                            .id(StarBarScrollAnchor.top)

                        switch screen {
                        case .home:
                            MenuBarConfigurablePage(
                                mode: .status,
                                snapshot: store.snapshot,
                                panelHorizontalPadding: 18,
                                showsMenuBarConfigurationPanel: showsMenuBarConfigurationPanel,
                                showMenuBarConfiguration: { navigate(.menuBar) }
                            ) {
                                HomeDashboardView(
                                    snapshot: store.snapshot,
                                    navigate: navigate,
                                    openFeedback: openFeedbackWindow,
                                    quit: quit
                                )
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
                            MenuBarConfigurablePage(mode: .ping, snapshot: store.snapshot, showsMenuBarConfigurationPanel: showsMenuBarConfigurationPanel, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                PingSuccessDetailScreen(snapshot: store.snapshot)
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .latency:
                            MenuBarConfigurablePage(mode: .latency, snapshot: store.snapshot, showsMenuBarConfigurationPanel: showsMenuBarConfigurationPanel, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                LatencyDetailScreen(snapshot: store.snapshot)
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .powerDraw:
                            MenuBarConfigurablePage(mode: .power, snapshot: store.snapshot, showsMenuBarConfigurationPanel: showsMenuBarConfigurationPanel, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                PowerDrawDetailScreen(snapshot: store.snapshot)
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .throughput:
                            MenuBarConfigurablePage(mode: .throughput, snapshot: store.snapshot, showsMenuBarConfigurationPanel: showsMenuBarConfigurationPanel, showMenuBarConfiguration: { navigate(.menuBar) }) {
                                ThroughputDetailScreen(snapshot: store.snapshot, navigate: navigate)
                            }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                        case .events:
                            MenuBarConfigurablePage(mode: .events, snapshot: store.snapshot, showsMenuBarConfigurationPanel: showsMenuBarConfigurationPanel, showMenuBarConfiguration: { navigate(.menuBar) }) {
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
                            HardwareModelsScreen(snapshot: store.snapshot)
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
                                licenseController: licenseController,
                                openLicenseKeyWindow: openLicenseKeyWindow,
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
                .onChange(of: screen) { _, _ in
                    DispatchQueue.main.async {
                        scrollProxy.scrollTo(StarBarScrollAnchor.top, anchor: .top)
                    }
                }
            }
        }
        .frame(width: 430, height: 620)
        .background(StarBarTheme.background)
        .foregroundStyle(StarBarTheme.primaryText)
        .preferredColorScheme(.dark)
        .task(id: screen) {
            await refreshLicenseStatusIfNeeded()
        }
    }

    private var screen: StarBarScreen {
        navigationPath.last ?? .home
    }

    private func navigate(_ next: StarBarScreen) {
        navigationPath.append(next)
        if next == .obstructions {
            store.refresh(includeObstructionMap: true)
        }
    }

    private func refreshLicenseStatusIfNeeded() async {
        guard screen == .settings else {
            return
        }

        await licenseController.validateStoredLicenseIfDue(force: true)
    }

    private func goBack() {
        if navigationPath.count > 1 {
            navigationPath.removeLast()
        } else if screen != .home {
            navigationPath = [.home]
        }
    }
}

private enum StarBarScrollAnchor: Hashable {
    case top
}

private struct MenuBarConfigurablePage<Content: View>: View {
    var mode: MenuBarDisplayMode
    var snapshot: StarlinkSnapshot
    var panelHorizontalPadding: CGFloat = 0
    var showsMenuBarConfigurationPanel: Bool = true
    var showMenuBarConfiguration: () -> Void = {}
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsMenuBarConfigurationPanel {
                MenuBarDisplayPanel(mode: mode, snapshot: snapshot, showMenuBarConfiguration: showMenuBarConfiguration)
                    .padding(.horizontal, panelHorizontalPadding)
            }

            content()
        }
    }
}

private struct StarBarHeader: View {
    var screen: StarBarScreen
    var snapshot: StarlinkSnapshot
    var isDemoMode: Bool
    var openLicenseKeyWindow: () -> Void
    var goBack: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: goBack) {
                ZStack {
                    Circle()
                        .stroke(StarBarTheme.border, lineWidth: 1)
                        .frame(width: 30, height: 30)
                    Image(systemName: screen == .home ? "line.3.horizontal" : "chevron.left")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(StarBarTheme.primaryText)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 0) {
                Text(screen == .home ? snapshot.dishDisplayId : screen.title)
                    .font(StarBarTypography.headerTitle)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(screen == .home ? snapshot.productLabel : (snapshot.refreshedAt.map { "Updated \($0.formatted(date: .omitted, time: .shortened))" } ?? "Waiting for telemetry"))
                    .font(StarBarTypography.headerSubtitle)
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isDemoMode {
                DemoModeBadge(openLicenseKeyWindow: openLicenseKeyWindow)
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, 18)
        .padding(.top, 9)
        .padding(.bottom, 5)
    }
}

private struct DemoModeBadge: View {
    var openLicenseKeyWindow: () -> Void

    var body: some View {
        Button(action: openLicenseKeyWindow) {
            HStack(spacing: 7) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Demo Mode")
                        .font(StarBarFonts.bold(10))
                    Text("All Data Simulated")
                        .font(StarBarFonts.regular(8))
                        .opacity(0.68)
                }

                HStack(spacing: 3) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 8, weight: .semibold))
                    Text("Unlock")
                        .font(StarBarFonts.bold(9))
                }
                .padding(.horizontal, 6)
                .frame(height: 18)
                .background(Color.black.opacity(0.15), in: Capsule())
            }
            .foregroundStyle(Color.black)
            .padding(.leading, 10)
            .padding(.trailing, 6)
            .frame(height: 34)
            .background(StarBarTheme.accent, in: Capsule())
            .overlay {
                Capsule()
                    .stroke(Color.black.opacity(0.14), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .starBarPointingHandCursor()
        .fixedSize()
    }
}

struct MenuBarView: View {
    @ObservedObject var store: StarBarStore
    @ObservedObject var licenseController: StarBarLicenseController
    let openSettings: () -> Void
    var openLicenseKeyWindow: () -> Void = {}
    var openFeedbackWindow: () -> Void = {}
    let quit: () -> Void
    var initialScreen: StarBarScreen = .home

    var body: some View {
        StarBarRootView(
            store: store,
            licenseController: licenseController,
            openSystemSettings: openSettings,
            openLicenseKeyWindow: openLicenseKeyWindow,
            openFeedbackWindow: openFeedbackWindow,
            quit: quit,
            initialScreen: initialScreen
        )
    }
}

#Preview {
    MenuBarView(
        store: StarBarStore(),
        licenseController: StarBarLicenseController(),
        openSettings: {},
        quit: {}
    )
}
