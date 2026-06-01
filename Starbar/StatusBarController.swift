import AppKit
import Combine
import SwiftUI

struct ThroughputMenuBarMetrics {
    var amountRightEdge: CGFloat
    var unitLeftEdge: CGFloat
    var totalWidth: CGFloat
}

@MainActor
final class StatusBarController: NSObject {
    private static let onboardingCompletedKey = "com.brian.starbar.onboarding.completed.v1"

    private let store = StarbarStore()
    private let popover = NSPopover()
    private var statusItems: [MenuBarDisplayMode: NSStatusItem] = [:]
    private var currentStatusModes: [MenuBarDisplayMode] = []
    private var eventMonitor: EventMonitor?
    private var snapshotCancellable: AnyCancellable?
    private var settingsCancellable: AnyCancellable?
    private var onboardingWindow: NSWindow?
    private var currentPopoverScreen = StarbarScreen.home

    func start() {
        syncStatusItems(with: MenuBarDisplayMode.storedOrder)
        configurePopover()
        configureEventMonitor()
        configureStoreObservation()
        store.start()
        showOnboardingIfNeeded()
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 500, height: 720)
        setPopoverContent(initialScreen: .home)
    }

    private func setPopoverContent(initialScreen: StarbarScreen) {
        currentPopoverScreen = initialScreen
        popover.contentViewController = NSHostingController(
            rootView: MenuBarView(
                store: store,
                openSettings: { [weak self] in
                    self?.openSettings()
                },
                quit: {
                    NSApp.terminate(nil)
                },
                initialScreen: initialScreen
            )
        )
    }

    private func configureStoreObservation() {
        snapshotCancellable = store.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] snapshot in
                self?.updateStatusItem(for: snapshot)
            }

        settingsCancellable = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else {
                    return
                }
                self.syncStatusItems(with: MenuBarDisplayMode.storedOrder)
                self.updateStatusItem(for: self.store.snapshot)
            }
    }

    private func configureEventMonitor() {
        eventMonitor = EventMonitor(mask: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.popover.isShown else {
                return
            }

            self.closePopover()
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        let anchor = sender as? NSView
        let mode = mode(for: anchor)
        let initialScreen = mode?.destinationScreen ?? .home

        if popover.isShown {
            if initialScreen == currentPopoverScreen {
                closePopover()
            } else {
                openPopover(anchor: anchor, initialScreen: initialScreen)
            }
        } else {
            openPopover(anchor: anchor, initialScreen: initialScreen)
        }
    }

    private func openPopover(anchor: NSView? = nil, initialScreen: StarbarScreen = .home) {
        guard let button = anchor ?? firstStatusButton else {
            return
        }

        if popover.isShown {
            popover.performClose(nil)
        }

        setPopoverContent(initialScreen: initialScreen)
        store.refresh(includeObstructionMap: initialScreen == .obstructions)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        eventMonitor?.start()
    }

    private func closePopover() {
        popover.performClose(nil)
        eventMonitor?.stop()
    }

    private func openSettings() {
        closePopover()
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private var firstStatusButton: NSStatusBarButton? {
        MenuBarDisplayMode.storedOrder.compactMap { statusItems[$0]?.button }.first
            ?? statusItems.values.compactMap(\.button).first
    }

    private func syncStatusItems(with modes: [MenuBarDisplayMode]) {
        let orderedModes = modes.isEmpty ? MenuBarDisplayMode.defaultOrder : modes

        guard orderedModes != currentStatusModes else {
            updateStatusItem(for: store.snapshot)
            return
        }

        for item in statusItems.values {
            NSStatusBar.system.removeStatusItem(item)
        }
        statusItems.removeAll()

        for mode in orderedModes {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = "com.brian.starbar.statusItem.\(mode.rawValue).v1"
            item.isVisible = true
            if let button = item.button {
                button.identifier = NSUserInterfaceItemIdentifier(mode.rawValue)
                button.imagePosition = .imageLeading
                button.action = #selector(togglePopover(_:))
                button.target = self
            }
            statusItems[mode] = item
        }

        currentStatusModes = orderedModes
        updateStatusItem(for: store.snapshot)
    }

    private func mode(for anchor: NSView?) -> MenuBarDisplayMode? {
        guard let identifier = anchor?.identifier?.rawValue else {
            return nil
        }

        return MenuBarDisplayMode(rawValue: identifier)
    }

    private func showOnboardingIfNeeded() {
        guard UserDefaults.standard.bool(forKey: Self.onboardingCompletedKey) == false else {
            return
        }

        NSApp.setActivationPolicy(.regular)

        let controller = NSHostingController(
            rootView: StarbarOnboardingView(
                openStarbar: { [weak self] in
                    self?.completeOnboarding(openPopover: true)
                },
                dismiss: { [weak self] in
                    self?.dismissOnboarding(markComplete: false)
                }
            )
        )
        let window = NSWindow(contentViewController: controller)
        window.title = "Welcome to Starbar"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 540, height: 560))
        window.center()
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        onboardingWindow = window

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func completeOnboarding(openPopover: Bool) {
        dismissOnboarding(markComplete: true)

        guard openPopover else {
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.openPopover()
        }
    }

    private func dismissOnboarding(markComplete: Bool) {
        if markComplete {
            UserDefaults.standard.set(true, forKey: Self.onboardingCompletedKey)
        }

        onboardingWindow?.delegate = nil
        onboardingWindow?.close()
        onboardingWindow = nil
        NSApp.setActivationPolicy(.accessory)
    }

    private func updateStatusItem(for snapshot: StarlinkSnapshot) {
        for mode in MenuBarDisplayMode.storedOrder {
            guard let statusItem = statusItems[mode], let button = statusItem.button else {
                continue
            }

            statusItem.length = Self.configureMenuBarButton(button, snapshot: snapshot, mode: mode)
            button.toolTip = "\(mode.title): \(snapshot.primaryIssue)"
            statusItem.isVisible = true
        }
    }

    @discardableResult
    static func configureMenuBarButton(_ button: NSButton, snapshot: StarlinkSnapshot, mode: MenuBarDisplayMode) -> CGFloat {
        let image = NSImage(systemSymbolName: statusIconName(for: snapshot, mode: mode), accessibilityDescription: snapshot.primaryIssue)
        image?.isTemplate = true
        if let stackedTitle = stackedMenuBarTitle(for: snapshot, mode: mode) {
            button.image = nil
            button.alignment = .center
            button.cell?.wraps = true
            button.cell?.usesSingleLineMode = false
            button.attributedTitle = stackedMenuBarTitle(stackedTitle, mode: mode)
            return stackedMenuBarWidth(for: stackedTitle, mode: mode)
        }

        button.image = image
        button.alignment = .natural
        button.cell?.wraps = false
        button.cell?.usesSingleLineMode = true
        button.attributedTitle = NSAttributedString(string: "")
        button.title = " \(snapshot.menuBarTitle(mode: mode))"
        return NSStatusItem.variableLength
    }

    static func stackedMenuBarTitle(for snapshot: StarlinkSnapshot, mode: MenuBarDisplayMode) -> String? {
        switch mode {
        case .latency:
            return snapshot.stackedLatencyMenuBarTitle
        case .ping:
            return snapshot.stackedPingMenuBarTitle
        case .throughput:
            return snapshot.stackedThroughputMenuBarTitle
        case .status, .power, .satellite:
            return nil
        }
    }

    static func stackedMenuBarTitle(_ title: String, mode: MenuBarDisplayMode) -> NSAttributedString {
        if mode == .throughput {
            return throughputMenuBarTitle(title)
        }

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.minimumLineHeight = 10
        paragraphStyle.maximumLineHeight = 10

        let attributedTitle = NSMutableAttributedString(
            string: title,
            attributes: [
                .font: stackedMenuBarValueFont(for: mode),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraphStyle,
                .baselineOffset: -1.5
            ]
        )

        if mode != .throughput, let newlineRange = title.range(of: "\n") {
            let labelLength = title.distance(from: title.startIndex, to: newlineRange.lowerBound)
            let valueStart = title.distance(from: title.startIndex, to: newlineRange.upperBound)
            let valueLength = title.count - valueStart
            attributedTitle.addAttributes(
                [
                    .font: NSFont.systemFont(ofSize: 9, weight: .bold),
                    .baselineOffset: -0.5
                ],
                range: NSRange(location: 0, length: labelLength)
            )
            attributedTitle.addAttributes(
                [
                    .font: stackedMenuBarValueFont(for: mode),
                    .baselineOffset: -2
                ],
                range: NSRange(location: valueStart, length: valueLength)
            )
        }

        return attributedTitle
    }

    static func stackedMenuBarWidth(for title: String, mode: MenuBarDisplayMode) -> CGFloat {
        if mode == .throughput {
            return throughputMenuBarMetrics(for: title).totalWidth
        }

        let longestLineWidth = title
            .split(separator: "\n")
            .map { line -> CGFloat in
                let font = mode == .throughput || line.contains("/") || line.contains("%") || line.contains("ms")
                    ? stackedMenuBarValueFont(for: mode)
                    : NSFont.systemFont(ofSize: 9, weight: .bold)
                return NSAttributedString(string: String(line), attributes: [.font: font]).size().width
            }
            .max() ?? 34

        return ceil(longestLineWidth + (mode == .throughput ? 10 : 14))
    }

    static func throughputMenuBarTitle(_ title: String) -> NSAttributedString {
        let metrics = throughputMenuBarMetrics(for: title)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .left
        paragraphStyle.minimumLineHeight = 10.5
        paragraphStyle.maximumLineHeight = 10.5
        paragraphStyle.tabStops = [
            NSTextTab(textAlignment: .right, location: metrics.amountRightEdge),
            NSTextTab(textAlignment: .left, location: metrics.unitLeftEdge)
        ]
        paragraphStyle.defaultTabInterval = metrics.unitLeftEdge

        let attributedTitle = NSMutableAttributedString(
            string: title,
            attributes: [
                .font: throughputValueFont,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraphStyle,
                .baselineOffset: -2.25
            ]
        )
        let fullRange = NSRange(location: 0, length: attributedTitle.length)
        attributedTitle.addAttribute(.font, value: throughputValueFont, range: fullRange)

        let arrowCharacters = CharacterSet(charactersIn: "↑↓")
        let string = title as NSString
        var searchRange = NSRange(location: 0, length: string.length)
        while searchRange.length > 0 {
            let arrowRange = string.rangeOfCharacter(from: arrowCharacters, options: [], range: searchRange)
            if arrowRange.location == NSNotFound {
                break
            }
            attributedTitle.addAttributes(
                [
                    .font: throughputArrowFont,
                    .baselineOffset: -1.8
                ],
                range: arrowRange
            )
            let nextLocation = arrowRange.location + arrowRange.length
            searchRange = NSRange(location: nextLocation, length: string.length - nextLocation)
        }

        return attributedTitle
    }

    static func throughputMenuBarMetrics(for title: String) -> ThroughputMenuBarMetrics {
        let rows = title.split(separator: "\n").map { row in
            row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        }
        let amounts = rows.compactMap { $0.indices.contains(1) ? $0[1] : nil }
        let units = rows.compactMap { $0.indices.contains(2) ? $0[2] : nil }
        let amountWidth = amounts
            .map { NSAttributedString(string: $0, attributes: [.font: throughputValueFont]).size().width }
            .max() ?? 22
        let unitWidth = units
            .map { NSAttributedString(string: $0, attributes: [.font: throughputValueFont]).size().width }
            .max() ?? 25

        let arrowColumnWidth: CGFloat = 11
        let arrowToAmountGap: CGFloat = 11
        let amountToUnitGap: CGFloat = 5
        let horizontalPadding: CGFloat = 9
        let amountRightEdge = arrowColumnWidth + arrowToAmountGap + amountWidth
        let unitLeftEdge = amountRightEdge + amountToUnitGap

        return ThroughputMenuBarMetrics(
            amountRightEdge: amountRightEdge,
            unitLeftEdge: unitLeftEdge,
            totalWidth: ceil(unitLeftEdge + unitWidth + horizontalPadding)
        )
    }

    static func stackedMenuBarValueFont(for mode: MenuBarDisplayMode) -> NSFont {
        switch mode {
        case .latency, .ping:
            return NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        case .throughput:
            return throughputValueFont
        case .status, .power, .satellite:
            return NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        }
    }

    static var throughputValueFont: NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
    }

    static var throughputArrowFont: NSFont {
        NSFont.systemFont(ofSize: 10.5, weight: .semibold)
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

extension StatusBarController: NSWindowDelegate {
    nonisolated func windowWillClose(_ notification: Notification) {
        Task { @MainActor [weak self] in
            self?.onboardingWindow = nil
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

private struct StarbarOnboardingView: View {
    var openStarbar: () -> Void
    var dismiss: () -> Void

    @State private var step = OnboardingStep.welcome

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch step {
            case .welcome:
                welcomeScreen
            case .menuBar:
                menuBarScreen
            }

            Spacer(minLength: 24)

            footer
        }
        .padding(28)
        .frame(width: 540, height: 560)
        .background(StarbarTheme.background)
        .preferredColorScheme(.dark)
    }

    private var welcomeScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.10))
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(.white)
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Starbar")
                        .font(StarbarFonts.bold(28))
                        .foregroundStyle(.white)
                    Text("Live Starlink telemetry in your Mac menu bar.")
                        .font(StarbarFonts.regular(15))
                        .foregroundStyle(Color.white.opacity(0.62))
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                OnboardingRow(
                    systemImage: "chart.line.uptrend.xyaxis",
                    title: "Watch the connection",
                    detail: "Latency, throughput, ping success, power draw, and recent events stay one click away."
                )
                OnboardingRow(
                    systemImage: "shippingbox",
                    title: "Explore the hardware",
                    detail: "Inspect the same Starlink hardware views and diagnostic flows from the local app."
                )
                OnboardingRow(
                    systemImage: "lock.shield",
                    title: "Local first",
                    detail: "Starbar reads the telemetry your Mac can reach on the local network."
                )
            }
            .padding(.top, 32)
        }
    }

    private var menuBarScreen: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("What do you want to see in your menu bar?")
                    .font(StarbarFonts.bold(24))
                    .foregroundStyle(.white)
                Text("Choose the metrics you want and put them in the order they should appear.")
                    .font(StarbarFonts.regular(14))
                    .foregroundStyle(Color.white.opacity(0.62))
            }

            MenuBarDisplayConfigurator()
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button(step == .welcome ? "Not now" : "Back") {
                if step == .welcome {
                    dismiss()
                } else {
                    step = .welcome
                }
            }
            .buttonStyle(.plain)
            .font(StarbarFonts.bold(14))
            .foregroundStyle(Color.white.opacity(0.68))
            .padding(.horizontal, 14)
            .frame(height: 38)

            Spacer(minLength: 0)

            Button(action: primaryAction) {
                Label(step == .welcome ? "Continue" : "Open Starbar", systemImage: step == .welcome ? "arrow.right" : "menubar.rectangle")
                    .font(StarbarFonts.bold(14))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
        }
    }

    private func primaryAction() {
        switch step {
        case .welcome:
            step = .menuBar
        case .menuBar:
            openStarbar()
        }
    }

    private enum OnboardingStep {
        case welcome
        case menuBar
    }
}

private struct OnboardingRow: View {
    var systemImage: String
    var title: String
    var detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(StarbarTheme.accent)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(StarbarFonts.bold(15))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(StarbarFonts.regular(13))
                    .foregroundStyle(Color.white.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
