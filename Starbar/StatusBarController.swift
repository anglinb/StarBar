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
    private var speedTestCancellable: AnyCancellable?
    private var settingsCancellable: AnyCancellable?
    private var onboardingWindow: NSWindow?
    private var currentPopoverScreen = StarbarScreen.home
    private var currentPopoverMode: MenuBarDisplayMode?
    private var speedTestMenuBarMode: MenuBarDisplayMode?
    private var wasSpeedTestRunning = false
    private var speedTestMenuBarRevertTask: Task<Void, Never>?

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

        speedTestCancellable = Publishers.Merge3(
            store.$nativeSpeedTest,
            store.$clientInternetSpeedTest,
            store.$clientRouterSpeedTest
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
            guard let self else {
                return
            }
            self.updateStatusItem(for: self.store.snapshot)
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
        let initialScreen = destinationScreen(for: mode)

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

    private func destinationScreen(for mode: MenuBarDisplayMode?) -> StarbarScreen {
        if let mode, mode == speedTestMenuBarMode, menuBarSpeedTestState != nil {
            return .speedTest
        }

        return mode?.destinationScreen ?? .home
    }

    private func openPopover(anchor: NSView? = nil, initialScreen: StarbarScreen = .home) {
        guard let button = anchor ?? firstStatusButton else {
            return
        }
        currentPopoverMode = mode(for: button)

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
        let activeSpeedTestState = menuBarSpeedTestState
        let isSpeedTestRunning = activeSpeedTestState?.isRunning == true
        let didJustFinishSpeedTest = wasSpeedTestRunning && isSpeedTestRunning == false && activeSpeedTestState != nil

        if isSpeedTestRunning {
            speedTestMenuBarRevertTask?.cancel()
            speedTestMenuBarRevertTask = nil
            if wasSpeedTestRunning == false {
                speedTestMenuBarMode = currentPopoverMode ?? MenuBarDisplayMode.storedOrder.first ?? .throughput
            }
        } else if didJustFinishSpeedTest {
            scheduleSpeedTestMenuBarRevert()
        } else if activeSpeedTestState == nil {
            speedTestMenuBarRevertTask?.cancel()
            speedTestMenuBarRevertTask = nil
            speedTestMenuBarMode = nil
        }
        wasSpeedTestRunning = isSpeedTestRunning

        for mode in MenuBarDisplayMode.storedOrder {
            guard let statusItem = statusItems[mode], let button = statusItem.button else {
                continue
            }
            let speedTestState = mode == speedTestMenuBarMode ? activeSpeedTestState : nil

            statusItem.length = Self.configureMenuBarButton(
                button,
                snapshot: snapshot,
                mode: mode,
                speedTestState: speedTestState
            )
            button.toolTip = "\(mode.title): \(snapshot.primaryIssue)"
            statusItem.isVisible = true
        }
    }

    private func scheduleSpeedTestMenuBarRevert() {
        speedTestMenuBarRevertTask?.cancel()
        speedTestMenuBarRevertTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(15))
            } catch {
                return
            }

            await MainActor.run {
                guard let self else {
                    return
                }
                self.speedTestMenuBarMode = nil
                self.speedTestMenuBarRevertTask = nil
                self.updateStatusItem(for: self.store.snapshot)
            }
        }
    }

    private var menuBarSpeedTestState: NativeSpeedTestState? {
        let states = [
            store.nativeSpeedTest,
            store.clientInternetSpeedTest,
            store.clientRouterSpeedTest
        ]

        return states.first(where: \.isRunning)
            ?? states.first { $0.phase == .complete }
    }

    @discardableResult
    static func configureMenuBarButton(
        _ button: NSButton,
        snapshot: StarlinkSnapshot,
        mode: MenuBarDisplayMode,
        speedTestState: NativeSpeedTestState? = nil
    ) -> CGFloat {
        button.font = normalMenuBarFont
        button.image = nil
        button.title = ""
        button.attributedTitle = NSAttributedString(string: "")
        button.alignment = .center
        button.cell?.wraps = false
        button.cell?.usesSingleLineMode = true

        let length = menuBarWidth(for: snapshot, mode: mode, speedTestState: speedTestState)
        installMenuBarContentView(in: button, snapshot: snapshot, mode: mode, speedTestState: speedTestState)
        return length
    }

    private static func installMenuBarContentView(
        in button: NSButton,
        snapshot: StarlinkSnapshot,
        mode: MenuBarDisplayMode,
        speedTestState: NativeSpeedTestState?
    ) {
        button.subviews
            .compactMap { $0 as? MenuBarButtonContentView }
            .forEach { $0.removeFromSuperview() }

        let contentView = MenuBarButtonContentView(snapshot: snapshot, mode: mode, speedTestState: speedTestState)
        contentView.frame = button.bounds
        contentView.autoresizingMask = [.width, .height]
        button.addSubview(contentView)
    }

    static func menuBarWidth(
        for snapshot: StarlinkSnapshot,
        mode: MenuBarDisplayMode,
        speedTestState: NativeSpeedTestState? = nil
    ) -> CGFloat {
        if let title = speedTestMenuBarTitle(for: speedTestState) {
            return speedTestMenuBarMetrics(for: title).totalWidth
        }

        if mode == .events {
            return eventsMenuBarWidth
        }

        if let stackedTitle = stackedMenuBarTitle(for: snapshot, mode: mode) {
            return stackedMenuBarWidth(for: stackedTitle, mode: mode)
        }

        let iconWidth: CGFloat = 11
        let iconTextGap: CGFloat = 6
        let horizontalPadding: CGFloat = 14
        let titleWidth = NSAttributedString(
            string: snapshot.menuBarTitle(mode: mode),
            attributes: [.font: normalMenuBarFont]
        ).size().width

        return ceil(iconWidth + iconTextGap + titleWidth + horizontalPadding)
    }

    static func speedTestMenuBarTitle(for state: NativeSpeedTestState?) -> String? {
        guard let state,
              state.isRunning || state.phase == .complete else {
            return nil
        }

        let result = state.result
        return [
            "↓\t\(formatSpeedTestSpeed(result?.downloadMbps))\tMbps",
            "↑\t\(formatSpeedTestSpeed(result?.uploadMbps))\tMbps",
            "P\t\(formatSpeedTestLatency(result?.latencyMs))\tms"
        ].joined(separator: "\n")
    }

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

    static func stackedMenuBarTitle(_ title: String, mode: MenuBarDisplayMode) -> NSAttributedString {
        if mode == .throughput {
            return throughputMenuBarTitle(title)
        }

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.minimumLineHeight = 9
        paragraphStyle.maximumLineHeight = 9

        let attributedTitle = NSMutableAttributedString(
            string: title,
            attributes: [
                .font: stackedMenuBarValueFont(for: mode),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraphStyle,
                .baselineOffset: -2.8
            ]
        )

        if mode != .throughput, let newlineRange = title.range(of: "\n") {
            let labelLength = title.distance(from: title.startIndex, to: newlineRange.lowerBound)
            let valueStart = title.distance(from: title.startIndex, to: newlineRange.upperBound)
            let valueLength = title.count - valueStart
            attributedTitle.addAttributes(
                [
                    .font: stackedMenuBarLabelFont,
                    .baselineOffset: -1.8
                ],
                range: NSRange(location: 0, length: labelLength)
            )
            attributedTitle.addAttributes(
                [
                    .font: stackedMenuBarValueFont(for: mode),
                    .baselineOffset: -3.1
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
                    : stackedMenuBarLabelFont
                return NSAttributedString(string: String(line), attributes: [.font: font]).size().width
            }
            .max() ?? 34

        return ceil(longestLineWidth + (mode == .throughput ? 10 : 14))
    }

    static func throughputMenuBarTitle(_ title: String) -> NSAttributedString {
        let metrics = throughputMenuBarMetrics(for: title)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .left
        paragraphStyle.minimumLineHeight = 9.25
        paragraphStyle.maximumLineHeight = 9.25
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
                .baselineOffset: -3.1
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
                    .baselineOffset: -2.7
                ],
                range: arrowRange
            )
            let nextLocation = arrowRange.location + arrowRange.length
            searchRange = NSRange(location: nextLocation, length: string.length - nextLocation)
        }

        return attributedTitle
    }

    static func throughputMenuBarMetrics(for title: String) -> ThroughputMenuBarMetrics {
        tabularMenuBarMetrics(
            for: title,
            valueFont: throughputValueFont,
            seedAmounts: ["000", "0.0"],
            seedUnits: ["KB/s", "MB/s"],
            labelColumnWidth: 8,
            horizontalPadding: 8
        )
    }

    static func speedTestMenuBarMetrics(for title: String) -> ThroughputMenuBarMetrics {
        tabularMenuBarMetrics(
            for: title,
            valueFont: speedTestValueFont,
            seedAmounts: ["000", "00.0", "--"],
            seedUnits: ["Mbps", "ms"],
            labelColumnWidth: 8,
            horizontalPadding: 7
        )
    }

    private static func tabularMenuBarMetrics(
        for title: String,
        valueFont: NSFont,
        seedAmounts: [String],
        seedUnits: [String],
        labelColumnWidth: CGFloat,
        horizontalPadding: CGFloat
    ) -> ThroughputMenuBarMetrics {
        let rows = title.split(separator: "\n").map { row in
            row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        }
        let amounts = rows.compactMap { $0.indices.contains(1) ? $0[1] : nil } + seedAmounts
        let units = rows.compactMap { $0.indices.contains(2) ? $0[2] : nil } + seedUnits
        let amountWidth = amounts
            .map { NSAttributedString(string: $0, attributes: [.font: valueFont]).size().width }
            .max() ?? 22
        let unitWidth = units
            .map { NSAttributedString(string: $0, attributes: [.font: valueFont]).size().width }
            .max() ?? 25

        let arrowColumnWidth: CGFloat = labelColumnWidth
        let arrowToAmountGap: CGFloat = 4
        let amountToUnitGap: CGFloat = 4
        let amountRightEdge = arrowColumnWidth + arrowToAmountGap + amountWidth
        let unitLeftEdge = amountRightEdge + amountToUnitGap

        return ThroughputMenuBarMetrics(
            amountRightEdge: amountRightEdge,
            unitLeftEdge: unitLeftEdge,
            totalWidth: ceil(unitLeftEdge + unitWidth + horizontalPadding)
        )
    }

    private static func formatSpeedTestSpeed(_ value: Double?) -> String {
        guard let value, value.isFinite else {
            return "--"
        }

        if value >= 100 {
            return String(format: "%3.0f", value)
        }
        if value >= 10 {
            return String(format: "%3.0f", value)
        }
        if value >= 1 {
            return String(format: "%3.1f", value)
        }
        return String(format: "%3.2f", max(0, value))
    }

    private static func formatSpeedTestLatency(_ value: Double?) -> String {
        guard let value, value.isFinite else {
            return "--"
        }

        return String(format: "%3.0f", max(0, value))
    }

    static func stackedMenuBarValueFont(for mode: MenuBarDisplayMode) -> NSFont {
        switch mode {
        case .latency, .ping:
            return NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
        case .throughput:
            return throughputValueFont
        case .status, .events, .power, .satellite:
            return NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
        }
    }

    static var normalMenuBarFont: NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    }

    static var stackedMenuBarLabelFont: NSFont {
        NSFont.systemFont(ofSize: 7.5, weight: .semibold)
    }

    static var throughputValueFont: NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium)
    }

    static var throughputArrowFont: NSFont {
        NSFont.systemFont(ofSize: 9, weight: .semibold)
    }

    static var speedTestValueFont: NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: 7.4, weight: .semibold)
    }

    static var speedTestLabelFont: NSFont {
        NSFont.systemFont(ofSize: 7.4, weight: .semibold)
    }

    static var eventsMenuBarWidth: CGFloat {
        82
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

@MainActor
private final class MenuBarButtonContentView: NSView {
    private let snapshot: StarlinkSnapshot
    private let mode: MenuBarDisplayMode
    private let speedTestState: NativeSpeedTestState?

    override var isFlipped: Bool { true }

    init(snapshot: StarlinkSnapshot, mode: MenuBarDisplayMode, speedTestState: NativeSpeedTestState?) {
        self.snapshot = snapshot
        self.mode = mode
        self.speedTestState = speedTestState
        super.init(frame: .zero)
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        if mode == .events {
            drawEventTimeline()
            return
        }

        if let title = StatusBarController.speedTestMenuBarTitle(for: speedTestState) {
            drawSpeedTest(title)
            return
        }

        if mode == .throughput, let title = StatusBarController.stackedMenuBarTitle(for: snapshot, mode: mode) {
            drawThroughput(title)
            return
        }

        if let title = StatusBarController.stackedMenuBarTitle(for: snapshot, mode: mode) {
            drawStacked(title)
            return
        }

        drawNormal()
    }

    private func drawNormal() {
        let title = snapshot.menuBarTitle(mode: mode)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.normalMenuBarFont,
            .foregroundColor: NSColor.labelColor
        ]
        let titleSize = NSAttributedString(string: title, attributes: attributes).size()
        let iconSize: CGFloat = 11
        let gap: CGFloat = 6
        let totalWidth = iconSize + gap + titleSize.width
        let rowHeight = max(iconSize, titleSize.height)
        let x = floor((bounds.width - totalWidth) / 2)
        let y = floor((bounds.height - rowHeight) / 2) + 2

        drawIcon(
            named: StatusBarController.statusIconName(for: snapshot, mode: mode),
            in: NSRect(
                x: x,
                y: y + floor((rowHeight - iconSize) / 2),
                width: iconSize,
                height: iconSize
            )
        )
        title.draw(
            at: NSPoint(
                x: x + iconSize + gap,
                y: y + floor((rowHeight - titleSize.height) / 2) - 0.5
            ),
            withAttributes: attributes
        )
    }

    private func drawStacked(_ title: String) {
        let parts = title.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2 else {
            return
        }

        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.stackedMenuBarLabelFont,
            .foregroundColor: NSColor.labelColor
        ]
        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.stackedMenuBarValueFont(for: mode),
            .foregroundColor: NSColor.labelColor
        ]
        let labelSize = NSAttributedString(string: parts[0], attributes: labelAttributes).size()
        let valueSize = NSAttributedString(string: parts[1], attributes: valueAttributes).size()
        let lineGap: CGFloat = -1
        let totalHeight = labelSize.height + valueSize.height + lineGap
        let blockWidth = max(labelSize.width, valueSize.width)
        let x = floor((bounds.width - blockWidth) / 2)
        let y = floor((bounds.height - totalHeight) / 2) + 2

        parts[0].draw(
            at: NSPoint(x: x, y: y),
            withAttributes: labelAttributes
        )
        parts[1].draw(
            at: NSPoint(x: x, y: y + labelSize.height + lineGap),
            withAttributes: valueAttributes
        )
    }

    private func drawThroughput(_ title: String) {
        let rows = title.split(separator: "\n", omittingEmptySubsequences: false).map { row in
            row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        }
        guard rows.count >= 2, rows[0].count >= 3, rows[1].count >= 3 else {
            return
        }

        let metrics = StatusBarController.throughputMenuBarMetrics(for: title)
        let arrowAttributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.throughputArrowFont,
            .foregroundColor: NSColor.labelColor
        ]
        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.throughputValueFont,
            .foregroundColor: NSColor.labelColor
        ]
        let lineHeight: CGFloat = 10
        let totalHeight: CGFloat = lineHeight * 2
        let originX = floor((bounds.width - metrics.totalWidth) / 2)
        let originY = floor((bounds.height - totalHeight) / 2)

        for (index, row) in rows.prefix(2).enumerated() {
            let y = originY + CGFloat(index) * lineHeight
            let arrow = row[0]
            let amount = row[1]
            let unit = row[2]
            let amountSize = NSAttributedString(string: amount, attributes: valueAttributes).size()

            let arrowYOffset: CGFloat = arrow == "↑" ? 0.5 : -0.5
            arrow.draw(at: NSPoint(x: originX, y: y + arrowYOffset), withAttributes: arrowAttributes)
            amount.draw(
                at: NSPoint(x: originX + metrics.amountRightEdge - amountSize.width, y: y),
                withAttributes: valueAttributes
            )
            unit.draw(at: NSPoint(x: originX + metrics.unitLeftEdge, y: y), withAttributes: valueAttributes)
        }
    }

    private func drawSpeedTest(_ title: String) {
        let rows = title.split(separator: "\n", omittingEmptySubsequences: false).map { row in
            row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        }
        guard rows.count >= 3, rows.allSatisfy({ $0.count >= 3 }) else {
            return
        }

        let metrics = StatusBarController.speedTestMenuBarMetrics(for: title)
        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.speedTestLabelFont,
            .foregroundColor: NSColor.labelColor
        ]
        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.speedTestValueFont,
            .foregroundColor: NSColor.labelColor
        ]
        let lineHeight: CGFloat = 7.4
        let totalHeight = lineHeight * CGFloat(rows.count)
        let originX = floor((bounds.width - metrics.totalWidth) / 2)
        let originY = floor((bounds.height - totalHeight) / 2) + 1

        for (index, row) in rows.prefix(3).enumerated() {
            let y = originY + CGFloat(index) * lineHeight
            let label = row[0]
            let amount = row[1]
            let unit = row[2]
            let amountSize = NSAttributedString(string: amount, attributes: valueAttributes).size()

            label.draw(at: NSPoint(x: originX, y: y - 0.1), withAttributes: labelAttributes)
            amount.draw(
                at: NSPoint(x: originX + metrics.amountRightEdge - amountSize.width, y: y),
                withAttributes: valueAttributes
            )
            unit.draw(at: NSPoint(x: originX + metrics.unitLeftEdge, y: y), withAttributes: valueAttributes)
        }
    }

    private func drawEventTimeline() {
        let events = snapshot.history?.events ?? []
        let countText = snapshot.history == nil ? "--" : "\(events.count)"
        let countAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .semibold),
            .foregroundColor: eventCountColor(events: events)
        ]
        let countSize = NSAttributedString(string: countText, attributes: countAttributes).size()
        let graphHeight: CGFloat = 14
        let countX: CGFloat = 5
        let countY = floor((bounds.height - countSize.height) / 2) + 1
        let graphX = countX + max(12, ceil(countSize.width)) + 6
        let graphRect = NSRect(
            x: graphX,
            y: floor((bounds.height - graphHeight) / 2) + 1,
            width: max(28, bounds.width - graphX - 5),
            height: graphHeight
        )

        countText.draw(at: NSPoint(x: countX, y: countY), withAttributes: countAttributes)
        drawEventBaseline(in: graphRect)
        drawEventBins(events, in: graphRect)
    }

    private func drawEventBaseline(in rect: NSRect) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX, y: rect.midY))
        path.line(to: NSPoint(x: rect.maxX, y: rect.midY))
        path.lineWidth = 1
        path.setLineDash([2, 4], count: 2, phase: 0)
        NSColor.labelColor.withAlphaComponent(0.18).setStroke()
        path.stroke()
    }

    private func drawEventBins(_ events: [StarlinkEvent], in rect: NSRect) {
        let binCount = max(18, min(34, Int(rect.width / 1.7)))
        let bins = EventTimelineGeometry.bins(for: events, count: binCount)
        guard bins.isEmpty == false else {
            return
        }

        let spacing: CGFloat = 0.7
        let barWidth = max((rect.width - CGFloat(max(bins.count - 1, 0)) * spacing) / CGFloat(bins.count), 1)
        let maximum = max(bins.map(\.value).max() ?? 1, 1)
        let usableHeight = max(rect.height - 2, 1)

        for (index, bin) in bins.enumerated() {
            let normalized = sqrt(bin.value / maximum)
            let height = bin.isActive ? max(3.2, usableHeight * CGFloat(normalized)) : 1.4
            let x = rect.minX + CGFloat(index) * (barWidth + spacing)
            let y = rect.midY - height / 2
            let barRect = NSRect(x: x, y: y, width: barWidth, height: height)
            let path = NSBezierPath(roundedRect: barRect, xRadius: barWidth / 2, yRadius: barWidth / 2)
            let color = bin.isActive
                ? NSColor.systemRed.withAlphaComponent(0.92)
                : NSColor.labelColor.withAlphaComponent(0.12)

            color.setFill()
            path.fill()
        }
    }

    private func eventCountColor(events: [StarlinkEvent]) -> NSColor {
        guard snapshot.history != nil else {
            return NSColor.labelColor.withAlphaComponent(0.45)
        }

        return events.isEmpty
            ? NSColor.labelColor.withAlphaComponent(0.62)
            : NSColor.systemRed.withAlphaComponent(0.95)
    }

    private func drawIcon(named name: String, in rect: NSRect) {
        let config = NSImage.SymbolConfiguration(pointSize: rect.height, weight: .medium)
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else {
            return
        }

        guard let tintedImage = image.copy() as? NSImage else {
            return
        }
        tintedImage.lockFocus()
        NSColor.labelColor.set()
        NSRect(origin: .zero, size: tintedImage.size).fill(using: .sourceAtop)
        tintedImage.unlockFocus()
        tintedImage.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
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
