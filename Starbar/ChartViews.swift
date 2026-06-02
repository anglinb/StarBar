import SwiftUI

struct SparklineView: View {
    var values: [Double]
    var tint: Color = .white
    var scrubTint: Color?
    var lineWidth: CGFloat = 1.4
    var showsBaseline = false
    var fillsArea = false
    var showsScrubValue = false
    var scrubValueFormatter: (Double) -> String = { value in
        "\(Int(value.rounded()))"
    }

    @State private var scrubLocation: CGPoint?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if showsBaseline {
                    Rectangle()
                        .fill(StarbarTheme.border.opacity(0.5))
                        .frame(height: 1)
                }

                if values.isEmpty {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(StarbarTheme.muted.opacity(0.15))
                        .frame(height: 2)
                } else {
                    if fillsArea {
                        SparklineAreaShape(values: values)
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.22), tint.opacity(0.02)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    }

                    SparklineShape(values: values)
                        .stroke(
                            tint,
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .square, lineJoin: .miter)
                        )

                    if let scrubSample = scrubSample(in: proxy.size) {
                        SparklineScrubOverlay(
                            sample: scrubSample,
                            label: scrubValueFormatter(scrubSample.value),
                            tint: scrubTint ?? tint,
                            size: proxy.size
                        )
                    }
                }
            }
            .contentShape(Rectangle())
            .modifier(
                SparklineScrubInteraction(
                    isEnabled: showsScrubValue && !values.isEmpty,
                    size: proxy.size,
                    scrubLocation: $scrubLocation
                )
            )
        }
        .accessibilityHidden(true)
    }

    private func scrubSample(in size: CGSize) -> SparklineScrubSample? {
        guard showsScrubValue,
              let scrubLocation,
              let index = SparklineGeometry.nearestIndex(forX: scrubLocation.x, values: values, width: size.width) else {
            return nil
        }

        let points = SparklineGeometry.points(for: values, in: CGRect(origin: .zero, size: size))
        guard points.indices.contains(index), values.indices.contains(index) else {
            return nil
        }

        return SparklineScrubSample(
            value: values[index],
            point: points[index]
        )
    }
}

private struct SparklineScrubInteraction: ViewModifier {
    var isEnabled: Bool
    var size: CGSize
    @Binding var scrubLocation: CGPoint?

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        scrubLocation = clamped(location)
                    case .ended:
                        scrubLocation = nil
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            scrubLocation = clamped(value.location)
                        }
                        .onEnded { value in
                            scrubLocation = clamped(value.location)
                        }
                )
        } else {
            content
        }
    }

    private func clamped(_ location: CGPoint) -> CGPoint {
        CGPoint(
            x: location.x.clamped(to: 0...max(size.width, 0)),
            y: location.y.clamped(to: 0...max(size.height, 0))
        )
    }
}

struct CompactBarChartView: View {
    var values: [Double]
    var positiveTint: Color = StarbarTheme.accent
    var negativeTint: Color = StarbarTheme.warning
    var scrubTint: Color?
    var showsScrubValue = false
    var scrubValueFormatter: (Int, Double) -> String = { _, value in
        "\(Int(value.rounded()))"
    }

    @State private var scrubLocation: CGPoint?

    var body: some View {
        GeometryReader { proxy in
            let maximum = max(values.map { abs($0) }.max() ?? 1, 0.0001)
            let barWidth = max((proxy.size.width - CGFloat(max(values.count - 1, 0)) * 2) / CGFloat(max(values.count, 1)), 2)

            ZStack {
                HStack(alignment: .center, spacing: 2) {
                    ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                        Capsule()
                            .fill(value >= 0 ? positiveTint.opacity(0.78) : negativeTint.opacity(0.78))
                            .frame(
                                width: barWidth,
                                height: max(3, proxy.size.height * CGFloat(abs(value) / maximum))
                            )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

                if let scrubSample = scrubSample(in: proxy.size, barWidth: barWidth, maximum: maximum) {
                    SparklineScrubOverlay(
                        sample: SparklineScrubSample(
                            value: scrubSample.value,
                            point: scrubSample.point
                        ),
                        label: scrubValueFormatter(scrubSample.index, scrubSample.value),
                        tint: scrubTint ?? positiveTint,
                        size: proxy.size
                    )
                }
            }
            .contentShape(Rectangle())
            .modifier(
                SparklineScrubInteraction(
                    isEnabled: showsScrubValue && !values.isEmpty,
                    size: proxy.size,
                    scrubLocation: $scrubLocation
                )
            )
        }
        .frame(minHeight: 36)
        .accessibilityHidden(true)
    }

    private func scrubSample(in size: CGSize, barWidth: CGFloat, maximum: Double) -> CompactBarScrubSample? {
        guard showsScrubValue,
              let scrubLocation,
              let index = SparklineGeometry.nearestIndex(forX: scrubLocation.x, values: values, width: size.width),
              values.indices.contains(index) else {
            return nil
        }

        let spacing: CGFloat = 2
        let value = values[index]
        let height = max(3, size.height * CGFloat(abs(value) / maximum))
        let x = CGFloat(index) * (barWidth + spacing) + barWidth / 2
        let y = value >= 0 ? size.height / 2 - height / 2 : size.height / 2 + height / 2

        return CompactBarScrubSample(
            index: index,
            value: value,
            point: CGPoint(x: x, y: y)
        )
    }
}

private struct CompactBarScrubSample {
    var index: Int
    var value: Double
    var point: CGPoint
}

struct EventTimelineChartView: View {
    var events: [StarlinkEvent]
    var tint: Color = StarbarTheme.danger
    var onSelect: (StarlinkEvent) -> Void = { _ in }

    @State private var selectedEventID: StarlinkEvent.ID?

    var body: some View {
        GeometryReader { proxy in
            let binCount = EventTimelineGeometry.binCount(for: proxy.size.width)
            let bins = EventTimelineGeometry.bins(for: events, count: binCount)
            let selectedX = selectedEventID.flatMap { id in
                EventTimelineGeometry.xPosition(for: id, in: events, width: proxy.size.width)
            }

            Canvas { context, size in
                EventTimelineGeometry.drawGrid(in: &context, size: size)
                EventTimelineGeometry.drawBins(
                    bins,
                    in: &context,
                    size: size,
                    tint: tint
                )

                if let selectedX {
                    EventTimelineGeometry.drawSelection(
                        x: selectedX,
                        in: &context,
                        size: size,
                        tint: tint
                    )
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        guard let event = EventTimelineGeometry.nearestEvent(
                            toX: value.location.x,
                            width: proxy.size.width,
                            events: events
                        ) else {
                            return
                        }

                        selectedEventID = event.id
                        onSelect(event)
                    }
            )
        }
        .frame(minHeight: 48)
        .accessibilityLabel("Event timeline")
        .accessibilityHint("Click a point on the timeline to jump to the nearest event.")
    }
}

private struct SparklineShape: Shape {
    var values: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let points = SparklineGeometry.points(for: values, in: rect)

        guard let first = points.first else {
            return path
        }

        path.move(to: first)
        points.dropFirst().forEach { point in
            path.addLine(to: point)
        }

        return path
    }
}

private struct SparklineAreaShape: Shape {
    var values: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let points = SparklineGeometry.points(for: values, in: rect)

        guard let first = points.first, let last = points.last else {
            return path
        }

        path.move(to: CGPoint(x: first.x, y: rect.maxY))
        path.addLine(to: first)
        points.dropFirst().forEach { point in
            path.addLine(to: point)
        }
        path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
        path.closeSubpath()

        return path
    }
}

private struct SparklineScrubSample {
    var value: Double
    var point: CGPoint
}

private struct SparklineScrubOverlay: View {
    var sample: SparklineScrubSample
    var label: String
    var tint: Color
    var size: CGSize

    var body: some View {
        let x = sample.point.x.clamped(to: 0...max(size.width, 0))
        let y = sample.point.y.clamped(to: 0...max(size.height, 0))
        let labelX = tooltipX(for: x)
        let labelY = tooltipY(for: y)

        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: x, y: 3))
                path.addLine(to: CGPoint(x: x, y: size.height - 3))
            }
            .stroke(tint.opacity(0.72), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))

            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
                .overlay(
                    Circle()
                        .stroke(Color.black.opacity(0.45), lineWidth: 1)
                )
                .position(x: x, y: y)

            Text(label)
                .font(StarbarTypography.tinyValue)
                .monospacedDigit()
                .foregroundStyle(StarbarTheme.primaryText)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(StarbarTheme.elevated)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(StarbarTheme.border, lineWidth: 1)
                )
                .fixedSize()
                .position(x: labelX, y: labelY)
        }
        .allowsHitTesting(false)
    }

    private func tooltipX(for x: CGFloat) -> CGFloat {
        let halfWidth = max(26, CGFloat(label.count) * 3.7 + 8)
        return x.clamped(to: halfWidth...max(halfWidth, size.width - halfWidth))
    }

    private func tooltipY(for y: CGFloat) -> CGFloat {
        let topY: CGFloat = 14
        let bottomY = max(topY, size.height - 14)

        if y < 28 {
            return min(bottomY, y + 22)
        }

        return max(topY, y - 22)
    }
}

struct EventTimelineBin {
    var value: Double
    var isActive: Bool
}

private struct EventTimelineDomain {
    var lower: Date
    var upper: Date

    var span: TimeInterval {
        max(upper.timeIntervalSince(lower), 1)
    }
}

enum EventTimelineGeometry {
    static func binCount(for width: CGFloat) -> Int {
        min(180, max(72, Int(width / 3)))
    }

    static func bins(for events: [StarlinkEvent], count: Int) -> [EventTimelineBin] {
        guard count > 0 else {
            return []
        }

        var values = Array(repeating: 0.0, count: count)

        if let domain = domain(for: events) {
            for event in events {
                guard let startedAt = event.startedAt else {
                    continue
                }

                let duration = max(event.durationSeconds, 1)
                let endedAt = startedAt.addingTimeInterval(duration)
                let startIndex = clampedBinIndex(
                    for: startedAt.timeIntervalSince(domain.lower) / domain.span,
                    count: count
                )
                let endIndex = clampedBinIndex(
                    for: endedAt.timeIntervalSince(domain.lower) / domain.span,
                    count: count
                )

                for index in min(startIndex, endIndex)...max(startIndex, endIndex) {
                    values[index] = max(values[index], duration)
                }
            }
        } else {
            for (index, event) in events.enumerated() {
                let ratio = events.count == 1 ? 1 : 1 - Double(index) / Double(events.count - 1)
                let binIndex = clampedBinIndex(for: ratio, count: count)
                values[binIndex] = max(values[binIndex], max(event.durationSeconds, 1))
            }
        }

        return values.map { EventTimelineBin(value: $0, isActive: $0 > 0) }
    }

    static func nearestEvent(toX x: CGFloat, width: CGFloat, events: [StarlinkEvent]) -> StarlinkEvent? {
        guard !events.isEmpty else {
            return nil
        }

        let ratio = timelineRatio(forX: x, width: width)

        if let domain = domain(for: events) {
            let target = domain.lower.addingTimeInterval(domain.span * ratio)

            return events
                .filter { $0.startedAt != nil }
                .min { lhs, rhs in
                    distance(from: target, to: lhs) < distance(from: target, to: rhs)
                }
        }

        let index = Int((1 - ratio) * Double(events.count - 1)).clamped(to: 0...(events.count - 1))
        return events[index]
    }

    static func xPosition(for eventID: StarlinkEvent.ID, in events: [StarlinkEvent], width: CGFloat) -> CGFloat? {
        guard let event = events.first(where: { $0.id == eventID }) else {
            return nil
        }

        if let domain = domain(for: events), let startedAt = event.startedAt {
            let ratio = startedAt.timeIntervalSince(domain.lower) / domain.span
            return CGFloat(ratio.clamped(to: 0...1)) * width
        }

        guard let index = events.firstIndex(where: { $0.id == eventID }) else {
            return nil
        }
        let ratio = events.count == 1 ? 1 : 1 - Double(index) / Double(events.count - 1)
        return CGFloat(ratio) * width
    }

    static func drawGrid(in context: inout GraphicsContext, size: CGSize) {
        let centerY = size.height / 2
        let baseline = Path { path in
            path.move(to: CGPoint(x: 0, y: centerY))
            path.addLine(to: CGPoint(x: size.width, y: centerY))
        }

        context.stroke(
            baseline,
            with: .color(StarbarTheme.border.opacity(0.55)),
            style: StrokeStyle(lineWidth: 1, dash: [3, 8])
        )

        for index in 1..<6 {
            let x = size.width * CGFloat(index) / 6
            let tick = Path { path in
                path.move(to: CGPoint(x: x, y: 8))
                path.addLine(to: CGPoint(x: x, y: size.height - 8))
            }
            context.stroke(tick, with: .color(StarbarTheme.border.opacity(0.18)), lineWidth: 1)
        }
    }

    static func drawBins(
        _ bins: [EventTimelineBin],
        in context: inout GraphicsContext,
        size: CGSize,
        tint: Color
    ) {
        guard !bins.isEmpty else {
            return
        }

        let spacing: CGFloat = 1
        let barWidth = max((size.width - CGFloat(max(bins.count - 1, 0)) * spacing) / CGFloat(bins.count), 1.4)
        let maximum = max(bins.map(\.value).max() ?? 1, 1)
        let usableHeight = max(size.height - 10, 1)
        let centerY = size.height / 2

        for (index, bin) in bins.enumerated() {
            let x = CGFloat(index) * (barWidth + spacing)
            let normalized = sqrt(bin.value / maximum)
            let height = bin.isActive ? max(4, usableHeight * CGFloat(normalized)) : 2
            let rect = CGRect(
                x: x,
                y: centerY - height / 2,
                width: barWidth,
                height: height
            )
            let path = Path(roundedRect: rect, cornerRadius: barWidth / 2)
            let color = bin.isActive ? tint.opacity(0.82) : StarbarTheme.muted.opacity(0.14)
            context.fill(path, with: .color(color))
        }
    }

    static func drawSelection(x: CGFloat, in context: inout GraphicsContext, size: CGSize, tint: Color) {
        let line = Path { path in
            path.move(to: CGPoint(x: x, y: 4))
            path.addLine(to: CGPoint(x: x, y: size.height - 4))
        }
        context.stroke(line, with: .color(tint.opacity(0.9)), lineWidth: 1.5)

        let handle = Path(
            ellipseIn: CGRect(
                x: x - 3,
                y: size.height / 2 - 3,
                width: 6,
                height: 6
            )
        )
        context.fill(handle, with: .color(tint))
    }

    private static func domain(for events: [StarlinkEvent]) -> EventTimelineDomain? {
        let intervals = events.compactMap { event -> (start: Date, end: Date)? in
            guard let startedAt = event.startedAt else {
                return nil
            }

            return (
                start: startedAt,
                end: startedAt.addingTimeInterval(max(event.durationSeconds, 1))
            )
        }

        guard var lower = intervals.map({ $0.start }).min(),
              var upper = intervals.map({ $0.end }).max() else {
            return nil
        }

        if upper.timeIntervalSince(lower) < 60 {
            lower = lower.addingTimeInterval(-30)
            upper = upper.addingTimeInterval(30)
        }

        return EventTimelineDomain(lower: lower, upper: upper)
    }

    private static func distance(from target: Date, to event: StarlinkEvent) -> TimeInterval {
        guard let startedAt = event.startedAt else {
            return .greatestFiniteMagnitude
        }

        let endedAt = startedAt.addingTimeInterval(max(event.durationSeconds, 1))
        if target < startedAt {
            return startedAt.timeIntervalSince(target)
        }
        if target > endedAt {
            return target.timeIntervalSince(endedAt)
        }
        return 0
    }

    private static func clampedBinIndex(for ratio: Double, count: Int) -> Int {
        Int((ratio * Double(count - 1)).rounded()).clamped(to: 0...(count - 1))
    }

    private static func timelineRatio(forX x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else {
            return 0
        }

        return Double((x / width).clamped(to: 0...1))
    }
}

private extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        min(max(self, limits.lowerBound), limits.upperBound)
    }
}

private enum SparklineGeometry {
    static func points(for values: [Double], in rect: CGRect) -> [CGPoint] {
        guard !values.isEmpty else {
            return []
        }

        let minimum = values.min() ?? 0
        let maximum = values.max() ?? 1
        let range = max(maximum - minimum, 0.0001)
        let count = values.count
        let usableHeight = max(rect.height - 4, 1)
        let topInset: CGFloat = 2

        if count == 1 {
            let normalized = CGFloat((values[0] - minimum) / range)
            return [
                CGPoint(
                    x: rect.midX,
                    y: rect.maxY - topInset - normalized * usableHeight
                )
            ]
        }

        return values.enumerated().map { index, value in
            let x = rect.minX + CGFloat(index) / CGFloat(count - 1) * rect.width
            let normalized = CGFloat((value - minimum) / range)
            let y = rect.maxY - topInset - normalized * usableHeight
            return CGPoint(x: x, y: y)
        }
    }

    static func nearestIndex(forX x: CGFloat, values: [Double], width: CGFloat) -> Int? {
        guard !values.isEmpty else {
            return nil
        }

        guard values.count > 1, width > 0 else {
            return 0
        }

        let ratio = Double((x / width).clamped(to: 0...1))
        return Int((ratio * Double(values.count - 1)).rounded()).clamped(to: 0...(values.count - 1))
    }
}

#Preview {
    VStack(spacing: 16) {
        SparklineView(values: [0.94, 0.98, 0.99, 0.97, 1.0, 0.99, 0.998])
            .frame(height: 48)
        CompactBarChartView(values: [1, 3, 4, 2, 8, 4, 2, 5, 3, 6])
            .frame(height: 48)
    }
    .padding()
    .frame(width: 320)
    .background(StarbarTheme.background)
    .preferredColorScheme(.dark)
}
