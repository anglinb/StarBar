import AppKit
import SwiftUI

struct MenuBarStatusPanel: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            LatencyTile(snapshot: snapshot)
            ThroughputTile(snapshot: snapshot)
            PingTile(snapshot: snapshot)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 0)
        .fixedSize()
    }
}

private struct LatencyTile: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: iconName)
                .font(.system(size: 11, weight: .semibold))
            Text(latencyText)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(Color(NSColor.labelColor))
    }

    private var iconName: String {
        switch snapshot.health {
        case .healthy: "checkmark.seal.fill"
        case .degraded: "exclamationmark.triangle.fill"
        case .offline: "wifi.slash"
        case .unavailable: "questionmark.circle"
        }
    }

    private var latencyText: String {
        if let latency = snapshot.history?.latestLatencyMs ?? snapshot.dishStatus?.popPingLatencyMs {
            return "\(Int(latency.rounded())) ms"
        }
        return "-- ms"
    }
}

private struct ThroughputTile: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: -1) {
            row(arrow: "arrow.up", value: upText)
            row(arrow: "arrow.down", value: downText)
        }
        .foregroundStyle(Color(NSColor.labelColor))
    }

    private func row(arrow: String, value: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: arrow)
                .font(.system(size: 8, weight: .bold))
            Text(value)
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
        }
    }

    private var downText: String {
        formatRate(snapshot.history?.currentDownloadMbps ?? snapshot.dishStatus?.downlinkMbps)
    }

    private var upText: String {
        formatRate(snapshot.history?.currentUploadMbps ?? snapshot.dishStatus?.uplinkMbps)
    }

    private func formatRate(_ mbps: Double?) -> String {
        guard let mbps else {
            return "--"
        }
        let kbps = max(0, mbps * 125)
        if kbps < 1000 {
            return "\(String(format: "%3d", Int(kbps.rounded()))) KB/s"
        }

        let megabytes = kbps / 1000
        if megabytes < 10 {
            return "\(String(format: "%3.1f", megabytes)) MB/s"
        }

        return "\(String(format: "%3.0f", megabytes)) MB/s"
    }
}

private struct PingTile: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        VStack(alignment: .center, spacing: -1) {
            Text("PING")
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.4)
                .foregroundStyle(Color(NSColor.secondaryLabelColor))
            Text(pingText)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color(NSColor.labelColor))
        }
    }

    private var pingText: String {
        if let pct = snapshot.history?.pingSuccessPercent {
            if pct >= 99.95 {
                return "100%"
            }
            return "\(Int(pct.rounded()))%"
        }
        return "--"
    }
}

final class MenuBarPassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
