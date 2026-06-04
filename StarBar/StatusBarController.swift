import AppKit
import Combine
import SwiftUI

struct ThroughputMenuBarMetrics {
    var amountRightEdge: CGFloat
    var unitLeftEdge: CGFloat
    var totalWidth: CGFloat
}

private final class PopoverPresentationState: ObservableObject {
    @Published var isVisible = false
}

private struct AnimatedPopoverRoot<Content: View>: View {
    @ObservedObject var presentation: PopoverPresentationState
    let content: Content

    init(presentation: PopoverPresentationState, @ViewBuilder content: () -> Content) {
        self.presentation = presentation
        self.content = content()
    }

    var body: some View {
        content
            .opacity(presentation.isVisible ? 1 : 0.72)
            .scaleEffect(presentation.isVisible ? 1 : 0.985, anchor: .top)
            .offset(y: presentation.isVisible ? 0 : -5)
            .animation(.easeOut(duration: presentation.isVisible ? 0.12 : 0.08), value: presentation.isVisible)
    }
}

@MainActor
final class StatusBarController: NSObject {
    private static let onboardingCompletedKey = "com.brian.starbar.onboarding.completed.v1"
    static let stackedMenuBarHorizontalInset: CGFloat = 7
    static let demoMenuBarBadgeWidth: CGFloat = 10
    static let demoMenuBarBadgeGap: CGFloat = 4
    private static let demoUnlockPillSize = NSSize(width: 332, height: 42)
    private static let demoUnlockPillGap: CGFloat = 4

    private let licenseController = StarBarLicenseController()
    private let store = StarBarStore()
    private let popover = NSPopover()
    private let popoverPresentation = PopoverPresentationState()
    private var statusItems: [MenuBarDisplayMode: NSStatusItem] = [:]
    private var currentStatusModes: [MenuBarDisplayMode] = []
    private var eventMonitor: EventMonitor?
    private var snapshotCancellable: AnyCancellable?
    private var speedTestCancellable: AnyCancellable?
    private var settingsCancellable: AnyCancellable?
    private var menuBarDisplayCancellable: AnyCancellable?
    private var popoverCloseObserver: NSObjectProtocol?
    private var onboardingWindow: NSWindow?
    private var licenseKeyWindow: NSWindow?
    private var feedbackWindow: NSWindow?
    private var demoUnlockPillWindow: NSPanel?
    private weak var demoPopoverBorderView: DemoPopoverBorderView?
    private var currentPopoverScreen = StarBarScreen.home
    private var currentPopoverMode: MenuBarDisplayMode?
    private var speedTestMenuBarMode: MenuBarDisplayMode?
    private var wasSpeedTestRunning = false
    private var closePopoverTask: Task<Void, Never>?
    private var speedTestMenuBarRevertTask: Task<Void, Never>?

    func start() {
        licenseController.start()
        syncStatusItems(with: MenuBarDisplayMode.storedOrder)
        configurePopover()
        configureEventMonitor()
        configureStoreObservation()
        store.start()
        showOnboardingIfNeeded()
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = false
        popover.contentSize = NSSize(width: 500, height: 720)
        popoverCloseObserver = NotificationCenter.default.addObserver(
            forName: NSPopover.didCloseNotification,
            object: popover,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handlePopoverDidClose()
            }
        }
        setPopoverContent(initialScreen: .home)
    }

    private func setPopoverContent(initialScreen: StarBarScreen) {
        currentPopoverScreen = initialScreen
        popover.contentViewController = NSHostingController(
            rootView: AnimatedPopoverRoot(presentation: popoverPresentation) {
                MenuBarView(
                    store: store,
                    licenseController: licenseController,
                    openSettings: { [weak self] in
                        self?.openSettings()
                    },
                    openLicenseKeyWindow: { [weak self] in
                        self?.openLicenseKeyWindow()
                    },
                    openFeedbackWindow: { [weak self] in
                        self?.openFeedbackWindow()
                    },
                    quit: {
                        NSApp.terminate(nil)
                    },
                    initialScreen: initialScreen
                )
            }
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

        settingsCancellable = Publishers.Merge(
            NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification),
            NotificationCenter.default.publisher(for: StarBarAppSettings.pingMenuBarColorCodingDidChangeNotification)
        )
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else {
                    return
                }
                self.syncStatusItems(with: MenuBarDisplayMode.storedOrder)
                self.updateStatusItem(for: self.store.snapshot)
                self.updateDemoPopoverAccessories()
            }

        menuBarDisplayCancellable = NotificationCenter.default.publisher(for: MenuBarDisplayMode.didChangeNotification)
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
        if isContextMenuEvent(NSApp.currentEvent) {
            showMenuBarContextMenu(from: anchor)
            return
        }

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

    private func isContextMenuEvent(_ event: NSEvent?) -> Bool {
        guard let event else {
            return false
        }

        switch event.type {
        case .rightMouseDown, .rightMouseUp:
            return true
        case .leftMouseDown, .leftMouseUp:
            return event.modifierFlags.contains(.control)
        default:
            return false
        }
    }

    private func showMenuBarContextMenu(from anchor: NSView?) {
        closePopover()

        guard let anchor else {
            return
        }

        let menu = makeMenuBarContextMenu()
        let point = NSPoint(x: anchor.bounds.midX, y: anchor.bounds.minY)
        menu.popUp(positioning: nil, at: point, in: anchor)
    }

    private func makeMenuBarContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let selectedModes = Set(MenuBarDisplayMode.storedOrder)

        for mode in MenuBarDisplayMode.menuBarOptions {
            let item = NSMenuItem(
                title: mode.title,
                action: #selector(toggleMenuBarMetric(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = mode.rawValue
            item.state = selectedModes.contains(mode) ? .on : .off
            item.image = NSImage(systemSymbolName: mode.systemImage, accessibilityDescription: mode.title)
            item.isEnabled = !(selectedModes.count == 1 && selectedModes.contains(mode))
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let feedbackItem = NSMenuItem(
            title: "Send Feedback...",
            action: #selector(openFeedbackFromMenu(_:)),
            keyEquivalent: ""
        )
        feedbackItem.target = self
        feedbackItem.image = NSImage(systemSymbolName: "bubble.left.and.bubble.right", accessibilityDescription: "Feedback")
        menu.addItem(feedbackItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit StarBar",
            action: #selector(quitStarBar(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    @objc private func toggleMenuBarMetric(_ sender: NSMenuItem) {
        guard
            let rawValue = sender.representedObject as? String,
            let mode = MenuBarDisplayMode(rawValue: rawValue)
        else {
            return
        }

        MenuBarDisplayMode.storedOrder = MenuBarDisplayMode.toggledMenuBarOrder(
            mode,
            in: MenuBarDisplayMode.storedOrder
        )
    }

    @objc private func quitStarBar(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    @objc private func openFeedbackFromMenu(_ sender: Any?) {
        openFeedbackWindow()
    }

    private func destinationScreen(for mode: MenuBarDisplayMode?) -> StarBarScreen {
        if let mode, mode == speedTestMenuBarMode, menuBarSpeedTestState != nil {
            return .speedTest
        }

        return mode?.destinationScreen ?? .home
    }

    private func refreshLicenseStatusIfNeeded(for screen: StarBarScreen) {
        guard screen == .settings else {
            return
        }

        Task { [weak self] in
            await self?.licenseController.validateStoredLicenseIfDue(force: true)
        }
    }

    private func openPopover(anchor: NSView? = nil, initialScreen: StarBarScreen = .home) {
        guard let button = anchor ?? firstStatusButton else {
            return
        }
        currentPopoverMode = mode(for: button)
        closePopoverTask?.cancel()
        closePopoverTask = nil
        popoverPresentation.isVisible = false

        if popover.isShown {
            popover.performClose(nil)
        }

        if popover.contentViewController == nil || initialScreen != currentPopoverScreen {
            setPopoverContent(initialScreen: initialScreen)
        }
        store.refresh(includeObstructionMap: initialScreen == .obstructions)
        refreshLicenseStatusIfNeeded(for: initialScreen)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        DispatchQueue.main.async { [weak self] in
            self?.popoverPresentation.isVisible = true
        }
        eventMonitor?.start()
        updateDemoPopoverAccessories(anchor: button)
        DispatchQueue.main.async { [weak self, weak button] in
            self?.updateDemoPopoverAccessories(anchor: button)
        }
    }

    private func closePopover() {
        eventMonitor?.stop()
        closePopoverTask?.cancel()
        hideDemoPopoverAccessories()

        guard popover.isShown else {
            popoverPresentation.isVisible = false
            closePopoverTask = nil
            return
        }

        popoverPresentation.isVisible = false
        closePopoverTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(85))
            } catch {
                return
            }

            await MainActor.run {
                guard let self else {
                    return
                }
                self.popover.performClose(nil)
                self.closePopoverTask = nil
            }
        }
    }

    private func handlePopoverDidClose() {
        hideDemoPopoverAccessories()
        eventMonitor?.stop()
        popoverPresentation.isVisible = false
        closePopoverTask?.cancel()
        closePopoverTask = nil
    }

    private func openSettings() {
        closePopover()
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func openLicenseKeyWindow(showLicenseForm: Bool = false) {
        if let licenseKeyWindow, showLicenseForm == false {
            licenseKeyWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        if let licenseKeyWindow {
            licenseKeyWindow.delegate = nil
            licenseKeyWindow.close()
            self.licenseKeyWindow = nil
        }

        let controller = NSHostingController(
            rootView: LicenseKeyWindowView(
                licenseController: licenseController,
                showsLicenseKeyFormInitially: showLicenseForm,
                openLicenseKeyForm: { [weak self] in
                    self?.openLicenseKeyWindow(showLicenseForm: true)
                }
            ) { [weak self] in
                self?.licenseKeyWindow?.close()
            }
        )
        let window = NSWindow(contentViewController: controller)
        window.title = "Unlock StarBar"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 420, height: showLicenseForm ? 320 : 276))
        window.contentMinSize = NSSize(width: 420, height: 276)
        window.center()
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        licenseKeyWindow = window

        closePopover()
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func openFeedbackWindow() {
        if let feedbackWindow {
            feedbackWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let controller = NSHostingController(
            rootView: StarBarFeedbackFormView(
                licenseController: licenseController,
                close: { [weak self] in
                    self?.feedbackWindow?.close()
                }
            )
        )
        let window = NSWindow(contentViewController: controller)
        window.title = "Send Feedback"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 430, height: 520))
        window.contentMinSize = NSSize(width: 430, height: 480)
        window.center()
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        feedbackWindow = window

        closePopover()
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func updateDemoPopoverAccessories(anchor: NSView? = nil) {
        guard store.isDemoModeEnabled, popover.isShown, let popoverWindow = popover.contentViewController?.view.window else {
            hideDemoPopoverAccessories()
            return
        }

        installDemoPopoverBorder(in: popoverWindow, anchor: anchor)
        showDemoUnlockPill(under: popoverWindow)
    }

    private func hideDemoPopoverAccessories() {
        demoPopoverBorderView?.removeFromSuperview()
        demoPopoverBorderView = nil

        if let demoUnlockPillWindow {
            demoUnlockPillWindow.parent?.removeChildWindow(demoUnlockPillWindow)
            demoUnlockPillWindow.close()
            self.demoUnlockPillWindow = nil
        }
    }

    private func installDemoPopoverBorder(in popoverWindow: NSWindow, anchor: NSView?) {
        guard let contentView = popoverWindow.contentView else {
            return
        }

        let borderView: DemoPopoverBorderView
        if let existingBorderView = demoPopoverBorderView, existingBorderView.superview == contentView {
            borderView = existingBorderView
        } else {
            demoPopoverBorderView?.removeFromSuperview()
            borderView = DemoPopoverBorderView(frame: contentView.bounds)
            borderView.autoresizingMask = [.width, .height]
            contentView.addSubview(borderView, positioned: .above, relativeTo: nil)
            demoPopoverBorderView = borderView
        }

        borderView.frame = contentView.bounds
        borderView.arrowCenterX = popoverArrowCenterX(in: popoverWindow, anchor: anchor)
        if let hostedView = popover.contentViewController?.view {
            borderView.bodyFrame = hostedView.convert(hostedView.bounds, to: contentView)
        } else {
            borderView.bodyFrame = nil
        }
        borderView.needsDisplay = true
    }

    private func showDemoUnlockPill(under popoverWindow: NSWindow) {
        let pillSize = Self.demoUnlockPillSize
        let pillWindow: NSPanel
        if let existingPillWindow = demoUnlockPillWindow {
            pillWindow = existingPillWindow
        } else {
            let controller = NSHostingController(
                rootView: DemoUnlockPillView { [weak self] in
                    self?.openLicenseKeyWindow()
                }
            )
            pillWindow = NSPanel(
                contentRect: NSRect(origin: .zero, size: pillSize),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            pillWindow.contentViewController = controller
            pillWindow.backgroundColor = .clear
            pillWindow.isOpaque = false
            pillWindow.hasShadow = true
            pillWindow.level = popoverWindow.level
            pillWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            pillWindow.hidesOnDeactivate = false
            pillWindow.isReleasedWhenClosed = false
            demoUnlockPillWindow = pillWindow
        }

        let popoverFrame = popoverWindow.frame
        var origin = NSPoint(
            x: popoverFrame.midX - pillSize.width / 2,
            y: popoverFrame.minY - pillSize.height - Self.demoUnlockPillGap
        )
        if let visibleFrame = popoverWindow.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
            origin.x = min(max(origin.x, visibleFrame.minX + 8), visibleFrame.maxX - pillSize.width - 8)
            origin.y = max(origin.y, visibleFrame.minY + 8)
        }

        pillWindow.setFrame(NSRect(origin: origin, size: pillSize), display: true)
        if pillWindow.parent !== popoverWindow {
            pillWindow.parent?.removeChildWindow(pillWindow)
            popoverWindow.addChildWindow(pillWindow, ordered: .above)
        }
        pillWindow.orderFrontRegardless()
    }

    private func popoverArrowCenterX(in popoverWindow: NSWindow, anchor: NSView?) -> CGFloat {
        guard let anchor, let anchorWindow = anchor.window else {
            return popoverWindow.frame.width / 2
        }

        let anchorWindowRect = anchor.convert(anchor.bounds, to: nil)
        let anchorScreenRect = anchorWindow.convertToScreen(anchorWindowRect)
        return anchorScreenRect.midX - popoverWindow.frame.minX
    }

    private var firstStatusButton: NSStatusBarButton? {
        MenuBarDisplayMode.normalizedMenuBarOrder(MenuBarDisplayMode.storedOrder).compactMap { statusItems[$0]?.button }.first
            ?? statusItems.values.compactMap(\.button).first
    }

    private func syncStatusItems(with modes: [MenuBarDisplayMode]) {
        let orderedModes = MenuBarDisplayMode.normalizedMenuBarOrder(modes)
        let statusItemModes = Set(statusItems.keys)
        let expectedModes = Set(orderedModes)

        guard orderedModes != currentStatusModes || statusItemModes != expectedModes else {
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
                button.sendAction(on: [.leftMouseUp, .rightMouseUp])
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
            rootView: StarBarOnboardingView(
                licenseController: licenseController,
                checkRouterReachability: {
                    let client = StarlinkAPIClient(timeoutSeconds: 3)
                    do {
                        _ = try await client.fetchRouterStatus()
                        return true
                    } catch {
                        return false
                    }
                },
                openLicenseKey: { [weak self] in
                    self?.openLicenseKeyWindow(showLicenseForm: true)
                },
                purchaseOnline: { [weak self] in
                    NSWorkspace.shared.open(StarBarAppSettings.purchaseURL)
                    self?.openLicenseKeyWindow(showLicenseForm: true)
                },
                openStarBar: { [weak self] in
                    self?.completeOnboarding(openPopover: true)
                },
                showDemo: { [weak self] in
                    self?.startDemoMode()
                },
                dismiss: { [weak self] in
                    self?.dismissOnboarding(markComplete: false)
                }
            )
        )
        let window = NSWindow(contentViewController: controller)
        window.title = "Welcome to StarBar"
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

    private func startDemoMode() {
        store.setDemoMode(true)
        completeOnboarding(openPopover: true)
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
        let orderedModes = MenuBarDisplayMode.normalizedMenuBarOrder(MenuBarDisplayMode.storedOrder)
        let activeSpeedTestState = menuBarSpeedTestState
        let isSpeedTestRunning = activeSpeedTestState?.isRunning == true
        let didJustFinishSpeedTest = wasSpeedTestRunning && isSpeedTestRunning == false && activeSpeedTestState != nil

        if isSpeedTestRunning {
            speedTestMenuBarRevertTask?.cancel()
            speedTestMenuBarRevertTask = nil
            if wasSpeedTestRunning == false {
                speedTestMenuBarMode = currentPopoverMode ?? orderedModes.first ?? .throughput
            }
        } else if didJustFinishSpeedTest {
            scheduleSpeedTestMenuBarRevert()
        } else if activeSpeedTestState == nil {
            speedTestMenuBarRevertTask?.cancel()
            speedTestMenuBarRevertTask = nil
            speedTestMenuBarMode = nil
        }
        wasSpeedTestRunning = isSpeedTestRunning

        let activeModes = Set(orderedModes)
        for (mode, statusItem) in statusItems where activeModes.contains(mode) == false {
            statusItem.isVisible = false
        }

        let usesPingColorCoding = StarBarAppSettings.isPingMenuBarColorCodingEnabled
        for mode in orderedModes {
            guard let statusItem = statusItems[mode], let button = statusItem.button else {
                continue
            }
            let speedTestState = mode == speedTestMenuBarMode ? activeSpeedTestState : nil
            let isDemoMode = store.isDemoModeEnabled

            statusItem.length = Self.configureMenuBarButton(
                button,
                snapshot: snapshot,
                mode: mode,
                speedTestState: speedTestState,
                isDemoMode: isDemoMode,
                usesPingColorCoding: usesPingColorCoding
            )
            button.toolTip = "\(isDemoMode ? "Demo Mode - " : "")\(mode.title): \(snapshot.primaryIssue)"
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
        speedTestState: NativeSpeedTestState? = nil,
        isDemoMode: Bool = false,
        usesPingColorCoding: Bool = false
    ) -> CGFloat {
        button.font = normalMenuBarFont
        button.image = nil
        button.title = ""
        button.attributedTitle = NSAttributedString(string: "")
        button.alignment = .center
        button.cell?.wraps = false
        button.cell?.usesSingleLineMode = true

        let length = menuBarWidth(for: snapshot, mode: mode, speedTestState: speedTestState, isDemoMode: isDemoMode)
        installMenuBarContentView(
            in: button,
            snapshot: snapshot,
            mode: mode,
            speedTestState: speedTestState,
            isDemoMode: isDemoMode,
            usesPingColorCoding: usesPingColorCoding
        )
        return length
    }

    private static func installMenuBarContentView(
        in button: NSButton,
        snapshot: StarlinkSnapshot,
        mode: MenuBarDisplayMode,
        speedTestState: NativeSpeedTestState?,
        isDemoMode: Bool,
        usesPingColorCoding: Bool
    ) {
        button.subviews
            .compactMap { $0 as? MenuBarButtonContentView }
            .forEach { $0.removeFromSuperview() }

        let contentView = MenuBarButtonContentView(
            snapshot: snapshot,
            mode: mode,
            speedTestState: speedTestState,
            isDemoMode: isDemoMode,
            usesPingColorCoding: usesPingColorCoding
        )
        contentView.frame = button.bounds
        contentView.autoresizingMask = [.width, .height]
        button.addSubview(contentView)
    }

    static func menuBarWidth(
        for snapshot: StarlinkSnapshot,
        mode: MenuBarDisplayMode,
        speedTestState: NativeSpeedTestState? = nil,
        isDemoMode: Bool = false
    ) -> CGFloat {
        if let title = speedTestMenuBarTitle(for: speedTestState) {
            return menuBarWidthWithDemoBadge(speedTestMenuBarMetrics(for: title).totalWidth, isDemoMode: isDemoMode)
        }

        if mode == .events {
            return menuBarWidthWithDemoBadge(eventsMenuBarWidth, isDemoMode: isDemoMode)
        }

        if let stackedTitle = stackedMenuBarTitle(for: snapshot, mode: mode) {
            return menuBarWidthWithDemoBadge(stackedMenuBarWidth(for: stackedTitle, mode: mode), isDemoMode: isDemoMode)
        }

        let iconWidth: CGFloat = 11
        let iconTextGap: CGFloat = 6
        let horizontalPadding: CGFloat = 14
        let titleWidth = NSAttributedString(
            string: snapshot.menuBarTitle(mode: mode),
            attributes: [.font: normalMenuBarFont]
        ).size().width

        return menuBarWidthWithDemoBadge(ceil(iconWidth + iconTextGap + titleWidth + horizontalPadding), isDemoMode: isDemoMode)
    }

    private static func menuBarWidthWithDemoBadge(_ width: CGFloat, isDemoMode: Bool) -> CGFloat {
        guard isDemoMode else {
            return width
        }

        return width + demoMenuBarBadgeWidth + demoMenuBarBadgeGap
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
        paragraphStyle.alignment = mode == .power ? .center : .left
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

        return ceil(longestLineWidth + (stackedMenuBarHorizontalInset * 2))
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
        let closingWindowID = (notification.object as AnyObject?).map(ObjectIdentifier.init)
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            if let onboardingWindow = self.onboardingWindow, closingWindowID == ObjectIdentifier(onboardingWindow) {
                self.onboardingWindow = nil
            }
            if let licenseKeyWindow = self.licenseKeyWindow, closingWindowID == ObjectIdentifier(licenseKeyWindow) {
                self.licenseKeyWindow = nil
            }
            if let feedbackWindow = self.feedbackWindow, closingWindowID == ObjectIdentifier(feedbackWindow) {
                self.feedbackWindow = nil
            }

            if self.onboardingWindow == nil && self.licenseKeyWindow == nil && self.feedbackWindow == nil {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }
}

private final class DemoPopoverBorderView: NSView {
    var arrowCenterX: CGFloat = 0
    var bodyFrame: NSRect?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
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
        guard let context = NSGraphicsContext.current?.cgContext else {
            return
        }

        let strokeInset: CGFloat = 2.5
        let fallbackBody = bounds.insetBy(dx: strokeInset, dy: strokeInset)
        let rawBody = (bodyFrame ?? fallbackBody).insetBy(dx: strokeInset, dy: strokeInset)
        let body = rawBody.intersection(bounds.insetBy(dx: strokeInset, dy: strokeInset))
        guard body.width > 20, body.height > 20 else {
            return
        }

        let radius = min(28, body.width / 2, body.height / 2)
        let arrowPeakY = bounds.maxY - strokeInset
        let arrowHeight = max(0, min(18, arrowPeakY - body.maxY))
        let hasArrow = arrowHeight >= 6
        let arrowHalfWidth: CGFloat = 17
        let arrowCenter = min(
            max(arrowCenterX, body.minX + radius + arrowHalfWidth),
            body.maxX - radius - arrowHalfWidth
        )

        let path = CGMutablePath()
        path.move(to: CGPoint(x: body.minX + radius, y: body.maxY))
        if hasArrow {
            path.addLine(to: CGPoint(x: arrowCenter - arrowHalfWidth, y: body.maxY))
            path.addLine(to: CGPoint(x: arrowCenter, y: arrowPeakY))
            path.addLine(to: CGPoint(x: arrowCenter + arrowHalfWidth, y: body.maxY))
        }
        path.addLine(to: CGPoint(x: body.maxX - radius, y: body.maxY))
        path.addArc(
            tangent1End: CGPoint(x: body.maxX, y: body.maxY),
            tangent2End: CGPoint(x: body.maxX, y: body.maxY - radius),
            radius: radius
        )
        path.addLine(to: CGPoint(x: body.maxX, y: body.minY + radius))
        path.addArc(
            tangent1End: CGPoint(x: body.maxX, y: body.minY),
            tangent2End: CGPoint(x: body.maxX - radius, y: body.minY),
            radius: radius
        )
        path.addLine(to: CGPoint(x: body.minX + radius, y: body.minY))
        path.addArc(
            tangent1End: CGPoint(x: body.minX, y: body.minY),
            tangent2End: CGPoint(x: body.minX, y: body.minY + radius),
            radius: radius
        )
        path.addLine(to: CGPoint(x: body.minX, y: body.maxY - radius))
        path.addArc(
            tangent1End: CGPoint(x: body.minX, y: body.maxY),
            tangent2End: CGPoint(x: body.minX + radius, y: body.maxY),
            radius: radius
        )
        path.closeSubpath()

        context.setStrokeColor(NSColor(calibratedRed: 0.84, green: 0.55, blue: 0.22, alpha: 1).cgColor)
        context.setLineWidth(2)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.addPath(path)
        context.strokePath()
    }
}

private extension PingMenuBarColorBand {
    var menuBarTint: NSColor? {
        switch self {
        case .good:
            return NSColor(calibratedRed: 0.36, green: 0.78, blue: 0.50, alpha: 1)
        case .warning:
            return NSColor(calibratedRed: 0.84, green: 0.55, blue: 0.22, alpha: 1)
        case .poor:
            return NSColor(calibratedRed: 0.93, green: 0.32, blue: 0.32, alpha: 1)
        case .unavailable:
            return nil
        }
    }
}

@MainActor
private final class MenuBarButtonContentView: NSView {
    private let snapshot: StarlinkSnapshot
    private let mode: MenuBarDisplayMode
    private let speedTestState: NativeSpeedTestState?
    private let isDemoMode: Bool
    private let usesPingColorCoding: Bool

    override var isFlipped: Bool { true }

    init(
        snapshot: StarlinkSnapshot,
        mode: MenuBarDisplayMode,
        speedTestState: NativeSpeedTestState?,
        isDemoMode: Bool,
        usesPingColorCoding: Bool
    ) {
        self.snapshot = snapshot
        self.mode = mode
        self.speedTestState = speedTestState
        self.isDemoMode = isDemoMode
        self.usesPingColorCoding = usesPingColorCoding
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
            drawDemoBadgeIfNeeded()
            return
        }

        if let title = StatusBarController.speedTestMenuBarTitle(for: speedTestState) {
            drawSpeedTest(title)
            drawDemoBadgeIfNeeded()
            return
        }

        if mode == .throughput, let title = StatusBarController.stackedMenuBarTitle(for: snapshot, mode: mode) {
            drawThroughput(title)
            drawDemoBadgeIfNeeded()
            return
        }

        if let title = StatusBarController.stackedMenuBarTitle(for: snapshot, mode: mode) {
            drawStacked(title)
            drawDemoBadgeIfNeeded()
            return
        }

        drawNormal()
        drawDemoBadgeIfNeeded()
    }

    private var contentBounds: NSRect {
        guard isDemoMode else {
            return bounds
        }

        return NSRect(
            x: bounds.minX + StatusBarController.demoMenuBarBadgeWidth + StatusBarController.demoMenuBarBadgeGap,
            y: bounds.minY,
            width: max(1, bounds.width - StatusBarController.demoMenuBarBadgeWidth - StatusBarController.demoMenuBarBadgeGap),
            height: bounds.height
        )
    }

    private var pingMenuBarTint: NSColor? {
        guard usesPingColorCoding, mode == .ping else {
            return nil
        }

        return PingMenuBarColorBand
            .band(forPingSuccessPercent: snapshot.history?.pingSuccessPercent)
            .menuBarTint
    }

    private func drawNormal() {
        let rect = contentBounds
        let title = snapshot.menuBarTitle(mode: mode)
        let tint = pingMenuBarTint ?? NSColor.labelColor
        let attributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.normalMenuBarFont,
            .foregroundColor: tint
        ]
        let titleSize = NSAttributedString(string: title, attributes: attributes).size()
        let iconSize: CGFloat = 11
        let gap: CGFloat = 6
        let totalWidth = iconSize + gap + titleSize.width
        let rowHeight = max(iconSize, titleSize.height)
        let x = rect.minX + floor((rect.width - totalWidth) / 2)
        let y = rect.minY + floor((rect.height - rowHeight) / 2) + 2

        drawIcon(
            named: StatusBarController.statusIconName(for: snapshot, mode: mode),
            in: NSRect(
                x: x,
                y: y + floor((rowHeight - iconSize) / 2),
                width: iconSize,
                height: iconSize
            ),
            tint: tint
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
        let rect = contentBounds
        let parts = title.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2 else {
            return
        }

        let tint = pingMenuBarTint
        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.stackedMenuBarLabelFont,
            .foregroundColor: tint?.withAlphaComponent(0.92) ?? NSColor.labelColor
        ]
        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: StatusBarController.stackedMenuBarValueFont(for: mode),
            .foregroundColor: tint ?? NSColor.labelColor
        ]
        let labelSize = NSAttributedString(string: parts[0], attributes: labelAttributes).size()
        let valueSize = NSAttributedString(string: parts[1], attributes: valueAttributes).size()
        let lineGap: CGFloat = -1
        let totalHeight = labelSize.height + valueSize.height + lineGap
        let y = rect.minY + floor((rect.height - totalHeight) / 2) + 2

        let x: CGFloat
        if mode == .latency || mode == .ping {
            x = rect.minX + StatusBarController.stackedMenuBarHorizontalInset
        } else {
            let blockWidth = max(labelSize.width, valueSize.width)
            x = rect.minX + floor((rect.width - blockWidth) / 2)
        }
        parts[0].draw(at: NSPoint(x: x, y: y), withAttributes: labelAttributes)
        parts[1].draw(at: NSPoint(x: x, y: y + labelSize.height + lineGap), withAttributes: valueAttributes)
    }

    private func drawThroughput(_ title: String) {
        let rect = contentBounds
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
        let originX = rect.minX + floor((rect.width - metrics.totalWidth) / 2)
        let originY = rect.minY + floor((rect.height - totalHeight) / 2)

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
        let rect = contentBounds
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
        let originX = rect.minX + floor((rect.width - metrics.totalWidth) / 2)
        let originY = rect.minY + floor((rect.height - totalHeight) / 2) + 1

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
        let rect = contentBounds
        let events = snapshot.history?.events ?? []
        let countText = snapshot.history == nil ? "--" : "\(events.count)"
        let countAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .semibold),
            .foregroundColor: eventCountColor(events: events)
        ]
        let countSize = NSAttributedString(string: countText, attributes: countAttributes).size()
        let graphHeight: CGFloat = 14
        let countX = rect.minX + 5
        let countY = rect.minY + floor((rect.height - countSize.height) / 2) + 1
        let graphX = countX + max(12, ceil(countSize.width)) + 6
        let graphRect = NSRect(
            x: graphX,
            y: rect.minY + floor((rect.height - graphHeight) / 2) + 1,
            width: max(28, rect.maxX - graphX - 5),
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

    private func drawIcon(named name: String, in rect: NSRect, tint: NSColor = .labelColor) {
        let config = NSImage.SymbolConfiguration(pointSize: rect.height, weight: .medium)
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else {
            return
        }

        guard let tintedImage = image.copy() as? NSImage else {
            return
        }
        tintedImage.lockFocus()
        tint.set()
        NSRect(origin: .zero, size: tintedImage.size).fill(using: .sourceAtop)
        tintedImage.unlockFocus()
        tintedImage.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private func drawDemoBadgeIfNeeded() {
        guard isDemoMode else {
            return
        }

        let title = "D\nE\nM\nO"
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.minimumLineHeight = 4.7
        paragraphStyle.maximumLineHeight = 4.7
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 4.8, weight: .bold),
            .foregroundColor: NSColor.systemOrange,
            .paragraphStyle: paragraphStyle,
            .baselineOffset: -0.3
        ]
        let attributedTitle = NSAttributedString(string: title, attributes: attributes)
        let size = attributedTitle.size()
        let badgeRect = NSRect(
            x: bounds.minX,
            y: bounds.minY + floor((bounds.height - size.height) / 2) + 1,
            width: StatusBarController.demoMenuBarBadgeWidth,
            height: size.height
        )
        attributedTitle.draw(in: badgeRect)
    }
}

private struct StarBarOnboardingView: View {
    @ObservedObject var licenseController: StarBarLicenseController

    var checkRouterReachability: () async -> Bool
    var openLicenseKey: () -> Void
    var purchaseOnline: () -> Void
    var openStarBar: () -> Void
    var showDemo: () -> Void
    var dismiss: () -> Void

    @State private var step = OnboardingStep.welcome
    @State private var connectionState = OnboardingConnectionState.idle

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch step {
            case .welcome:
                welcomeScreen
            case .access:
                accessScreen
            case .demoExplanation:
                demoExplanationScreen
            case .connection:
                connectionScreen
            case .menuBar:
                menuBarScreen
            }

            Spacer(minLength: 24)

            footer
        }
        .padding(28)
        .frame(width: 540, height: 560)
        .background(StarBarTheme.background)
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
                    Text("StarBar")
                        .font(StarBarFonts.bold(28))
                        .foregroundStyle(.white)
                    Text("Live Starlink telemetry in your Mac menu bar.")
                        .font(StarBarFonts.regular(15))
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
                    detail: "StarBar reads the telemetry your Mac can reach on the local network."
                )
            }
            .padding(.top, 32)
        }
    }

    private var accessScreen: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("How do you want to start?")
                    .font(StarBarFonts.bold(24))
                    .foregroundStyle(.white)
                Text("Use a license key for live Starlink telemetry, purchase StarBar, or preview the full app in demo mode.")
                    .font(StarBarFonts.regular(14))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                OnboardingChoiceButton(
                    systemImage: "key.fill",
                    title: "I Have a License Key",
                    detail: licenseController.snapshot.isActive
                        ? "License active. You can continue to the Starlink check."
                        : "Enter your key to unlock real data on this Mac.",
                    tint: licenseController.snapshot.isActive ? StarBarTheme.success : StarBarTheme.accent,
                    action: openLicenseKey
                )

                OnboardingChoiceButton(
                    systemImage: "cart.fill",
                    title: "Purchase StarBar",
                    detail: "Buy a license online, then enter the key here.",
                    tint: StarBarTheme.accent,
                    trailingSystemImage: "arrow.up.right.square",
                    action: purchaseOnline
                )

                OnboardingChoiceButton(
                    systemImage: "play.circle.fill",
                    title: "Show Demo",
                    detail: "Open the full StarBar app with simulated Starlink data.",
                    tint: StarBarTheme.warning,
                    action: {
                        step = .demoExplanation
                    }
                )
            }

            if licenseController.snapshot.isActive == false {
                Text("Unlock StarBar to use real router data, or choose demo mode to explore first.")
                    .font(StarBarFonts.regular(12))
                    .foregroundStyle(Color.white.opacity(0.48))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var demoExplanationScreen: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Demo Mode")
                    .font(StarBarFonts.bold(24))
                    .foregroundStyle(.white)
                Text("This lets you see what StarBar does before unlocking live Starlink telemetry.")
                    .font(StarBarFonts.regular(14))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 14) {
                OnboardingRow(
                    systemImage: "waveform.path.ecg",
                    title: "The full app is available",
                    detail: "You can browse menu bar stats, charts, network details, diagnostics, obstructions, and alignment."
                )
                OnboardingRow(
                    systemImage: "sparkles",
                    title: "All data is simulated",
                    detail: "The numbers move like real Starlink telemetry, but they are generated demo values."
                )
                OnboardingRow(
                    systemImage: "key.fill",
                    title: "Purchase to unlock real data",
                    detail: "When you are ready, enter a license key to switch StarBar from demo data to your Starlink router."
                )
            }
            .padding(.top, 6)

            Button(action: purchaseOnline) {
                Label("Purchase Instead", systemImage: "arrow.up.right.square")
                    .font(StarBarFonts.bold(13))
                    .foregroundStyle(StarBarTheme.accent)
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
        }
    }

    private var menuBarScreen: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("What do you want to see in your menu bar?")
                    .font(StarBarFonts.bold(24))
                    .foregroundStyle(.white)
                Text("Choose the metrics you want and put them in the order they should appear.")
                    .font(StarBarFonts.regular(14))
                    .foregroundStyle(Color.white.opacity(0.62))
            }

            MenuBarDisplayConfigurator()
        }
    }

    private var connectionScreen: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(connectionState.title)
                    .font(StarBarFonts.bold(24))
                    .foregroundStyle(.white)
                Text(connectionState.detail)
                    .font(StarBarFonts.regular(14))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(connectionState.tint.opacity(0.16))
                    connectionIcon
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 4) {
                    Text(connectionState.status)
                        .font(StarBarFonts.bold(17))
                        .foregroundStyle(.white)
                    Text(connectionState.statusDetail)
                        .font(StarBarFonts.regular(13))
                        .foregroundStyle(Color.white.opacity(0.58))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(connectionState.tint.opacity(0.45), lineWidth: 1)
            )

            if connectionState == .unreachable {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Can't find Starlink. Troubleshoot?")
                        .font(StarBarFonts.bold(16))
                        .foregroundStyle(.white)

                    HStack(spacing: 10) {
                        Link(destination: StarBarAppSettings.starlinkTroubleshootingURL) {
                            Label("Troubleshoot", systemImage: "questionmark.circle")
                                .font(StarBarFonts.bold(13))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .pointingHandCursor()

                        Button {
                            step = .demoExplanation
                        } label: {
                            Label("Show Demo", systemImage: "play.circle")
                                .font(StarBarFonts.bold(13))
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .pointingHandCursor()

                        Button {
                            Task {
                                await runRouterCheck(force: true)
                            }
                        } label: {
                            Label("Retry", systemImage: "arrow.clockwise")
                                .font(StarBarFonts.bold(13))
                                .foregroundStyle(Color.white.opacity(0.72))
                                .padding(.horizontal, 10)
                                .frame(height: 34)
                        }
                        .buttonStyle(.plain)
                        .pointingHandCursor()
                    }
                }
            }
        }
        .task {
            await runRouterCheck()
        }
    }

    @ViewBuilder
    private var connectionIcon: some View {
        switch connectionState {
        case .idle, .checking:
            ProgressView()
                .controlSize(.small)
                .tint(.white)
        case .reachable:
            Image(systemName: "checkmark")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(StarBarTheme.success)
        case .unreachable:
            Image(systemName: "wifi.slash")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(StarBarTheme.warning)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button(step == .welcome ? "Not now" : "Back") {
                if step == .welcome {
                    dismiss()
                } else if step == .access {
                    step = .welcome
                } else if step == .demoExplanation {
                    step = .access
                } else if step == .connection {
                    step = .access
                } else {
                    step = .connection
                }
            }
            .buttonStyle(.plain)
            .font(StarBarFonts.bold(14))
            .foregroundStyle(Color.white.opacity(0.68))
            .padding(.horizontal, 14)
            .frame(height: 38)

            Spacer(minLength: 0)

            Button(action: primaryAction) {
                Label(primaryButtonTitle, systemImage: primaryButtonImage)
                    .font(StarBarFonts.bold(14))
                    .foregroundStyle(primaryButtonDisabled ? Color.white.opacity(0.46) : Color.black)
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(
                        primaryButtonDisabled ? Color.white.opacity(0.10) : Color.white,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .disabled(primaryButtonDisabled)
        }
    }

    private func primaryAction() {
        switch step {
        case .welcome:
            step = .access
        case .access:
            guard licenseController.snapshot.isActive else {
                return
            }
            step = .connection
        case .demoExplanation:
            showDemo()
        case .connection:
            guard connectionState == .reachable else {
                return
            }
            step = .menuBar
        case .menuBar:
            openStarBar()
        }
    }

    private var primaryButtonTitle: String {
        switch step {
        case .welcome:
            return "Continue"
        case .access:
            return licenseController.snapshot.isActive ? "Check Starlink" : "Unlock to Continue"
        case .demoExplanation:
            return "Open Demo"
        case .connection:
            return "Next"
        case .menuBar:
            return "Open StarBar"
        }
    }

    private var primaryButtonImage: String {
        switch step {
        case .welcome, .access, .connection:
            return "arrow.right"
        case .demoExplanation:
            return "play.circle"
        case .menuBar:
            return "menubar.rectangle"
        }
    }

    private var primaryButtonDisabled: Bool {
        switch step {
        case .access:
            return licenseController.snapshot.isActive == false
        case .connection:
            return connectionState != .reachable
        case .welcome, .demoExplanation, .menuBar:
            return false
        }
    }

    @MainActor
    private func runRouterCheck(force: Bool = false) async {
        guard force || connectionState == .idle else {
            return
        }

        connectionState = .checking
        let isReachable = await checkRouterReachability()
        connectionState = isReachable ? .reachable : .unreachable
    }

    private enum OnboardingStep {
        case welcome
        case access
        case demoExplanation
        case connection
        case menuBar
    }

    private enum OnboardingConnectionState {
        case idle
        case checking
        case reachable
        case unreachable

        var title: String {
            switch self {
            case .idle, .checking:
                return "Looking for Starlink"
            case .reachable:
                return "Starlink found"
            case .unreachable:
                return "Can't find Starlink"
            }
        }

        var detail: String {
            switch self {
            case .idle, .checking:
                return "StarBar is checking whether your Mac can reach the Starlink router on the local network."
            case .reachable:
                return "Your router responded, so StarBar can read local telemetry."
            case .unreachable:
                return "Make sure this Mac is on the Starlink Wi-Fi network, VPN is off, and local network access is allowed."
            }
        }

        var status: String {
            switch self {
            case .idle, .checking:
                return "Checking router"
            case .reachable:
                return "Router reachable"
            case .unreachable:
                return "Router not reachable"
            }
        }

        var statusDetail: String {
            switch self {
            case .idle, .checking:
                return "This usually takes a few seconds."
            case .reachable:
                return "Next is ready when you are."
            case .unreachable:
                return "You can retry, open Starlink's setup help, or explore StarBar with demo data."
            }
        }

        var tint: Color {
            switch self {
            case .idle, .checking:
                return StarBarTheme.accent
            case .reachable:
                return StarBarTheme.success
            case .unreachable:
                return StarBarTheme.warning
            }
        }
    }
}

private struct OnboardingChoiceButton: View {
    var systemImage: String
    var title: String
    var detail: String
    var tint: Color
    var trailingSystemImage: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(tint.opacity(0.16))
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(StarBarFonts.bold(15))
                        .foregroundStyle(.white)
                    Text(detail)
                        .font(StarBarFonts.regular(12))
                        .foregroundStyle(Color.white.opacity(0.56))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: trailingSystemImage ?? "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.42))
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .pointingHandCursor()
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
                .foregroundStyle(StarBarTheme.accent)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(StarBarFonts.bold(15))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(StarBarFonts.regular(13))
                    .foregroundStyle(Color.white.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
