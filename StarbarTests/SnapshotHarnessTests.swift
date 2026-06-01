import AppKit
import SwiftUI
import XCTest
@testable import Starbar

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
        try render(name: "alignment", view: AnyView(rootView(screen: .alignment)), to: outDir)
        try render(name: "support", view: AnyView(rootView(screen: .support)), to: outDir)
    }

    private func rootView(screen: StarbarScreen) -> some View {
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
}

private struct SnapshotRoot: View {
    let initialScreen: StarbarScreen
    @StateObject private var store = StarbarStore(initialSnapshot: .sample)

    var body: some View {
        StarbarRootView(
            store: store,
            openSystemSettings: {},
            quit: {},
            initialScreen: initialScreen
        )
    }
}
