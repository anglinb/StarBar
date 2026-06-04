import AppKit
import SwiftUI
import XCTest
@testable import StarBar

@MainActor
final class SnapshotHarnessTests: XCTestCase {
    func testRenderRootScreens() throws {
        guard ProcessInfo.processInfo.environment["STARBAR_SNAPSHOTS"] == "1" else {
            throw XCTSkip("set STARBAR_SNAPSHOTS=1 to render snapshots")
        }

        let outDir = URL(fileURLWithPath: "/tmp/starbar-snapshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        try render(name: "home", view: AnyView(rootView(screen: .home)), to: outDir)
        try render(name: "statistics", view: AnyView(rootView(screen: .statistics)), to: outDir)
        try render(name: "ping-success", view: AnyView(rootView(screen: .pingSuccess)), to: outDir)
        try render(name: "latency", view: AnyView(rootView(screen: .latency)), to: outDir)
        try render(name: "power-draw", view: AnyView(rootView(screen: .powerDraw)), to: outDir)
        try render(name: "throughput", view: AnyView(rootView(screen: .throughput)), to: outDir)
        try render(name: "network", view: AnyView(rootView(screen: .network)), to: outDir)
        try render(name: "events", view: AnyView(rootView(screen: .events)), to: outDir)
        try render(name: "subscription", view: AnyView(rootView(screen: .subscription)), to: outDir)
        try render(name: "obstructions", view: AnyView(rootView(screen: .obstructions)), to: outDir)
        try render(name: "alignment", view: AnyView(rootView(screen: .alignment)), to: outDir)
        try render(name: "speed-test", view: AnyView(rootView(screen: .speedTest)), to: outDir)
        try render(name: "support", view: AnyView(rootView(screen: .support)), to: outDir)
    }

    func testRenderMenuBarStatusItems() throws {
        guard ProcessInfo.processInfo.environment["STARBAR_SNAPSHOTS"] == "1" else {
            throw XCTSkip("set STARBAR_SNAPSHOTS=1 to render snapshots")
        }

        let outDir = URL(fileURLWithPath: "/tmp/starbar-snapshots/menu-bar", isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let snapshot = menuBarSnapshot()
        try renderMenuBarStrip(name: "menu-bar-all", modes: MenuBarDisplayMode.allCases, snapshot: snapshot, to: outDir)
        try renderMenuBarStrip(name: "menu-bar-default-order", modes: MenuBarDisplayMode.defaultOrder, snapshot: snapshot, to: outDir)

        for mode in MenuBarDisplayMode.allCases {
            try renderMenuBarStrip(name: "menu-bar-\(mode.rawValue)", modes: [mode], snapshot: snapshot, to: outDir)
        }
    }

    private func rootView(screen: StarBarScreen) -> some View {
        SnapshotRoot(initialScreen: screen)
            .frame(width: 430, height: 620)
    }

    private func render(name: String, view: AnyView, to dir: URL) throws {
        let size = NSSize(width: 430, height: 620)
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = hosting
        window.layoutIfNeeded()

        let runLoop = RunLoop.current
        for _ in 0..<3 {
            runLoop.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            XCTFail("no bitmap rep for \(name)")
            return
        }
        rep.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else {
            XCTFail("png encode failed for \(name)")
            return
        }
        let url = dir.appendingPathComponent("\(name).png")
        try png.write(to: url)
        print("SNAPSHOT \(name) -> \(url.path)")
    }

    private func menuBarSnapshot() -> StarlinkSnapshot {
        var history = HistorySummary.sample
        history.pingSuccessPercent = 93.4
        history.latestLatencyMs = 21
        history.currentUploadMbps = 0.304
        history.currentDownloadMbps = 8.0

        var snapshot = StarlinkSnapshot.sample
        snapshot.history = history
        return snapshot
    }

    private func renderMenuBarStrip(
        name: String,
        modes: [MenuBarDisplayMode],
        snapshot: StarlinkSnapshot,
        to dir: URL
    ) throws {
        let height: CGFloat = 32
        let horizontalInset: CGFloat = 8
        let itemGap: CGFloat = 8
        var buttons: [(button: NSButton, width: CGFloat)] = []

        for mode in modes {
            let button = NSButton(frame: .zero)
            button.isBordered = false
            button.imagePosition = .imageLeading
            button.contentTintColor = .white
            button.appearance = NSAppearance(named: .darkAqua)

            let length = StatusBarController.configureMenuBarButton(button, snapshot: snapshot, mode: mode)
            button.sizeToFit()
            let measuredWidth = length == NSStatusItem.variableLength ? button.fittingSize.width + 10 : length
            buttons.append((button, ceil(max(28, measuredWidth))))
        }

        let totalWidth = horizontalInset * 2
            + buttons.map(\.width).reduce(0, +)
            + itemGap * CGFloat(max(0, buttons.count - 1))
        let size = NSSize(width: ceil(totalWidth), height: height)
        let view = MenuBarSnapshotBackgroundView(frame: NSRect(origin: .zero, size: size))
        view.appearance = NSAppearance(named: .darkAqua)

        var x = horizontalInset
        for item in buttons {
            item.button.frame = NSRect(x: x, y: 0, width: item.width, height: height)
            item.button.autoresizingMask = []
            view.addSubview(item.button)
            x += item.width + itemGap
        }

        try render(name: name, view: view, size: size, to: dir)
    }

    private func render(name: String, view: NSView, size: NSSize, to dir: URL) throws {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = view
        window.layoutIfNeeded()

        let runLoop = RunLoop.current
        for _ in 0..<3 {
            runLoop.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }

        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            XCTFail("no bitmap rep for \(name)")
            return
        }
        rep.size = size
        view.cacheDisplay(in: view.bounds, to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else {
            XCTFail("png encode failed for \(name)")
            return
        }
        let url = dir.appendingPathComponent("\(name).png")
        try png.write(to: url)
        print("SNAPSHOT \(name) -> \(url.path)")
    }
}

private final class MenuBarSnapshotBackgroundView: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let top = NSColor(calibratedRed: 72 / 255, green: 128 / 255, blue: 182 / 255, alpha: 1)
        let bottom = NSColor(calibratedRed: 58 / 255, green: 105 / 255, blue: 145 / 255, alpha: 1)
        NSGradient(starting: top, ending: bottom)?.draw(in: bounds, angle: -90)
    }
}

private struct SnapshotRoot: View {
    let initialScreen: StarBarScreen
    @StateObject private var store = StarBarStore(initialSnapshot: .sample)

    var body: some View {
        StarBarRootView(
            store: store,
            openSystemSettings: {},
            quit: {},
            initialScreen: initialScreen,
            showsMenuBarConfigurationPanel: false
        )
    }
}
