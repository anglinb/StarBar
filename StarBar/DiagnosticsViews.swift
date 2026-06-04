import Foundation
import SwiftUI

struct HomeDashboardView: View {
    var snapshot: StarlinkSnapshot
    var navigate: (StarBarScreen) -> Void
    var openFeedback: () -> Void
    var quit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if snapshot.health != .healthy {
                StatusAlertCard(snapshot: snapshot, navigate: navigate)
                    .padding(.horizontal, 18)
            }

            ShortcutList(navigate: navigate, snapshot: snapshot, openFeedback: openFeedback, quit: quit)

            if !snapshot.errors.isEmpty {
                ErrorSummary(errors: snapshot.errors)
                    .padding(.horizontal, 18)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 18)
    }
}

private struct StatusAlertCard: View {
    var snapshot: StarlinkSnapshot
    var navigate: (StarBarScreen) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: iconName)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(StarBarTheme.accent)
                    .frame(width: 22, height: 22)

                VStack(alignment: .leading, spacing: 4) {
                    Text(snapshot.statusTitle)
                        .font(StarBarTypography.heroTitle)
                        .foregroundStyle(StarBarTheme.primaryText)
                    Text(snapshot.primaryIssue)
                        .font(StarBarTypography.body)
                        .foregroundStyle(StarBarTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            Button {
                navigate(primaryAction)
            } label: {
                Text(primaryActionLabel)
                    .font(StarBarTypography.buttonTitle)
                    .foregroundStyle(StarBarTheme.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(StarBarTheme.accent.opacity(0.85), lineWidth: 1)
        )
    }

    private var iconName: String {
        switch snapshot.health {
        case .healthy: "checkmark.circle"
        case .degraded: "info.circle"
        case .offline: "wifi.slash"
        case .unavailable: "questionmark.circle"
        }
    }

    private var primaryAction: StarBarScreen {
        if snapshot.dishStatus?.isObstructed == true {
            return .obstructions
        }
        return .statistics
    }

    private var primaryActionLabel: String {
        if snapshot.dishStatus?.isObstructed == true {
            return "View obstructions"
        }
        return "View statistics"
    }
}

struct StarBarFeedbackFormView: View {
    @ObservedObject var licenseController: StarBarLicenseController
    var close: () -> Void = {}

    @State private var name = ""
    @State private var email = ""
    @State private var message = ""
    @State private var feedbackMessage: String?
    @State private var feedbackSucceeded = false
    @State private var isSubmitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(StarBarTheme.accent)
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Send Feedback")
                        .font(StarBarTypography.heroTitle)
                        .foregroundStyle(StarBarTheme.primaryText)
                    Text("Tell us what happened, what you expected, or what would make StarBar better.")
                        .font(StarBarTypography.body)
                        .foregroundStyle(StarBarTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                FeedbackTextField(title: "Name", text: $name, prompt: "Your name")
                FeedbackTextField(title: "Email", text: $email, prompt: "you@example.com")

                VStack(alignment: .leading, spacing: 7) {
                    Text("Message")
                        .font(StarBarFonts.bold(12))
                        .foregroundStyle(StarBarTheme.secondaryText)
                    TextEditor(text: $message)
                        .font(StarBarTypography.body)
                        .foregroundStyle(StarBarTheme.primaryText)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 120)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(StarBarTheme.border, lineWidth: 1)
                        }
                }
            }

            FeedbackContextSummary(snapshot: licenseController.snapshot)

            if let feedbackMessage {
                Text(feedbackMessage)
                    .font(StarBarTypography.body)
                    .foregroundStyle(feedbackSucceeded ? StarBarTheme.success : StarBarTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button(action: close) {
                    Text(feedbackSucceeded ? "Done" : "Cancel")
                        .font(StarBarTypography.buttonTitle)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    submit()
                } label: {
                    HStack(spacing: 8) {
                        if isSubmitting {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.72)
                        } else {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        Text(isSubmitting ? "Sending" : "Submit")
                            .font(StarBarTypography.buttonTitle)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(StarBarTheme.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .foregroundStyle(Color.black)
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
            }
        }
        .padding(22)
        .frame(width: 430)
        .background(StarBarTheme.background)
        .foregroundStyle(StarBarTheme.primaryText)
        .preferredColorScheme(.dark)
    }

    private func submit() {
        guard isSubmitting == false else {
            return
        }

        isSubmitting = true
        feedbackMessage = nil
        feedbackSucceeded = false

        Task {
            let result = await licenseController.submitFeedback(
                name: name,
                email: email,
                message: message
            )

            await MainActor.run {
                isSubmitting = false
                feedbackSucceeded = result.isSuccess
                feedbackMessage = result.message
                if result.isSuccess {
                    message = ""
                }
            }
        }
    }
}

private struct FeedbackTextField: View {
    var title: String
    @Binding var text: String
    var prompt: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(StarBarFonts.bold(12))
                .foregroundStyle(StarBarTheme.secondaryText)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(StarBarTypography.body)
                .foregroundStyle(StarBarTheme.primaryText)
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(StarBarTheme.border, lineWidth: 1)
                }
        }
    }
}

private struct FeedbackContextSummary: View {
    var snapshot: StarBarLicenseSnapshot

    var body: some View {
        HStack(spacing: 8) {
            FeedbackContextPill(title: "Mode", value: StarBarAppSettings.isDemoModeEnabled ? "Demo" : "Live")
            FeedbackContextPill(title: "License", value: snapshot.licenseKey ?? "None")
            if let subscription = snapshot.subscription {
                FeedbackContextPill(title: "Subscription", value: subscription.status)
            }
        }
    }
}

private struct FeedbackContextPill: View {
    var title: String
    var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(StarBarFonts.bold(9))
                .foregroundStyle(StarBarTheme.secondaryText)
            Text(value)
                .font(StarBarFonts.bold(11))
                .foregroundStyle(StarBarTheme.primaryText)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .frame(height: 42)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct ShortcutList: View {
    var navigate: (StarBarScreen) -> Void
    var snapshot: StarlinkSnapshot
    var openFeedback: () -> Void
    var quit: () -> Void

    private let screens: [StarBarScreen] = [
        .menuBar,
        .statistics,
        .network,
        // Hardware is hidden from the main dashboard; version details live in Settings > Starlink.
        // .hardware,
        .obstructions,
        .alignment,
        .speedTest,
        .settings,
        .support
    ]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(screens.enumerated()), id: \.element.id) { index, screen in
                Button {
                    navigate(screen)
                } label: {
                    ShortcutRow(
                        title: screen.title,
                        subtitle: subtitle(for: screen),
                        icon: icon(for: screen)
                    )
                }
                .buttonStyle(.plain)

                if index < screens.count - 1 {
                    Divider()
                        .overlay(StarBarTheme.divider)
                        .padding(.leading, 60)
                }
            }

            Divider()
                .overlay(StarBarTheme.divider)
                .padding(.leading, 60)

            Button(action: openFeedback) {
                ShortcutRow(
                    title: "Feedback",
                    subtitle: "Send a message to StarBar support",
                    icon: "bubble.left.and.bubble.right",
                    showsChevron: false
                )
            }
            .buttonStyle(.plain)

            Divider()
                .overlay(StarBarTheme.divider)
                .padding(.leading, 60)

            Button(action: quit) {
                ShortcutRow(
                    title: "Quit StarBar",
                    subtitle: "Close the menu bar app",
                    icon: "power",
                    showsChevron: false
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func icon(for screen: StarBarScreen) -> String {
        switch screen {
        case .menuBar: "menubar.rectangle"
        case .statistics: "chart.bar"
        case .network: "wifi"
        case .subscription: "creditcard"
        case .hardware: "shippingbox"
        case .obstructions: "circle.dotted"
        case .alignment: "location.north.line"
        case .speedTest: "gauge.with.dots.needle.50percent"
        case .settings: "gearshape"
        case .support: "questionmark.circle"
        default: screen.systemImage
        }
    }

    private func subtitle(for screen: StarBarScreen) -> String? {
        switch screen {
        case .menuBar:
            return MenuBarDisplayMode.storedOrder.map(\.title).joined(separator: ", ")
        case .network:
            let count = snapshot.routerStatus?.clientCount ?? snapshot.routerClients.count
            return count > 0 ? "\(count) device\(count == 1 ? "" : "s")" : nil
        case .hardware:
            return snapshot.productLabel
        case .obstructions:
            if let map = snapshot.obstructionMap {
                return "\(formatNumber(map.obstructedPercent, digits: 1))% obstructed"
            }
            return nil
        case .alignment:
            return snapshot.alignmentStatusTitle
        case .support:
            return "Local troubleshooting"
        default:
            return nil
        }
    }
}

private struct ShortcutRow: View {
    var title: String
    var subtitle: String?
    var icon: String
    var showsChevron = true

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .light))
                .foregroundStyle(StarBarTheme.primaryText)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(StarBarTypography.rowTitle)
                    .foregroundStyle(StarBarTheme.primaryText)
                if let subtitle {
                    Text(subtitle)
                        .font(StarBarTypography.rowDetail)
                        .foregroundStyle(StarBarTheme.secondaryText)
                }
            }

            Spacer(minLength: 0)

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(StarBarTheme.muted)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

struct StatisticsScreen: View {
    var snapshot: StarlinkSnapshot
    var navigate: (StarBarScreen) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if snapshot.dishStatus?.isObstructed == true {
                InlineWarning(text: "Starlink is obstructed. Recent interruptions may correlate with the obstruction map.")
            }

            Button { navigate(.pingSuccess) } label: {
                MetricCard(
                    title: "Ping success",
                    value: snapshot.history?.pingSuccessPercent.map { "\(formatNumber($0, digits: 1))%" } ?? "--",
                    subtitle: "last 15 minutes",
                    systemImage: "",
                    tint: StarBarTheme.success,
                    values: snapshot.history?.pingSuccessSamples
                )
            }
            .buttonStyle(.plain)

            Button { navigate(.latency) } label: {
                MetricCard(
                    title: "Latency",
                    value: latencyValue(snapshot.history),
                    subtitle: "median, last 15 minutes",
                    systemImage: "",
                    tint: StarBarTheme.accent,
                    values: snapshot.history?.latencySamples
                )
            }
            .buttonStyle(.plain)

            Button { navigate(.powerDraw) } label: {
                MetricCard(
                    title: "Power draw",
                    value: snapshot.history?.averagePowerWatts.map { "\(formatNumber($0, digits: 0)) W" } ?? "--",
                    subtitle: "average, last 15 minutes",
                    systemImage: "",
                    tint: StarBarTheme.warning,
                    values: snapshot.history?.powerSamplesWatts
                )
            }
            .buttonStyle(.plain)

            Button { navigate(.throughput) } label: {
                MetricCard(
                    title: "Throughput",
                    value: "\(formatNumber(snapshot.history?.currentDownloadMbps ?? 0, digits: 0)) Mbps",
                    subtitle: "download",
                    systemImage: "",
                    tint: StarBarTheme.accent,
                    values: snapshot.history?.downloadSamplesMbps
                )
            }
            .buttonStyle(.plain)

            Button { navigate(.events) } label: {
                MetricCard(
                    title: "Events & outages",
                    value: "\(snapshot.history?.events.count ?? 0)",
                    subtitle: "events, last 15 minutes",
                    systemImage: "",
                    tint: StarBarTheme.danger,
                    values: eventBars(snapshot.history?.events ?? [])
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func latencyValue(_ history: HistorySummary?) -> String {
        guard let history, let median = history.medianLatencyMs else {
            return "--"
        }
        return "\(Int(median.rounded())) ms"
    }
}

struct PingSuccessDetailScreen: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        let history = snapshot.history
        let routerPingSuccess = routerPingSuccessPercent

        VStack(alignment: .leading, spacing: 14) {
            DetailHero(
                title: "Starlink",
                subtitle: "Ping success",
                value: history?.pingSuccessPercent.map { "\(formatNumber($0, digits: 2))%" } ?? "--",
                secondaryValue: routerPingSuccess.map { "\(formatNumber($0, digits: 2))%" },
                secondaryLabel: "Router"
            )

            DetailChartCard(
                title: "Starlink",
                subtitle: "Ping success",
                values: history?.pingSuccessSamples ?? [],
                tint: StarBarTheme.success,
                valueFormatter: { "\(formatNumber($0 * 100, digits: 1))%" }
            )

            SectionBlock(title: "Checks") {
                SummaryRow(title: "This Mac", value: snapshot.routerStatus == nil ? "--" : "Online", detail: "Local router telemetry is \(snapshot.routerStatus == nil ? "unavailable" : "responding").")
                SummaryRow(title: "Starlink", value: history?.pingSuccessPercent.map { "\(formatNumber($0, digits: 2))%" } ?? "--", detail: "Derived from recent dish ping drop history.")
                SummaryRow(title: "Router", value: routerPingSuccess.map { "\(formatNumber($0, digits: 2))%" } ?? "--", detail: "Derived from router client ping drop history when exposed.")
                SummaryRow(title: "DNS", value: "100.00%", detail: "No DNS failure signal reported by local telemetry.")
            }

            ExplainerCard(
                title: "What is ping success?",
                text: "Ping success tracks how often checks reach their destination. Short drops can be normal, but repeated drops help isolate whether the issue is the Starlink link, the router, or DNS."
            )
        }
    }

    private var routerPingSuccessPercent: Double? {
        guard let samples = snapshot.routerClientHistory?.pingDropRate, !samples.isEmpty else {
            return nil
        }
        let averageDrop = samples.reduce(0, +) / Double(samples.count)
        return max(0, min(100, (1 - averageDrop) * 100))
    }
}

struct LatencyDetailScreen: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        let samples = snapshot.history?.latencySamples ?? []

        VStack(alignment: .leading, spacing: 14) {
            DetailHero(
                title: "Router",
                subtitle: "Latency",
                value: snapshot.history?.medianLatencyMs.map { "\(formatNumber($0, digits: 0)) ms" } ?? "--",
                secondaryValue: snapshot.history?.latestLatencyMs.map { "\(formatNumber($0, digits: 0)) ms" },
                secondaryLabel: "Latest"
            )

            DetailChartCard(
                title: "Starlink",
                subtitle: "Latency",
                values: samples,
                tint: StarBarTheme.accent,
                valueFormatter: { "\(formatNumber($0, digits: 0)) ms" }
            )

            HStack(spacing: 10) {
                SummaryTile(title: "P95", value: percentile(samples, 0.95).map { "\(formatNumber($0, digits: 0)) ms" } ?? "--")
                SummaryTile(title: "Max", value: samples.max().map { "\(formatNumber($0, digits: 0)) ms" } ?? "--")
                SummaryTile(title: "Router", value: snapshot.routerStatus?.popPingLatencyMs.map { "\(formatNumber($0, digits: 0)) ms" } ?? "--")
            }

            SectionBlock(title: "Latency distribution") {
                CompactBarChartView(
                    values: latencyDistribution(samples),
                    positiveTint: StarBarTheme.accent,
                    negativeTint: StarBarTheme.accent,
                    scrubTint: StarBarTheme.accent,
                    showsScrubValue: true,
                    scrubValueFormatter: { index, count in
                        formatLatencyDistributionBin(index: index, count: count, samples: samples)
                    }
                )
                    .frame(height: 72)
            }

            ExplainerCard(
                title: "What is latency?",
                text: "Latency is the round-trip time for internet requests. Higher latency is most noticeable during gaming, calls, and fast browsing, and can rise with weather or network congestion."
            )
        }
    }
}

struct PowerDrawDetailScreen: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        let samples = snapshot.history?.powerSamplesWatts ?? []

        VStack(alignment: .leading, spacing: 14) {
            DetailHero(
                title: "Starlink",
                subtitle: "Power draw",
                value: snapshot.history?.averagePowerWatts.map { "\(formatNumber($0, digits: 0)) W" } ?? "--",
                secondaryValue: samples.last.map { "\(formatNumber($0, digits: 0)) W" },
                secondaryLabel: "Current"
            )

            DetailChartCard(
                title: "Starlink",
                subtitle: "Power draw",
                values: samples,
                tint: StarBarTheme.warning,
                valueFormatter: { "\(formatNumber($0, digits: 0)) W" }
            )

            HStack(spacing: 10) {
                SummaryTile(title: "Min", value: samples.min().map { "\(formatNumber($0, digits: 0)) W" } ?? "--")
                SummaryTile(title: "Max", value: samples.max().map { "\(formatNumber($0, digits: 0)) W" } ?? "--")
                SummaryTile(title: "Mode", value: "Auto")
            }

            ExplainerCard(
                title: "What is power draw?",
                text: "Power draw measures how much power the Starlink terminal is using. It can change with traffic, temperature, heating, snow melt, and sleep schedule state."
            )
        }
    }
}

struct ThroughputDetailScreen: View {
    var snapshot: StarlinkSnapshot
    var navigate: (StarBarScreen) -> Void

    var body: some View {
        let download = snapshot.history?.downloadSamplesMbps ?? []
        let upload = snapshot.history?.uploadSamplesMbps ?? []

        VStack(alignment: .leading, spacing: 14) {
            DetailHero(
                title: "Starlink",
                subtitle: "Throughput",
                value: "\(formatNumber(snapshot.history?.currentDownloadMbps ?? 0, digits: 2)) Mbps",
                secondaryValue: "\(formatNumber(snapshot.history?.currentUploadMbps ?? 0, digits: 2)) Mbps",
                secondaryLabel: "Upload"
            )

            Button {
                navigate(.speedTest)
            } label: {
                Text("Speed test")
                    .font(StarBarTypography.buttonTitle)
                    .foregroundStyle(Color.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            DetailChartCard(
                title: "Download",
                subtitle: "Mbps",
                values: download,
                tint: StarBarTheme.accent,
                valueFormatter: { "\(formatNumber($0, digits: 2)) Mbps" }
            )
            DetailChartCard(
                title: "Upload",
                subtitle: "Mbps",
                values: upload,
                tint: StarBarTheme.success,
                valueFormatter: { "\(formatNumber($0, digits: 2)) Mbps" }
            )

            HStack(spacing: 10) {
                SummaryTile(title: "Peak down", value: download.max().map { "\(formatNumber($0, digits: 2))" } ?? "--")
                SummaryTile(title: "Peak up", value: upload.max().map { "\(formatNumber($0, digits: 2))" } ?? "--")
                SummaryTile(title: "Now", value: snapshot.throughputMenuBarTitle ?? "--")
            }

            ExplainerCard(
                title: "What is throughput?",
                text: "Download and upload throughput measure how much data moves over the Starlink connection. Spikes are normal when apps sync, stream, or run a speed test."
            )
        }
    }
}

struct EventsScreen: View {
    var snapshot: StarlinkSnapshot
    var scrollToEvent: (StarlinkEvent.ID) -> Void = { _ in }

    @State private var selectedEventID: StarlinkEvent.ID?
    @State private var showShortEvents = true
    @State private var enabledSources: Set<StarlinkEventSourceGroup> = Set(StarlinkEventSourceGroup.allCases)

    var body: some View {
        let allEvents = snapshot.history?.events ?? []
        let events = filteredEvents(from: allEvents)
        let selectedEvent = selectedEventID.flatMap { id in allEvents.first { $0.id == id } }

        LazyVStack(alignment: .leading, spacing: 12, pinnedViews: [.sectionHeaders]) {
            Section {
                if let selectedEvent {
                    EventDetailCard(event: selectedEvent)
                }

                Text("Recent".uppercased())
                    .font(StarBarTypography.sectionLabel)
                    .foregroundStyle(StarBarTheme.secondaryText)

                if events.isEmpty {
                    EmptyState(text: "No outage events reported in the latest Starlink history window.")
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(events) { event in
                            Button {
                                selectedEventID = event.id
                            } label: {
                                EventRow(event: event, isSelected: event.id == selectedEventID)
                            }
                            .buttonStyle(.plain)
                            .id(event.id)
                        }
                    }
                }
            } header: {
                EventsPinnedHeader(
                    allEventCount: allEvents.count,
                    totalOutageSeconds: snapshot.history?.totalOutageSeconds ?? 0,
                    longestEventSeconds: snapshot.history?.longestEventSeconds ?? 0,
                    filterSummary: filterSummary,
                    events: events,
                    showShortEvents: $showShortEvents,
                    enabledSources: $enabledSources
                ) { event in
                    selectedEventID = event.id
                    scrollToEvent(event.id)
                }
            }
        }
    }

    private func filteredEvents(from events: [StarlinkEvent]) -> [StarlinkEvent] {
        events.filter { event in
            (showShortEvents || event.durationSeconds >= 1) && enabledSources.contains(event.sourceGroup)
        }
    }

    private var filterSummary: String {
        let sourceCount = enabledSources.count
        let sourceText = sourceCount == StarlinkEventSourceGroup.allCases.count ? "all sources" : "\(sourceCount) sources"
        return "\(showShortEvents ? "including" : "hiding") short events, \(sourceText)"
    }
}

private struct EventsPinnedHeader: View {
    var allEventCount: Int
    var totalOutageSeconds: Double
    var longestEventSeconds: Double
    var filterSummary: String
    var events: [StarlinkEvent]
    @Binding var showShortEvents: Bool
    @Binding var enabledSources: Set<StarlinkEventSourceGroup>
    var onSelect: (StarlinkEvent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Events & outages")
                        .font(StarBarTypography.heroTitle)
                    Text(filterSummary)
                        .font(StarBarTypography.metricCaption)
                        .foregroundStyle(StarBarTheme.secondaryText)
                }
                Spacer()
                EventFilterMenu(
                    showShortEvents: $showShortEvents,
                    enabledSources: $enabledSources
                )
            }

            HStack(spacing: 10) {
                SummaryTile(title: "Events", value: "\(allEventCount)")
                SummaryTile(title: "Downtime", value: "\(formatNumber(totalOutageSeconds, digits: 0))s")
                SummaryTile(title: "Longest", value: "\(formatNumber(longestEventSeconds, digits: 0))s")
            }

            EventTimelineChartView(events: events, tint: StarBarTheme.danger, onSelect: onSelect)
                .frame(height: 54)
                .padding(.vertical, 6)
        }
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StarBarTheme.background)
        .zIndex(1)
    }
}

struct NetworkScreen: View {
    var snapshot: StarlinkSnapshot

    @State private var tab: NetworkTab = .devices

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                HealthChip(title: "Dish", isOnline: snapshot.dishStatus != nil)
                HealthChip(title: "Router", isOnline: snapshot.routerStatus != nil)
                if let latency = snapshot.routerStatus?.dishPingLatencyMs {
                    HealthChip(title: "\(formatNumber(latency, digits: 1)) ms to dish", isOnline: true)
                }
            }

            Picker("Network", selection: $tab) {
                ForEach(NetworkTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            switch tab {
            case .devices:
                NetworkDevicesTab(snapshot: snapshot)
            case .nodes:
                NetworkNodesTab(snapshot: snapshot)
            }
        }
    }
}

private enum NetworkTab: String, CaseIterable, Identifiable {
    case devices
    case nodes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .devices: "Devices"
        case .nodes: "Nodes"
        }
    }
}

private struct NetworkDevicesTab: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let currentMac = snapshot.currentMacClient {
                Text("This Mac".uppercased())
                    .font(StarBarTypography.sectionLabel)
                    .tracking(0.6)
                    .foregroundStyle(StarBarTheme.muted)
                DeviceRow(client: currentMac, isCurrentMac: true)
            }

            Text("Devices".uppercased())
                .font(StarBarTypography.sectionLabel)
                .foregroundStyle(StarBarTheme.secondaryText)

            VStack(spacing: 8) {
                ForEach(snapshot.routerClients) { client in
                    DeviceRow(client: client, isCurrentMac: client.id == snapshot.currentMacClient?.id)
                }
            }
        }
    }
}

private struct NetworkNodesTab: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NodeRow(
                title: snapshot.productLabel == "Mini" ? "Starlink Mini" : snapshot.productLabel,
                detail: snapshot.routerDeviceInfo?.dishCohoused == true ? "Built-in router" : "Starlink router",
                value: "\(snapshot.routerStatus?.clientCount ?? snapshot.routerClients.count) devices",
                systemImage: "wifi.router"
            )

            NodeRow(
                title: "Extend WiFi coverage",
                detail: "Add a mesh node in the Starlink app",
                value: "Setup",
                systemImage: "plus"
            )

            if !snapshot.routerRadioStats.isEmpty {
                Text("Radio".uppercased())
                    .font(StarBarTypography.sectionLabel)
                    .tracking(0.6)
                    .foregroundStyle(StarBarTheme.muted)

                VStack(spacing: 8) {
                    ForEach(snapshot.routerRadioStats) { radio in
                        RadioStatsRow(radio: radio)
                    }
                }
            }

            if !snapshot.routerNetworkInterfaces.isEmpty {
                Text("Interfaces".uppercased())
                    .font(StarBarTypography.sectionLabel)
                    .tracking(0.6)
                    .foregroundStyle(StarBarTheme.muted)

                VStack(spacing: 8) {
                    ForEach(snapshot.routerNetworkInterfaces) { networkInterface in
                        NetworkInterfaceRow(networkInterface: networkInterface)
                    }
                }
            }
        }
    }
}

private struct NodeRow: View {
    var title: String
    var detail: String
    var value: String
    var systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(StarBarTheme.secondaryText)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(StarBarTypography.rowTitle)
                Text(detail)
                    .font(StarBarTypography.rowDetail)
                    .foregroundStyle(StarBarTheme.secondaryText)
            }
            Spacer()
            Text(value)
                .font(StarBarTypography.rowDetail)
                .foregroundStyle(StarBarTheme.secondaryText)
        }
        .padding(12)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct SubscriptionScreen: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            InlineWarning(text: "Subscription details are not exposed by the local Starlink telemetry endpoints. StarBar can show this once a Starlink account API connection is added.")

            SummaryRow(
                title: "Plan",
                value: "--",
                detail: "The recording shows Roam - Unlimited"
            )

            SummaryRow(
                title: "Terminal",
                value: snapshot.dishDisplayId,
                detail: snapshot.productLabel
            )

            SummaryRow(
                title: "Service",
                value: snapshot.health.title,
                detail: snapshot.primaryIssue
            )
        }
    }
}

struct ObstructionsScreen: View {
    var snapshot: StarlinkSnapshot
    var navigate: (StarBarScreen) -> Void

    var body: some View {
        let map = snapshot.obstructionMap ?? .sample

        VStack(alignment: .leading, spacing: 14) {
            ObstructionMapView(map: map)

            InlineWarning(text: snapshot.dishStatus?.isObstructed == true ? "Starlink is partially obstructed. Events may become more accurate as the map collects data." : map.accuracyDescription)

            VStack(spacing: 8) {
                Button {
                    navigate(.alignment)
                } label: {
                    Text("Align Starlink")
                }
                .buttonStyle(StarlinkUtilityButtonStyle(tone: .dark))

                Button {
                    navigate(.support)
                } label: {
                    Text("Find a new location")
                }
                .buttonStyle(StarlinkUtilityButtonStyle(tone: .light))
            }
        }
    }
}

struct AlignmentScreen: View {
    var snapshot: StarlinkSnapshot
    var navigate: (StarBarScreen) -> Void

    var body: some View {
        let isObstructed = snapshot.dishStatus?.isObstructed == true
        let title = isObstructed ? "Starlink is misaligned" : snapshot.alignmentStatusTitle
        let detail = isObstructed ? "Align your Starlink with the outline." : snapshot.alignmentStatusDetail

        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(StarBarTypography.heroTitle)
                Text(detail)
                    .font(StarBarTypography.body)
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            AlignmentCompassView(
                azimuth: snapshot.dishStatus?.boresightAzimuthDeg,
                elevation: snapshot.dishStatus?.boresightElevationDeg,
                isObstructed: isObstructed
            )
            .frame(height: 360)

            Button {
                navigate(.obstructions)
            } label: {
                Text("View obstructions")
            }
            .buttonStyle(StarlinkUtilityButtonStyle(tone: .dark))
        }
    }
}

private struct AlignmentCompassView: View {
    var azimuth: Double?
    var elevation: Double?
    var isObstructed: Bool

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height * 0.66)
            let radiusX = proxy.size.width * 0.33
            let radiusY = proxy.size.height * 0.17
            let degrees = azimuth ?? 42
            let angle = Angle(degrees: degrees - 90).radians
            let dishOffset = CGPoint(x: cos(angle) * radiusX * 0.20, y: sin(angle) * radiusY * 0.16)

            ZStack {
                NativeSkyStageBackground()

                Canvas { context, _ in
                    drawCompassDots(
                        in: &context,
                        center: center,
                        radiusX: radiusX,
                        radiusY: radiusY,
                        opacity: 0.50
                    )

                    if azimuth == nil {
                        drawRotationArrow(in: &context, center: center, radiusX: radiusX, radiusY: radiusY)
                    }
                }

                Group {
                    Text("N").position(x: center.x, y: center.y - radiusY * 1.28)
                    Text("E").position(x: center.x + radiusX * 1.12, y: center.y)
                    Text("S").position(x: center.x, y: center.y + radiusY * 1.28)
                    Text("W").position(x: center.x - radiusX * 1.12, y: center.y)
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))

                FauxStarlinkDishView()
                    .frame(width: 92, height: 66)
                    .rotationEffect(.degrees((degrees / 9) - 18))
                    .position(x: center.x + dishOffset.x, y: center.y - radiusY * 2.28 + dishOffset.y)
            }
        }
    }

    private func drawCompassDots(
        in context: inout GraphicsContext,
        center: CGPoint,
        radiusX: CGFloat,
        radiusY: CGFloat,
        opacity: Double
    ) {
        for index in 0..<96 {
            guard index % 2 == 0 || index % 5 == 0 else {
                continue
            }
            let angle = Double(index) / 96 * Double.pi * 2
            let point = CGPoint(
                x: center.x + cos(angle) * radiusX,
                y: center.y + sin(angle) * radiusY
            )
            let dot = CGRect(x: point.x - 1.15, y: point.y - 1.15, width: 2.3, height: 2.3)
            context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(opacity)))
        }
    }

    private func drawRotationArrow(
        in context: inout GraphicsContext,
        center: CGPoint,
        radiusX: CGFloat,
        radiusY: CGFloat
    ) {
        let arrowCenter = CGPoint(x: center.x + radiusX * 0.78, y: center.y + radiusY * 0.70)
        var path = Path()
        path.addArc(
            center: arrowCenter,
            radius: radiusY * 1.08,
            startAngle: .degrees(40),
            endAngle: .degrees(105),
            clockwise: false
        )
        context.stroke(path, with: .color(.white.opacity(0.92)), style: StrokeStyle(lineWidth: 4, lineCap: .round))

        var head = Path()
        head.move(to: CGPoint(x: arrowCenter.x - radiusY * 0.30, y: arrowCenter.y + radiusY * 0.79))
        head.addLine(to: CGPoint(x: arrowCenter.x - radiusY * 0.50, y: arrowCenter.y + radiusY * 0.97))
        head.addLine(to: CGPoint(x: arrowCenter.x - radiusY * 0.13, y: arrowCenter.y + radiusY * 1.03))
        context.fill(head, with: .color(.white.opacity(0.92)))
    }
}

private enum StarlinkUtilityButtonTone {
    case dark
    case light
}

private struct StarlinkUtilityButtonStyle: ButtonStyle {
    var tone: StarlinkUtilityButtonTone

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(StarBarTypography.buttonTitle)
            .foregroundStyle(tone == .light ? Color.black : StarBarTheme.primaryText)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .opacity(configuration.isPressed ? 0.72 : 1)
    }

    private var background: Color {
        switch tone {
        case .dark:
            return StarBarTheme.elevated
        case .light:
            return Color.white
        }
    }
}

struct NativeSkyStageBackground: View {
    var body: some View {
        RadialGradient(
            colors: [
                Color.white.opacity(0.16),
                Color(red: 0.025, green: 0.04, blue: 0.035).opacity(0.9),
                Color.black.opacity(0.98)
            ],
            center: .center,
            startRadius: 8,
            endRadius: 240
        )
        .overlay(
            LinearGradient(
                colors: [
                    Color.black.opacity(0.15),
                    Color.black.opacity(0.0),
                    Color.black.opacity(0.35)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

struct FauxStarlinkDishView: View {
    var isHighlighted: Bool = false

    var body: some View {
        Canvas { context, size in
            let shadow = CGRect(x: size.width * 0.18, y: size.height * 0.68, width: size.width * 0.64, height: size.height * 0.20)
            var shadowContext = context
            shadowContext.addFilter(.blur(radius: 5))
            shadowContext.fill(Path(ellipseIn: shadow), with: .color(.black.opacity(0.72)))

            var outline = Path()
            outline.move(to: CGPoint(x: size.width * 0.20, y: size.height * 0.35))
            outline.addLine(to: CGPoint(x: size.width * 0.62, y: size.height * 0.12))
            outline.addLine(to: CGPoint(x: size.width * 0.86, y: size.height * 0.35))
            outline.addLine(to: CGPoint(x: size.width * 0.45, y: size.height * 0.63))
            outline.closeSubpath()
            context.stroke(outline, with: .color(.white.opacity(0.34)), lineWidth: 2)

            var plate = Path()
            plate.move(to: CGPoint(x: size.width * 0.23, y: size.height * 0.35))
            plate.addLine(to: CGPoint(x: size.width * 0.61, y: size.height * 0.17))
            plate.addLine(to: CGPoint(x: size.width * 0.81, y: size.height * 0.35))
            plate.addLine(to: CGPoint(x: size.width * 0.45, y: size.height * 0.57))
            plate.closeSubpath()

            context.fill(
                plate,
                with: .linearGradient(
                    Gradient(colors: [
                        .white,
                        .white.opacity(isHighlighted ? 0.96 : 0.82)
                    ]),
                    startPoint: CGPoint(x: size.width * 0.25, y: size.height * 0.20),
                    endPoint: CGPoint(x: size.width * 0.78, y: size.height * 0.54)
                )
            )

            if isHighlighted {
                for point in [
                    CGPoint(x: size.width * 0.42, y: size.height * 0.32),
                    CGPoint(x: size.width * 0.51, y: size.height * 0.36),
                    CGPoint(x: size.width * 0.60, y: size.height * 0.40)
                ] {
                    context.fill(
                        Path(ellipseIn: CGRect(x: point.x - 2, y: point.y - 2, width: 4, height: 4)),
                        with: .color(Color(red: 0.90, green: 0.02, blue: 0.03))
                    )
                }
            }
        }
        .clipped()
    }
}

struct SpeedTestScreen: View {
    @ObservedObject var store: StarBarStore
    @State private var showsAdvanced = false

    private var snapshot: StarlinkSnapshot {
        store.snapshot
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NativeSpeedTestCard(
                state: store.nativeSpeedTest,
                routerStatus: snapshot.routerSpeedtestStatus,
                routerLatencyMs: snapshot.routerStatus?.popPingLatencyMs ?? snapshot.routerStatus?.pingLatencyMs,
                start: store.startNativeSpeedTest,
                cancel: store.cancelNativeSpeedTest
            )

            SpeedTestAdvancedSection(
                isExpanded: $showsAdvanced,
                snapshot: snapshot,
                clientInternetState: store.clientInternetSpeedTest,
                clientRouterState: store.clientRouterSpeedTest,
                history: store.speedTestHistory,
                startClientInternet: store.startClientInternetSpeedTest,
                cancelClientInternet: store.cancelClientInternetSpeedTest,
                startClientRouter: store.startClientRouterSpeedTest,
                cancelClientRouter: store.cancelClientRouterSpeedTest,
                deleteHistoryEntry: store.deleteSpeedTestHistoryEntry,
                clearHistory: store.clearSpeedTestHistory
            )
        }
    }
}

private struct NativeSpeedTestCard: View {
    var state: NativeSpeedTestState
    var routerStatus: RouterSpeedtestStatus?
    var routerLatencyMs: Double?
    var start: () -> Void
    var cancel: () -> Void

    var body: some View {
        VStack(alignment: .center, spacing: 16) {
            ZStack {
                Text("STARLINK")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .tracking(1.4)
                    .frame(maxWidth: .infinity)

                HStack {
                    Spacer()
                    SpeedTestPhaseBadge(phase: state.phase)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                SpeedTestReading(
                    title: "DOWNLOAD",
                    value: formatMainSpeed(downloadMbps),
                    unit: "Mbps",
                    isActive: state.isRunning && state.stage == .download
                )
                SpeedTestReading(
                    title: "UPLOAD",
                    value: formatMainSpeed(uploadMbps),
                    unit: "Mbps",
                    isActive: state.isRunning && state.stage == .upload
                )
                SpeedTestReading(
                    title: "PING",
                    value: formatMainLatency(latencyMs),
                    unit: "ms",
                    isActive: state.isRunning && state.stage == .ping
                )
            }

            Button(action: state.isRunning ? cancel : start) {
                HStack(spacing: 8) {
                    if state.isRunning {
                        ProgressView()
                            .scaleEffect(0.58)
                            .controlSize(.small)
                    }
                    Text(buttonTitle)
                }
                    .font(StarBarTypography.buttonTitle)
                    .foregroundStyle(state.isRunning ? StarBarTheme.primaryText : Color.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(state.isRunning ? StarBarTheme.elevated : Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            if let footerText {
                Text(footerText)
                    .font(StarBarTypography.metricCaption)
                    .foregroundStyle(footerTint)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(14)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(StarBarTheme.border, lineWidth: 1)
        )
    }

    private var result: NativeSpeedTestResult? {
        state.result
    }

    private var downloadMbps: Double? {
        result?.downloadMbps ?? routerStatus?.downloadMbps
    }

    private var uploadMbps: Double? {
        result?.uploadMbps ?? routerStatus?.uploadMbps
    }

    private var latencyMs: Double? {
        if let latency = result?.latencyMs {
            return latency
        }
        if state.isRunning || routerStatus?.running == true {
            return routerLatencyMs
        }
        return nil
    }

    private var buttonTitle: String {
        if state.isRunning {
            return "Stop watching"
        }
        if state.phase == .complete {
            return "Run again"
        }
        return "Start"
    }

    private var footerText: String? {
        if let error = result?.error, state.phase == .failed {
            return error
        }
        if let id = routerStatus?.id, state.phase != .idle || routerStatus?.hasResult == true {
            return "ID \(id)"
        }
        if let completedAt = result?.completedAt {
            return "Completed \(completedAt.formatted(date: .omitted, time: .shortened))"
        }
        return nil
    }

    private var footerTint: Color {
        state.phase == .failed ? StarBarTheme.danger : StarBarTheme.muted
    }

    private func formatMainSpeed(_ value: Double?) -> String {
        guard let value else {
            return "0"
        }
        return formatNumber(value, digits: value >= 10 ? 0 : 1)
    }

    private func formatMainLatency(_ value: Double?) -> String {
        guard let value else {
            return "0"
        }
        return formatNumber(value, digits: 0)
    }
}

private struct SpeedTestReading: View {
    var title: String
    var value: String
    var unit: String
    var isActive = false

    var body: some View {
        VStack(alignment: .center, spacing: 5) {
            Text(title)
                .font(StarBarTypography.tinyLabel)
                .foregroundStyle(StarBarTheme.muted)
                .lineLimit(1)

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 33, weight: .bold, design: .default))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.58)
                Text(unit)
                    .font(StarBarTypography.metricUnit)
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .lineLimit(1)
            }
            .modifier(ShimmerModifier(isActive: isActive))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(isActive ? StarBarTheme.elevated.opacity(0.72) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct ShimmerModifier: ViewModifier {
    var isActive: Bool
    @State private var offset: CGFloat = -90

    func body(content: Content) -> some View {
        if isActive {
            content
                .overlay {
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0),
                                Color.white.opacity(0.42),
                                Color.white.opacity(0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .rotationEffect(.degrees(18))
                        .frame(width: 42, height: proxy.size.height * 2.4)
                        .offset(x: offset, y: -proxy.size.height * 0.7)
                    }
                    .allowsHitTesting(false)
                    .clipped()
                }
                .onAppear {
                    offset = -90
                    withAnimation(.linear(duration: 1.05).repeatForever(autoreverses: false)) {
                        offset = 140
                    }
                }
        } else {
            content
        }
    }
}

private struct SpeedTestPhaseBadge: View {
    var phase: NativeSpeedTestPhase

    var body: some View {
        Text(phase.title)
            .font(StarBarTypography.chip)
            .foregroundStyle(phase == .failed ? StarBarTheme.danger : StarBarTheme.secondaryText)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(StarBarTheme.elevated)
            .clipShape(Capsule())
    }
}

private struct SpeedTestAdvancedSection: View {
    @Binding var isExpanded: Bool
    var snapshot: StarlinkSnapshot
    var clientInternetState: NativeSpeedTestState
    var clientRouterState: NativeSpeedTestState
    var history: [NativeSpeedTestHistoryEntry]
    var startClientInternet: () -> Void
    var cancelClientInternet: () -> Void
    var startClientRouter: () -> Void
    var cancelClientRouter: () -> Void
    var deleteHistoryEntry: (NativeSpeedTestHistoryEntry) -> Void
    var clearHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text("Advanced")
                        .font(StarBarTypography.rowTitle)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(StarBarTheme.secondaryText)
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: 0) {
                    Divider().overlay(StarBarTheme.divider)
                    AdvancedSpeedTestRow(
                        title: "This Mac to internet",
                        detail: "Download endpoint",
                        state: clientInternetState,
                        start: startClientInternet,
                        cancel: cancelClientInternet
                    )
                    Divider().overlay(StarBarTheme.divider)
                    AdvancedSpeedTestRow(
                        title: "This Mac to router",
                        detail: "Local router endpoint",
                        state: clientRouterState,
                        start: startClientRouter,
                        cancel: cancelClientRouter
                    )
                    Divider().overlay(StarBarTheme.divider)
                    AdvancedTelemetryRow(
                        title: "Starlink telemetry",
                        detail: "Passive throughput",
                        value: speedPair(
                            download: snapshot.dishStatus?.downlinkMbps ?? snapshot.history?.currentDownloadMbps,
                            upload: snapshot.dishStatus?.uplinkMbps ?? snapshot.history?.currentUploadMbps
                        ),
                        systemImage: "antenna.radiowaves.left.and.right"
                    )
                    Divider().overlay(StarBarTheme.divider)
                    AdvancedTelemetryRow(
                        title: "Router client history",
                        detail: "Passive local throughput",
                        value: speedPair(
                            download: snapshot.routerClientHistory?.latestRxMbps,
                            upload: snapshot.routerClientHistory?.latestTxMbps
                        ),
                        systemImage: "wifi"
                    )
                    Divider().overlay(StarBarTheme.divider)
                    AdvancedTelemetryRow(
                        title: "Router speedtest",
                        detail: snapshot.routerSpeedtestStatus?.id.map { "ID \($0)" } ?? "No router status",
                        value: speedtestStatusValue(snapshot.routerSpeedtestStatus),
                        systemImage: "speedometer"
                    )
                    Divider().overlay(StarBarTheme.divider)
                    SpeedTestHistorySection(
                        history: history,
                        deleteEntry: deleteHistoryEntry,
                        clearHistory: clearHistory
                    )
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(StarBarTheme.border, lineWidth: 1)
        )
    }

    private func speedtestStatusValue(_ status: RouterSpeedtestStatus?) -> String {
        guard let status else {
            return "--"
        }
        if let download = status.downloadMbps, let upload = status.uploadMbps {
            return "\(formatCompactSpeed(download)) / \(formatCompactSpeed(upload))"
        }
        if let state = status.state, !state.isEmpty {
            return state.replacingOccurrences(of: "_", with: " ").capitalized
        }
        if status.id != nil {
            return "Idle"
        }
        return "--"
    }

    private func speedPair(download: Double?, upload: Double?) -> String {
        guard download != nil || upload != nil else {
            return "--"
        }
        return "\(formatCompactSpeed(download)) / \(formatCompactSpeed(upload))"
    }

    private func formatCompactSpeed(_ value: Double?) -> String {
        guard let value else {
            return "--"
        }
        return "\(formatNumber(value, digits: value >= 10 ? 0 : 1)) Mbps"
    }
}

private struct AdvancedSpeedTestRow: View {
    var title: String
    var detail: String
    var state: NativeSpeedTestState
    var start: () -> Void
    var cancel: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(StarBarTypography.rowTitle)
                        if state.isRunning {
                            HStack(spacing: 5) {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.55)
                                Text(state.phase.title)
                                    .font(StarBarTypography.chip)
                            }
                            .foregroundStyle(StarBarTheme.primaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(StarBarTheme.elevated)
                            .clipShape(Capsule())
                        }
                    }

                    Text(rowDetail)
                        .font(StarBarTypography.rowDetail)
                        .foregroundStyle(rowDetailTint)
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    TinyStat(title: "Down", value: formatSpeed(result?.downloadMbps))
                    TinyStat(title: "Up", value: formatSpeed(result?.uploadMbps))
                    TinyStat(title: "Ping", value: formatLatency(result?.latencyMs))
                }

                if state.isRunning {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                }
            }

            Spacer(minLength: 8)

            Button(action: state.isRunning ? cancel : start) {
                Image(systemName: state.isRunning ? "stop.fill" : "play.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(state.isRunning ? StarBarTheme.primaryText : Color.black)
                    .frame(width: 32, height: 32)
                    .background(state.isRunning ? StarBarTheme.elevated : Color.white)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help(state.isRunning ? "Stop watching" : "Start")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var result: NativeSpeedTestResult? {
        state.result
    }

    private var rowDetail: String {
        if let error = result?.error, state.phase == .failed {
            return error
        }
        if state.isRunning {
            return state.phase.title
        }
        if let completedAt = result?.completedAt {
            return "Last run \(completedAt.formatted(date: .omitted, time: .shortened))"
        }
        return detail
    }

    private var rowDetailTint: Color {
        state.phase == .failed ? StarBarTheme.danger : StarBarTheme.secondaryText
    }

    private var progress: Double {
        switch state.phase {
        case .starting: 0.18
        case .running: 0.68
        case .complete: 1
        default: 0
        }
    }

    private func formatSpeed(_ value: Double?) -> String {
        guard let value else {
            return "--"
        }
        return "\(formatNumber(value, digits: value >= 10 ? 0 : 1)) Mbps"
    }

    private func formatLatency(_ value: Double?) -> String {
        guard let value else {
            return "--"
        }
        return "\(formatNumber(value, digits: 0)) ms"
    }
}

private struct SpeedTestHistorySection: View {
    var history: [NativeSpeedTestHistoryEntry]
    var deleteEntry: (NativeSpeedTestHistoryEntry) -> Void
    var clearHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("History")
                        .font(StarBarTypography.rowTitle)
                    Text(history.isEmpty ? "No completed speed tests yet" : "\(history.count) recent runs")
                        .font(StarBarTypography.rowDetail)
                        .foregroundStyle(StarBarTheme.secondaryText)
                }

                Spacer()

                if history.isEmpty == false {
                    Button(action: clearHistory) {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(StarBarTheme.danger)
                            .frame(width: 30, height: 30)
                            .background(StarBarTheme.elevated)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Clear all")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            ForEach(history.prefix(8)) { entry in
                Divider().overlay(StarBarTheme.divider)
                SpeedTestHistoryRow(entry: entry, delete: { deleteEntry(entry) })
            }
        }
    }
}

private struct SpeedTestHistoryRow: View {
    var entry: NativeSpeedTestHistoryEntry
    var delete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Text(entry.result.serverLabel)
                        .font(StarBarTypography.rowTitle)
                    Text(timeText)
                        .font(StarBarTypography.chip)
                        .foregroundStyle(StarBarTheme.secondaryText)
                }

                HStack(spacing: 8) {
                    TinyStat(title: "Down", value: formatSpeed(entry.result.downloadMbps))
                    TinyStat(title: "Up", value: formatSpeed(entry.result.uploadMbps))
                    TinyStat(title: "Ping", value: formatLatency(entry.result.latencyMs))
                }
            }

            Spacer(minLength: 8)

            Button(action: delete) {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .frame(width: 30, height: 30)
                    .background(StarBarTheme.elevated)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Delete run")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var timeText: String {
        let date = entry.result.completedAt ?? entry.result.startedAt
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private func formatSpeed(_ value: Double?) -> String {
        guard let value else {
            return "--"
        }
        return "\(formatNumber(value, digits: value >= 10 ? 0 : 1)) Mbps"
    }

    private func formatLatency(_ value: Double?) -> String {
        guard let value else {
            return "--"
        }
        return "\(formatNumber(value, digits: 0)) ms"
    }
}

private struct AdvancedTelemetryRow: View {
    var title: String
    var detail: String
    var value: String
    var systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(StarBarTheme.secondaryText)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(StarBarTypography.rowTitle)
                Text(detail)
                    .font(StarBarTypography.rowDetail)
                    .foregroundStyle(StarBarTheme.secondaryText)
            }

            Spacer()

            Text(value)
                .font(StarBarTypography.rowTitle)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.62)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

struct SupportScreen: View {
    var snapshot: StarlinkSnapshot
    var navigate: (StarBarScreen) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            InlineWarning(text: "StarBar support is local-first: it uses the telemetry it can reach from this Mac and points you to the most relevant diagnostic screen.")

            SupportActionRow(
                title: "Obstructions causing outages",
                detail: "Open the sky map and obstruction-linked events.",
                systemImage: "circle.dotted"
            ) {
                navigate(.obstructions)
            }

            SupportActionRow(
                title: "Router reachable, internet unstable",
                detail: "Check ping drops, latency, and recent event causes.",
                systemImage: "exclamationmark.triangle"
            ) {
                navigate(.events)
            }

            SupportActionRow(
                title: "Weak Mac WiFi link",
                detail: "Inspect this Mac's band, signal, SNR, and rates.",
                systemImage: "wifi"
            ) {
                navigate(.network)
            }

            SummaryRow(
                title: "Latest status",
                value: snapshot.statusTitle,
                detail: snapshot.primaryIssue
            )
        }
    }
}

private struct SupportActionRow: View {
    var title: String
    var detail: String
    var systemImage: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(StarBarTypography.rowTitle)
                    Text(detail)
                        .font(StarBarTypography.rowDetail)
                        .foregroundStyle(StarBarTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(StarBarTheme.muted)
            }
            .padding(12)
            .background(StarBarTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct DiagnosticSettingsScreen: View {
    var snapshot: StarlinkSnapshot
    @ObservedObject var licenseController: StarBarLicenseController
    var openLicenseKeyWindow: () -> Void
    var openSystemSettings: () -> Void
    var quit: () -> Void

    @State private var tab: SettingsTab = .router

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SubscriptionSettingsPanel(
                licenseController: licenseController,
                openLicenseKeyWindow: openLicenseKeyWindow
            )

            Picker("Settings", selection: $tab) {
                ForEach(SettingsTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            switch tab {
            case .router:
                RouterSettingsTab(snapshot: snapshot)
            case .starlink:
                StarlinkSettingsTab(snapshot: snapshot)
            case .app:
                AppSettingsTab(
                    licenseController: licenseController,
                    openSystemSettings: openSystemSettings,
                    quit: quit
                )
            }
        }
    }
}

private struct SubscriptionSettingsPanel: View {
    @ObservedObject var licenseController: StarBarLicenseController
    var openLicenseKeyWindow: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var isOpeningManage = false
    @State private var manageMessage: String?

    var body: some View {
        let snapshot = licenseController.snapshot

        SectionBlock(title: "Subscription") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 11) {
                    ZStack {
                        Circle()
                            .fill(statusTint(for: snapshot).opacity(0.18))
                            .frame(width: 32, height: 32)
                        Image(systemName: statusIcon(for: snapshot))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(statusTint(for: snapshot))
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(statusText(for: snapshot))
                            .font(StarBarTypography.rowTitle)
                            .lineLimit(1)
                        Text(detailText(for: snapshot))
                            .font(StarBarTypography.rowDetail)
                            .foregroundStyle(StarBarTheme.secondaryText)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        if canManage(snapshot) {
                            Task {
                                await openManage()
                            }
                        } else {
                            openLicenseKeyWindow()
                        }
                    } label: {
                        Label(actionTitle(for: snapshot), systemImage: canManage(snapshot) ? "arrow.up.right.square" : "key.fill")
                            .font(StarBarTypography.chip)
                            .lineLimit(1)
                    }
                    .buttonStyle(SubscriptionActionButtonStyle(isProminent: canManage(snapshot) == false))
                    .disabled(isOpeningManage)
                    .starBarPointingHandCursor()
                }

                HStack(spacing: 0) {
                    SubscriptionValue(title: "Pricing", value: pricingText(for: snapshot))

                    Rectangle()
                        .fill(StarBarTheme.divider)
                        .frame(width: 1, height: 34)
                        .padding(.horizontal, 12)

                    SubscriptionValue(title: renewalTitle(for: snapshot), value: renewalText(for: snapshot))
                }

                if let manageMessage {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(StarBarTheme.warning)
                        Text(manageMessage)
                            .font(StarBarTypography.rowDetail)
                            .foregroundStyle(StarBarTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(12)
            .background(StarBarTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(StarBarTheme.border, lineWidth: 1)
            )
        }
        .task {
            await licenseController.validateStoredLicenseIfDue(force: true)
        }
    }

    private func canManage(_ snapshot: StarBarLicenseSnapshot) -> Bool {
        if let subscription = snapshot.subscription {
            return subscription.manageAvailable
        }

        return snapshot.isActive
    }

    private func openManage() async {
        isOpeningManage = true
        manageMessage = nil

        let result = await licenseController.createManageSubscriptionURL()
        isOpeningManage = false

        if let url = result.url {
            openURL(url)
        } else {
            manageMessage = result.message
        }
    }

    private func actionTitle(for snapshot: StarBarLicenseSnapshot) -> String {
        if isOpeningManage {
            return "Opening..."
        }

        if StarBarAppSettings.isRealAccessUnlockedForTesting {
            return "License"
        }

        return canManage(snapshot) ? "Manage" : "Unlock"
    }

    private func statusText(for snapshot: StarBarLicenseSnapshot) -> String {
        if snapshot.isChecking {
            return "Checking subscription"
        }

        if StarBarAppSettings.isRealAccessUnlockedForTesting {
            return "Debug Unlocked"
        }

        if let subscription = snapshot.subscription {
            switch subscription.status {
            case "active":
                return "Active"
            case "scheduledCancellation":
                return "Cancellation scheduled"
            case "expired":
                return "Expired"
            case "available":
                return "Available"
            case "lifetime":
                return "Lifetime"
            case "revoked":
                return "Revoked"
            case "refunded":
                return "Refunded"
            default:
                return snapshot.isActive ? "Active" : "Unknown"
            }
        }

        if snapshot.isActive {
            return "Active"
        }

        return snapshot.licenseKey == nil ? "Demo Mode" : "Inactive"
    }

    private func detailText(for snapshot: StarBarLicenseSnapshot) -> String {
        if StarBarAppSettings.isRealAccessUnlockedForTesting {
            return "Live telemetry is unlocked for this debug build."
        }

        if let subscription = snapshot.subscription {
            if subscription.status == "scheduledCancellation" {
                return "Access until \(accessDateText(for: subscription) ?? "the end of your billing period")."
            }

            if subscription.status == "expired" {
                return "Your StarBar access has expired."
            }

            return subscription.planName
        }

        if snapshot.isActive {
            return "Subscription details are loading."
        }

        return "Unlock StarBar to use live Starlink telemetry."
    }

    private func pricingText(for snapshot: StarBarLicenseSnapshot) -> String {
        if StarBarAppSettings.isRealAccessUnlockedForTesting {
            return "Debug"
        }

        if let subscription = snapshot.subscription {
            if subscription.pricing.localizedCaseInsensitiveContains("/year") ||
                subscription.pricing.localizedCaseInsensitiveContains("per year") {
                return "Yearly"
            }

            if subscription.pricing.localizedCaseInsensitiveContains("/month") ||
                subscription.pricing.localizedCaseInsensitiveContains("per month") {
                return "Monthly"
            }

            if subscription.isLifetime {
                return "Lifetime"
            }

            return subscription.pricing
        }

        return snapshot.isActive ? "Unknown" : "--"
    }

    private func renewalTitle(for snapshot: StarBarLicenseSnapshot) -> String {
        if StarBarAppSettings.isRealAccessUnlockedForTesting {
            return "Access"
        }

        guard let subscription = snapshot.subscription else {
            return "Renewal"
        }

        if subscription.status == "scheduledCancellation" {
            return "Access until"
        }

        if subscription.status == "expired" {
            return "Access"
        }

        return "Renewal"
    }

    private func renewalText(for snapshot: StarBarLicenseSnapshot) -> String {
        if StarBarAppSettings.isRealAccessUnlockedForTesting {
            return "Enabled"
        }

        guard let subscription = snapshot.subscription else {
            return snapshot.isActive ? "Not available" : "--"
        }

        if subscription.status == "expired" {
            return "Expired"
        }

        if subscription.isLifetime {
            return "Lifetime"
        }

        guard let dateText = accessDateText(for: subscription) else {
            return "Not available"
        }

        return dateText
    }

    private func statusIcon(for snapshot: StarBarLicenseSnapshot) -> String {
        if snapshot.isChecking {
            return "arrow.clockwise"
        }

        if StarBarAppSettings.isRealAccessUnlockedForTesting {
            return "checkmark"
        }

        if let subscription = snapshot.subscription {
            switch subscription.status {
            case "scheduledCancellation":
                return "clock.fill"
            case "expired":
                return "xmark"
            case "lifetime":
                return "infinity"
            default:
                break
            }
        }

        if snapshot.isActive {
            return "checkmark"
        }

        return snapshot.licenseKey == nil ? "key.fill" : "exclamationmark"
    }

    private func statusTint(for snapshot: StarBarLicenseSnapshot) -> Color {
        if snapshot.isChecking {
            return StarBarTheme.accent
        }

        if StarBarAppSettings.isRealAccessUnlockedForTesting {
            return StarBarTheme.success
        }

        if let subscription = snapshot.subscription {
            if subscription.status == "scheduledCancellation" {
                return StarBarTheme.warning
            }

            if subscription.status == "expired" {
                return StarBarTheme.warning
            }
        }

        if snapshot.isActive {
            return StarBarTheme.success
        }

        return snapshot.licenseKey == nil ? StarBarTheme.accent : StarBarTheme.warning
    }

    private func accessDateText(for subscription: StarBarSubscriptionInfo) -> String? {
        guard let nextRenewalAt = subscription.nextRenewalAt,
              let date = Self.date(from: nextRenewalAt) else {
            return nil
        }

        return Self.renewalFormatter.string(from: date)
    }

    private static func date(from string: String) -> Date? {
        if let date = iso8601FormatterWithFractionalSeconds.date(from: string) {
            return date
        }

        return iso8601Formatter.date(from: string)
    }

    private static let renewalFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    private static let iso8601FormatterWithFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let iso8601Formatter = ISO8601DateFormatter()
}

private struct SubscriptionValue: View {
    var title: String
    var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(StarBarTypography.tinyLabel)
                .foregroundStyle(StarBarTheme.muted)
            Text(value)
                .font(StarBarTypography.tinyValue)
                .foregroundStyle(StarBarTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SubscriptionActionButtonStyle: ButtonStyle {
    var isProminent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isProminent ? Color.black : StarBarTheme.primaryText)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(
                isProminent ? StarBarTheme.accent : StarBarTheme.elevated,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(StarBarTheme.border, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private enum SettingsTab: String, CaseIterable, Identifiable {
    case router
    case starlink
    case app

    var id: String { rawValue }

    var title: String {
        switch self {
        case .router: "Router"
        case .starlink: "Starlink"
        case .app: "App"
        }
    }
}

private struct RouterSettingsTab: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionBlock(title: "Networks") {
                SummaryRow(title: snapshot.routerConfig?.ssids.first ?? "Network", value: lockedNetworkValue, detail: snapshot.routerConfig?.ipv4 ?? "No config")
                SummaryRow(title: "Add network", value: "Locked", detail: "Configure in Starlink app")
            }

            SectionBlock(title: "Router") {
                SummaryRow(title: "Reboot router", value: "Read-only", detail: "Destructive actions stay disabled in StarBar")
                SummaryRow(title: "Clients", value: "\(snapshot.routerStatus?.clientCount ?? snapshot.routerClients.count)", detail: "\(snapshot.routerStatus?.activeLeaseCount ?? 0) active leases")
                SummaryRow(title: "Online", value: snapshot.routerGuestInfo?.isOnline == true ? "Yes" : "--", detail: snapshot.routerGuestInfo?.isGuest == true ? "Guest network" : "Primary network")
            }

            SectionBlock(title: "Advanced") {
                SummaryRow(title: "Custom DNS", value: "--", detail: "Read-only")
                SummaryRow(title: "Bypass mode", value: "--", detail: "Read-only")
                SummaryRow(title: "Factory reset", value: "Disabled", detail: "Use the Starlink app for reset actions")
                SummaryRow(title: "Radio", value: hottestRadio(snapshot.routerRadioStats), detail: "hottest band")
                SummaryRow(title: "Interfaces", value: "\(snapshot.routerNetworkInterfaces.filter { $0.up }.count)/\(snapshot.routerNetworkInterfaces.count)", detail: "up / total")
            }
        }
    }

    private var lockedNetworkValue: String {
        let bands = snapshot.routerConfig?.bands.map(formatBand).joined(separator: ", ") ?? "--"
        return bands.isEmpty ? "--" : bands
    }

    private func formatBand(_ band: String) -> String {
        switch band {
        case "RF_2GHZ": "2.4 GHz"
        case "RF_5GHZ": "5 GHz"
        default: band
        }
    }

    private func hottestRadio(_ radios: [RouterRadioStats]) -> String {
        guard let hottest = radios.compactMap(\.thermalTempC).max() else {
            return "--"
        }
        return "\(formatNumber(hottest, digits: 0)) C"
    }
}

private struct StarlinkSettingsTab: View {
    var snapshot: StarlinkSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionBlock(title: "Starlink") {
                SummaryRow(title: "Hardware", value: snapshot.dishDeviceInfo?.hardwareVersion ?? snapshot.dishStatus?.hardwareVersion ?? "--", detail: snapshot.dishDeviceInfo?.countryCode ?? "Dish")
                SummaryRow(title: "Software", value: snapshot.dishDeviceInfo?.softwareVersion ?? snapshot.dishStatus?.softwareVersion ?? "--", detail: snapshot.dishDeviceInfo?.buildID ?? "Read-only")
                SummaryRow(title: "Status", value: snapshot.statusTitle, detail: snapshot.primaryIssue)
                SummaryRow(title: "Disablement", value: snapshot.dishStatus?.disablementCode ?? "--", detail: snapshot.dishStatus?.alerts.joined(separator: ", ") ?? "No alerts")
            }

            SectionBlock(title: "Controls") {
                SummaryRow(title: "Snow melt", value: "--", detail: "Local setting not exposed yet")
                SummaryRow(title: "Sleep schedule", value: "--", detail: "Local setting not exposed yet")
                SummaryRow(title: "Software updates", value: "Read-only", detail: "Updates remain managed by Starlink")
                SummaryRow(title: "Reset obstruction map", value: "Disabled", detail: "Use the Starlink app for reset actions")
                SummaryRow(title: "Reboot Starlink", value: "Disabled", detail: "Use the Starlink app for reboot actions")
                SummaryRow(title: "Factory reset", value: "Disabled", detail: "Use the Starlink app for reset actions")
            }
        }
    }
}

private struct AppSettingsTab: View {
    @ObservedObject var licenseController: StarBarLicenseController
    var openSystemSettings: () -> Void
    var quit: () -> Void

    @State private var isConfirmingUnlink = false

    var body: some View {
        SectionBlock(title: "App") {
            MenuBarDisplayRows()
            Button(openSettingsTitle, action: openSystemSettings)
            Button("Unlink License", role: .destructive) {
                isConfirmingUnlink = true
            }
            .disabled(licenseController.snapshot.licenseKey == nil)
            #if os(macOS)
            Button("Quit StarBar", role: .destructive, action: quit)
            #endif
        }
        .confirmationDialog(
            "Unlink License?",
            isPresented: $isConfirmingUnlink,
            titleVisibility: .visible
        ) {
            Button("Unlink License", role: .destructive) {
                licenseController.unlinkLicense()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the saved license from this device and returns StarBar to demo mode.")
        }
    }

    private var openSettingsTitle: String {
        #if os(macOS)
        "Open macOS Settings"
        #else
        "Open iOS Settings"
        #endif
    }
}

struct MetricCard: View {
    var title: String
    var value: String
    var subtitle: String
    var systemImage: String
    var tint: Color
    var values: [Double]?
    var showsChevron: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title)
                    .font(StarBarTypography.cardTitle)
                    .foregroundStyle(StarBarTheme.primaryText)
                Spacer(minLength: 0)
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(StarBarTheme.muted)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 14) {
                MetricValueText(value: value)
                    .layoutPriority(1)

                SparklineView(values: values ?? [], tint: .white, lineWidth: 1.3)
                    .frame(height: 32)
                    .frame(maxWidth: .infinity)
                    .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] }
            }

            Text(subtitle)
                .font(StarBarTypography.metricCaption)
                .foregroundStyle(StarBarTheme.muted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(StarBarTheme.surface)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct MetricValueText: View {
    var value: String

    var body: some View {
        let parts = splitMetricValue(value)

        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(parts.primary)
                .font(StarBarTypography.metricValue)
                .monospacedDigit()

            if let suffix = parts.suffix {
                Text(suffix)
                    .font(StarBarTypography.metricUnit)
                    .monospacedDigit()
                    .foregroundStyle(StarBarTheme.secondaryText)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.68)
    }

    private func splitMetricValue(_ value: String) -> (primary: String, suffix: String?) {
        guard value != "--" else {
            return (value, nil)
        }

        if value.hasSuffix("%") {
            return (String(value.dropLast()), "%")
        }

        if value.contains(" / ") {
            return (value, nil)
        }

        let parts = value.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0].rangeOfCharacter(from: .decimalDigits) != nil else {
            return (value, nil)
        }

        return (parts[0], parts[1])
    }
}

private struct DetailHero: View {
    var title: String
    var subtitle: String
    var value: String
    var secondaryValue: String?
    var secondaryLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(StarBarTypography.cardTitle)
                .foregroundStyle(StarBarTheme.primaryText)
            Text(subtitle)
                .font(StarBarTypography.metricCaption)
                .foregroundStyle(StarBarTheme.secondaryText)

            HStack(alignment: .firstTextBaseline, spacing: 18) {
                MetricValueText(value: value)
                if let secondaryValue {
                    Divider()
                        .frame(height: 46)
                        .overlay(StarBarTheme.divider)
                    VStack(alignment: .leading, spacing: 2) {
                        MetricValueText(value: secondaryValue)
                        Text(secondaryLabel)
                            .font(StarBarTypography.metricCaption)
                            .foregroundStyle(StarBarTheme.secondaryText)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct DetailChartCard: View {
    var title: String
    var subtitle: String
    var values: [Double]
    var tint: Color
    var valueFormatter: (Double) -> String = { formatNumber($0, digits: 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(StarBarTypography.rowTitle)
                    Text(subtitle)
                        .font(StarBarTypography.metricCaption)
                        .foregroundStyle(StarBarTheme.secondaryText)
                }
                Spacer()
            }
            SparklineView(
                values: values,
                tint: .white,
                scrubTint: tint,
                lineWidth: 1.3,
                showsBaseline: true,
                fillsArea: true,
                showsScrubValue: true,
                scrubValueFormatter: valueFormatter
            )
                .frame(height: 78)
            HStack {
                Text(values.first.map(valueFormatter) ?? "--")
                Spacer()
                Text(values.last.map(valueFormatter) ?? "--")
            }
            .font(StarBarTypography.tinyLabel)
            .foregroundStyle(StarBarTheme.muted)
        }
        .padding(14)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct ExplainerCard: View {
    var title: String
    var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(StarBarTypography.rowTitle)
            Text(text)
                .font(StarBarTypography.rowDetail)
                .foregroundStyle(StarBarTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct EventFilterMenu: View {
    @Binding var showShortEvents: Bool
    @Binding var enabledSources: Set<StarlinkEventSourceGroup>

    var body: some View {
        Menu {
            Toggle("Show short events", isOn: $showShortEvents)
            Divider()
            ForEach(StarlinkEventSourceGroup.allCases) { source in
                Toggle(source.title, isOn: binding(for: source))
            }
        } label: {
            ZStack {
                Circle()
                    .stroke(StarBarTheme.border, lineWidth: 1)
                    .frame(width: 32, height: 32)
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(StarBarTheme.primaryText)
            }
        }
        .starBarMenuChrome()
        .frame(width: 36, height: 36)
    }

    private func binding(for source: StarlinkEventSourceGroup) -> Binding<Bool> {
        Binding(
            get: { enabledSources.contains(source) },
            set: { isEnabled in
                if isEnabled {
                    enabledSources.insert(source)
                } else if enabledSources.count > 1 {
                    enabledSources.remove(source)
                }
            }
        )
    }
}

private struct StarBarMenuChromeModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(macOS)
        content
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        #else
        content
        #endif
    }
}

extension View {
    func starBarMenuChrome() -> some View {
        modifier(StarBarMenuChromeModifier())
    }

    @ViewBuilder
    func starBarPointingHandCursor() -> some View {
        #if os(macOS)
        pointingHandCursor()
        #else
        self
        #endif
    }
}

private struct EventDetailCard: View {
    var event: StarlinkEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(event.title)
                        .font(StarBarTypography.heroTitle)
                    Text(event.startedAt?.formatted(date: .omitted, time: .standard) ?? "Time unavailable")
                        .font(StarBarTypography.rowDetail)
                        .foregroundStyle(StarBarTheme.secondaryText)
                }
                Spacer()
                Text("\(formatNumber(event.durationSeconds, digits: event.durationSeconds < 10 ? 2 : 0))s")
                    .font(StarBarTypography.rowTitle)
                    .monospacedDigit()
            }

            Text(event.explanation)
                .font(StarBarTypography.body)
                .foregroundStyle(StarBarTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            SummaryRow(
                title: "Source",
                value: event.sourceGroup.title,
                detail: event.sourceGroup.detail
            )
        }
        .padding(14)
        .background(StarBarTheme.elevated)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(StarBarTheme.danger.opacity(0.34), lineWidth: 1)
        )
    }
}

struct EventRow: View {
    var event: StarlinkEvent
    var isSelected = false

    var body: some View {
        HStack(spacing: 12) {
            Text(event.startedAt?.formatted(date: .omitted, time: .shortened) ?? "--")
                .font(StarBarTypography.eventTime)
                .monospacedDigit()
                .foregroundStyle(StarBarTheme.secondaryText)
                .frame(width: 58, alignment: .leading)

            Text(event.title)
                .font(StarBarTypography.eventTitle)
                .lineLimit(1)

            Spacer()

            Text("\(formatNumber(event.durationSeconds, digits: 0))s")
                .font(StarBarTypography.eventBadge)
                .monospacedDigit()
                .foregroundStyle(event.severityRank >= 2 ? StarBarTheme.danger : StarBarTheme.warning)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background((event.severityRank >= 2 ? StarBarTheme.danger : StarBarTheme.warning).opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .background(isSelected ? StarBarTheme.elevated : StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isSelected ? StarBarTheme.danger.opacity(0.5) : Color.clear, lineWidth: 1)
        )
    }
}

struct DeviceRow: View {
    var client: RouterClient
    var isCurrentMac: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: client.interface == "ETH" ? "cable.connector" : "wifi")
                    .foregroundStyle(isCurrentMac ? StarBarTheme.accent : StarBarTheme.secondaryText)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isCurrentMac ? "\(client.name) (This Mac)" : client.name)
                        .font(StarBarTypography.rowTitle)
                    Text([client.ipAddress, client.interfaceLabel].compactMap { $0 }.joined(separator: "  "))
                        .font(StarBarTypography.rowDetail)
                        .monospacedDigit()
                        .foregroundStyle(StarBarTheme.secondaryText)
                }
                Spacer()
                if client.active {
                    Circle()
                        .fill(StarBarTheme.success)
                        .frame(width: 8, height: 8)
                }
            }

            HStack(spacing: 12) {
                TinyStat(title: "Signal", value: client.signalStrengthDbm.map { "\(formatNumber($0, digits: 0)) dBm" } ?? "--")
                TinyStat(title: "SNR", value: client.snrDb.map { "\(formatNumber($0, digits: 0)) dB" } ?? "--")
                TinyStat(title: "Rx", value: client.rxRateMbps.map { formatNumber($0, digits: 0) } ?? "--")
                TinyStat(title: "Tx", value: client.txRateMbps.map { formatNumber($0, digits: 0) } ?? "--")
            }
        }
        .padding(12)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct RadioStatsRow: View {
    var radio: RouterRadioStats

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .foregroundStyle(StarBarTheme.accent)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(radio.bandLabel)
                        .font(StarBarTypography.rowTitle)
                    Text("Rx \(formatBytes(radio.rxBytes))  Tx \(formatBytes(radio.txBytes))")
                        .font(StarBarTypography.rowDetail)
                        .monospacedDigit()
                        .foregroundStyle(StarBarTheme.secondaryText)
                }
                Spacer()
                Text(radio.averageRssi.map { "\(formatNumber($0, digits: 0)) dBm" } ?? "--")
                    .font(StarBarTypography.rowTitle)
                    .monospacedDigit()
            }

            HStack(spacing: 12) {
                TinyStat(title: "Temp", value: radio.thermalTempC.map { "\(formatNumber($0, digits: 0)) C" } ?? "--")
                TinyStat(title: "Duty", value: radio.thermalDutyCycle.map { "\(formatNumber($0, digits: 0))%" } ?? "--")
                TinyStat(title: "Frames", value: radio.frameErrors.map { formatCompactCount($0) } ?? "--")
                TinyStat(title: "Packets", value: radio.rxPackets.map { formatCompactCount($0) } ?? "--")
            }
        }
        .padding(10)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct NetworkInterfaceRow: View {
    var networkInterface: RouterNetworkInterface

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: iconName)
                .foregroundStyle(networkInterface.up ? StarBarTheme.success : StarBarTheme.muted)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(networkInterface.name)
                    .font(StarBarTypography.rowTitle)
                Text(detail)
                    .font(StarBarTypography.rowDetail)
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .lineLimit(1)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text(networkInterface.up ? "Up" : "Down")
                    .font(StarBarTypography.rowTitle)
                Text(traffic)
                    .font(StarBarTypography.rowDetail)
                    .monospacedDigit()
                    .foregroundStyle(StarBarTheme.secondaryText)
            }
        }
        .padding(10)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var iconName: String {
        switch networkInterface.kindLabel {
        case "Wi-Fi": "wifi"
        case "Ethernet": "cable.connector"
        case "Bridge": "point.3.connected.trianglepath.dotted"
        default: "network"
        }
    }

    private var detail: String {
        if let ipv4 = networkInterface.ipv4Addresses.first {
            return "\(networkInterface.kindLabel)  \(ipv4)"
        }
        if let channel = networkInterface.wifiChannel {
            return "\(networkInterface.kindLabel)  channel \(channel)"
        }
        if let speed = networkInterface.speedMbps {
            return "\(networkInterface.kindLabel)  \(formatNumber(speed, digits: 0)) Mbps"
        }
        if !networkInterface.bridgeMembers.isEmpty {
            return "\(networkInterface.kindLabel)  \(networkInterface.bridgeMembers.count) members"
        }
        return networkInterface.kindLabel
    }

    private var traffic: String {
        "\(formatBytes(networkInterface.rxBytes)) / \(formatBytes(networkInterface.txBytes))"
    }
}

struct SummaryRow: View {
    var title: String
    var value: String
    var detail: String

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(StarBarTypography.rowTitle)
                Text(detail)
                    .font(StarBarTypography.rowDetail)
                    .foregroundStyle(StarBarTheme.secondaryText)
            }
            Spacer()
            Text(value)
                .font(StarBarTypography.rowTitle)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .padding(12)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct SummaryTile: View {
    var title: String
    var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(StarBarTypography.tinyLabel)
                .foregroundStyle(StarBarTheme.secondaryText)
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .default))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct TinyStat: View {
    var title: String
    var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(StarBarTypography.tinyLabel)
                .foregroundStyle(StarBarTheme.muted)
            Text(value)
                .font(StarBarTypography.tinyValue)
                .monospacedDigit()
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HealthPill: View {
    var health: StarBarHealth
    var title: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(StarBarTypography.chip)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(color.opacity(0.16))
        .clipShape(Capsule())
    }

    private var color: Color {
        switch health {
        case .healthy: StarBarTheme.success
        case .degraded: StarBarTheme.warning
        case .offline: StarBarTheme.danger
        case .unavailable: StarBarTheme.muted
        }
    }
}

struct HealthChip: View {
    var title: String
    var isOnline: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isOnline ? StarBarTheme.success : StarBarTheme.danger)
                .frame(width: 7, height: 7)
            Text(title)
                .font(StarBarTypography.chip)
                .monospacedDigit()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(StarBarTheme.surface)
        .clipShape(Capsule())
    }
}

struct InlineWarning: View {
    var text: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "info.circle")
                .foregroundStyle(StarBarTheme.warning)
            Text(text)
                .font(StarBarTypography.rowDetail)
                .foregroundStyle(StarBarTheme.secondaryText)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(StarBarTheme.warning.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(StarBarTheme.warning.opacity(0.3), lineWidth: 1)
        )
    }
}

struct ErrorSummary: View {
    var errors: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Partial telemetry", systemImage: "exclamationmark.triangle")
                .font(StarBarTypography.sectionLabel)
                .foregroundStyle(StarBarTheme.warning)
            ForEach(errors.prefix(3), id: \.self) { error in
                Text(error)
                    .font(StarBarTypography.tinyValue)
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .lineLimit(3)
            }
        }
        .padding(10)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct EmptyState: View {
    var text: String

    var body: some View {
        Text(text)
            .font(StarBarTypography.body)
            .foregroundStyle(StarBarTheme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(StarBarTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct SectionBlock<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(StarBarTypography.sectionLabel)
                .tracking(0.6)
                .foregroundStyle(StarBarTheme.muted)
            VStack(spacing: 8) {
                content
            }
        }
    }
}

func eventBars(_ events: [StarlinkEvent]) -> [Double] {
    guard !events.isEmpty else {
        return []
    }
    return events.prefix(40).map { max(0.2, min(12, $0.durationSeconds)) }
}

func percentile(_ values: [Double], _ percentile: Double) -> Double? {
    guard !values.isEmpty else {
        return nil
    }
    let sorted = values.sorted()
    let clamped = max(0, min(1, percentile))
    let index = Int((Double(sorted.count - 1) * clamped).rounded())
    return sorted[index]
}

func latencyDistribution(_ values: [Double], binCount: Int = 18) -> [Double] {
    guard let minimum = values.min(), let maximum = values.max(), maximum > minimum else {
        return values.isEmpty ? [] : [Double(values.count)]
    }
    var bins = Array(repeating: 0.0, count: binCount)
    for value in values {
        let ratio = (value - minimum) / (maximum - minimum)
        let index = min(max(Int((ratio * Double(binCount - 1)).rounded()), 0), binCount - 1)
        bins[index] += 1
    }
    return bins
}

func formatLatencyDistributionBin(index: Int, count: Double, samples: [Double], binCount: Int = 18) -> String {
    let sampleCount = Int(count.rounded())
    let sampleLabel = sampleCount == 1 ? "sample" : "samples"

    guard let minimum = samples.min(), let maximum = samples.max(), maximum > minimum, binCount > 1 else {
        return "\(sampleCount) \(sampleLabel)"
    }

    let lastIndex = binCount - 1
    let clampedIndex = min(max(index, 0), lastIndex)
    let step = (maximum - minimum) / Double(lastIndex)
    let center = minimum + Double(clampedIndex) * step
    let lower = clampedIndex == 0 ? minimum : center - step / 2
    let upper = clampedIndex == lastIndex ? maximum : center + step / 2

    return "\(formatNumber(lower, digits: 0))-\(formatNumber(upper, digits: 0)) ms, \(sampleCount) \(sampleLabel)"
}

func formatNumber(_ value: Double, digits: Int) -> String {
    String(format: "%.\(digits)f", value)
}

func formatBytes(_ bytes: Double?) -> String {
    guard let bytes else {
        return "--"
    }
    let units = ["B", "KB", "MB", "GB", "TB"]
    var value = max(0, bytes)
    var unitIndex = 0
    while value >= 1024, unitIndex < units.count - 1 {
        value /= 1024
        unitIndex += 1
    }
    let digits = value >= 10 || unitIndex == 0 ? 0 : 1
    return "\(formatNumber(value, digits: digits)) \(units[unitIndex])"
}

func formatCompactCount(_ value: Double) -> String {
    if value >= 1_000_000 {
        return "\(formatNumber(value / 1_000_000, digits: 1))M"
    }
    if value >= 1_000 {
        return "\(formatNumber(value / 1_000, digits: 1))K"
    }
    return formatNumber(value, digits: 0)
}

#Preview {
    StarBarRootView(store: StarBarStore(), openSystemSettings: {}, quit: {})
}
