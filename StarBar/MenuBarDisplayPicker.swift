import SwiftUI

private let menuBarDisplayConfiguratorCoordinateSpace = "menu-bar-display-configurator"

struct MenuBarDisplayPanel: View {
    var mode: MenuBarDisplayMode
    var snapshot: StarlinkSnapshot
    var showMenuBarConfiguration: () -> Void = {}

    @State private var selectedModes = MenuBarDisplayMode.storedOrder
    @State private var isPingColorCodingEnabled = StarBarAppSettings.isPingMenuBarColorCodingEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: mode.systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Show in menu bar")
                        .font(StarBarTypography.rowTitle)
                        .foregroundStyle(StarBarTheme.primaryText)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    Text(mode.title)
                        .font(StarBarTypography.metricCaption)
                        .foregroundStyle(StarBarTheme.secondaryText)
                        .lineLimit(1)
                }
                .layoutPriority(2)

                Spacer(minLength: 0)

                Text(snapshot.menuBarTitle(mode: mode))
                    .font(StarBarTypography.tinyValue)
                    .monospacedDigit()
                    .foregroundStyle(previewPillForeground)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 8)
                    .frame(width: previewPillWidth)
                    .frame(minHeight: 26)
                    .background(StarBarTheme.elevated, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .layoutPriority(0)

                Toggle("", isOn: isSelectedBinding)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(isOnlyVisibleMode)
                    .fixedSize()
            }

            if isSelected {
                Divider()
                    .overlay(StarBarTheme.divider)

                HStack(spacing: 10) {
                    Button(action: showMenuBarConfiguration) {
                        HStack(spacing: 6) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 12, weight: .medium))
                            Text("View all")
                                .font(StarBarTypography.metricCaption)
                        }
                        .foregroundStyle(StarBarTheme.secondaryText)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    }
                    .buttonStyle(.plain)

                    Rectangle()
                        .fill(StarBarTheme.divider)
                        .frame(width: 1, height: 24)

                    HStack(spacing: 8) {
                        Text("Position")
                            .font(StarBarTypography.metricCaption)
                            .foregroundStyle(StarBarTheme.secondaryText)

                        Spacer(minLength: 0)

                        Text(positionLabel)
                            .font(StarBarTypography.tinyLabel)
                            .foregroundStyle(StarBarTheme.muted)
                            .monospacedDigit()

                        Button(action: { move(visualOffset: -1) }) {
                            Image(systemName: "chevron.left")
                                .frame(width: 26, height: 26)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(canMove(visualOffset: -1) ? StarBarTheme.primaryText : StarBarTheme.muted)
                        .disabled(canMove(visualOffset: -1) == false)
                        .help("Move left in the menu bar")

                        Button(action: { move(visualOffset: 1) }) {
                            Image(systemName: "chevron.right")
                                .frame(width: 26, height: 26)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(canMove(visualOffset: 1) ? StarBarTheme.primaryText : StarBarTheme.muted)
                        .disabled(canMove(visualOffset: 1) == false)
                        .help("Move right in the menu bar")
                    }
                    .frame(maxWidth: .infinity)
                }

                if mode == .ping {
                    Divider()
                        .overlay(StarBarTheme.divider)

                    PingMenuBarColorCodingToggle(isOn: pingColorCodingBinding)
                }
            }

            if isOnlyVisibleMode {
                Text("At least one menu bar item must stay on.")
                    .font(StarBarTypography.tinyLabel)
                    .foregroundStyle(StarBarTheme.muted)
            }
        }
        .padding(12)
        .background(StarBarTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onChange(of: selectedModes) { _, newValue in
            MenuBarDisplayMode.storedOrder = newValue
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let storedOrder = MenuBarDisplayMode.storedOrder
            if storedOrder != selectedModes {
                selectedModes = storedOrder
            }
            isPingColorCodingEnabled = StarBarAppSettings.isPingMenuBarColorCodingEnabled
        }
    }

    private var isSelected: Bool {
        selectedModes.contains(mode)
    }

    private var isOnlyVisibleMode: Bool {
        isSelected && selectedModes.count == 1
    }

    private var positionLabel: String {
        guard let position = MenuBarDisplayMode.visualMenuBarPosition(of: mode, in: selectedModes) else {
            return "--"
        }

        return "\(position) of \(selectedModes.count)"
    }

    private var visualModes: [MenuBarDisplayMode] {
        MenuBarDisplayMode.visualMenuBarOrder(from: selectedModes)
    }

    private var previewPillWidth: CGFloat {
        switch mode {
        case .throughput:
            return 104
        case .satellite:
            return 92
        default:
            return 72
        }
    }

    private var previewPillForeground: Color {
        guard mode == .ping, isPingColorCodingEnabled else {
            return StarBarTheme.secondaryText
        }

        return PingMenuBarColorBand
            .band(forPingSuccessPercent: snapshot.history?.pingSuccessPercent)
            .previewColor
    }

    private var isSelectedBinding: Binding<Bool> {
        Binding {
            isSelected
        } set: { newValue in
            setSelected(newValue)
        }
    }

    private var pingColorCodingBinding: Binding<Bool> {
        Binding {
            isPingColorCodingEnabled
        } set: { newValue in
            isPingColorCodingEnabled = newValue
            StarBarAppSettings.isPingMenuBarColorCodingEnabled = newValue
        }
    }

    private func setSelected(_ isSelected: Bool) {
        if isSelected {
            guard selectedModes.contains(mode) == false else {
                return
            }
            selectedModes.append(mode)
        } else {
            guard isOnlyVisibleMode == false else {
                return
            }
            selectedModes.removeAll { $0 == mode }
        }
    }

    private func canMove(visualOffset: Int) -> Bool {
        guard let index = visualModes.firstIndex(of: mode) else {
            return false
        }
        return visualModes.indices.contains(index + visualOffset)
    }

    private func move(visualOffset: Int) {
        var nextVisualModes = visualModes
        guard let index = nextVisualModes.firstIndex(of: mode) else {
            return
        }

        let newIndex = index + visualOffset
        guard nextVisualModes.indices.contains(newIndex) else {
            return
        }

        nextVisualModes.swapAt(index, newIndex)
        selectedModes = MenuBarDisplayMode.storedMenuBarOrder(fromVisualOrder: nextVisualModes)
    }
}

private struct PingMenuBarColorCodingToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "paintpalette")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(StarBarTheme.secondaryText)
                .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 4) {
                Text("Color-code ping")
                    .font(StarBarTypography.metricCaption)
                    .foregroundStyle(StarBarTheme.primaryText)

                HStack(spacing: 5) {
                    PingColorThresholdPill(label: "96+", color: StarBarTheme.success)
                    PingColorThresholdPill(label: "90.1-95.9", color: StarBarTheme.warning)
                    PingColorThresholdPill(label: "90 or lower", color: StarBarTheme.danger)
                }
            }

            Spacer(minLength: 0)

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .fixedSize()
        }
        .frame(minHeight: 32)
    }
}

private struct PingColorThresholdPill: View {
    var label: String
    var color: Color

    var body: some View {
        Text(label)
            .font(StarBarTypography.tinyLabel)
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(minHeight: 18)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(color.opacity(0.22), lineWidth: 1)
            )
    }
}

struct MenuBarDisplayScreen: View {
    var snapshot: StarlinkSnapshot

    @State private var selectedModes = MenuBarDisplayMode.storedOrder
    @State private var isPingColorCodingEnabled = StarBarAppSettings.isPingMenuBarColorCodingEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MenuBarPreviewStrip(
                snapshot: snapshot,
                modes: MenuBarDisplayMode.visualMenuBarOrder(from: selectedModes),
                usesPingColorCoding: isPingColorCodingEnabled
            )
            MenuBarDisplayConfiguratorContent(snapshot: snapshot, selectedModes: $selectedModes)
        }
        .onChange(of: selectedModes) { _, newValue in
            MenuBarDisplayMode.storedOrder = newValue
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let storedOrder = MenuBarDisplayMode.storedOrder
            if storedOrder != selectedModes {
                selectedModes = storedOrder
            }
            isPingColorCodingEnabled = StarBarAppSettings.isPingMenuBarColorCodingEnabled
        }
    }
}

struct MenuBarDisplayConfigurator: View {
    var snapshot: StarlinkSnapshot?

    @State private var selectedModes = MenuBarDisplayMode.storedOrder

    var body: some View {
        MenuBarDisplayConfiguratorContent(snapshot: snapshot, selectedModes: $selectedModes)
            .onChange(of: selectedModes) { _, newValue in
                MenuBarDisplayMode.storedOrder = newValue
            }
            .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
                let storedOrder = MenuBarDisplayMode.storedOrder
                if storedOrder != selectedModes {
                    selectedModes = storedOrder
                }
            }
    }
}

private struct MenuBarDisplayConfiguratorContent: View {
    var snapshot: StarlinkSnapshot?

    @Binding var selectedModes: [MenuBarDisplayMode]
    @State private var draggedMode: MenuBarDisplayMode?
    @State private var rowFrames: [MenuBarDisplayMode: CGRect] = [:]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(displayedModes) { mode in
                row(for: mode)
            }
        }
        .coordinateSpace(name: menuBarDisplayConfiguratorCoordinateSpace)
        .onPreferenceChange(MenuBarDisplayModeFramePreferenceKey.self) { frames in
            rowFrames = frames
        }
    }

    private var displayedModes: [MenuBarDisplayMode] {
        selectedVisualModes + MenuBarDisplayMode.menuBarOptions.filter { selectedVisualModes.contains($0) == false }
    }

    private var selectedVisualModes: [MenuBarDisplayMode] {
        let selectedMenuBarModes = selectedModes.filter { MenuBarDisplayMode.menuBarOptions.contains($0) }
        return MenuBarDisplayMode.visualMenuBarOrder(from: selectedMenuBarModes)
    }

    @ViewBuilder
    private func row(for mode: MenuBarDisplayMode) -> some View {
        let isSelected = selectedModes.contains(mode)
        let row = MenuBarDisplayModeRow(
            mode: mode,
            isSelected: isSelected,
            previewValue: snapshot?.menuBarTitle(mode: mode),
            canToggle: canToggle(mode),
            canMoveUp: canMove(mode, visualOffset: -1),
            canMoveDown: canMove(mode, visualOffset: 1),
            canDrag: isSelected,
            isDragging: draggedMode == mode,
            toggle: { toggle(mode) },
            moveUp: { move(mode, visualOffset: -1) },
            moveDown: { move(mode, visualOffset: 1) },
            dragChanged: { value in updateDrag(mode, locationY: value.location.y) },
            dragEnded: { endDrag() }
        )

        if isSelected {
            row
                .background(rowFrameReader(for: mode, isSelected: true))
        } else {
            row
                .background(rowFrameReader(for: mode, isSelected: false))
        }
    }

    private func rowFrameReader(for mode: MenuBarDisplayMode, isSelected: Bool) -> some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: MenuBarDisplayModeFramePreferenceKey.self,
                value: isSelected ? [mode: proxy.frame(in: .named(menuBarDisplayConfiguratorCoordinateSpace))] : [:]
            )
        }
    }

    private func toggle(_ mode: MenuBarDisplayMode) {
        if selectedModes.contains(mode) {
            guard selectedModes.count > 1 else {
                return
            }
            selectedModes.removeAll { $0 == mode }
        } else {
            selectedModes.append(mode)
        }
    }

    private func canToggle(_ mode: MenuBarDisplayMode) -> Bool {
        selectedModes.contains(mode) == false || selectedModes.count > 1
    }

    private func canMove(_ mode: MenuBarDisplayMode, visualOffset: Int) -> Bool {
        guard let index = selectedVisualModes.firstIndex(of: mode) else {
            return false
        }
        return selectedVisualModes.indices.contains(index + visualOffset)
    }

    private func move(_ mode: MenuBarDisplayMode, visualOffset: Int) {
        var nextVisualModes = selectedVisualModes
        guard let index = nextVisualModes.firstIndex(of: mode) else {
            return
        }

        let newIndex = index + visualOffset
        guard nextVisualModes.indices.contains(newIndex) else {
            return
        }

        nextVisualModes.swapAt(index, newIndex)
        selectedModes = MenuBarDisplayMode.storedMenuBarOrder(fromVisualOrder: nextVisualModes)
    }

    private func updateDrag(_ mode: MenuBarDisplayMode, locationY: CGFloat) {
        guard selectedModes.contains(mode), selectedModes.count > 1 else {
            return
        }

        if draggedMode != mode {
            draggedMode = mode
        }

        guard let targetMode = targetMode(at: locationY, excluding: mode),
              let targetFrame = rowFrames[targetMode],
              let fromIndex = selectedVisualModes.firstIndex(of: mode),
              let toIndex = selectedVisualModes.firstIndex(of: targetMode) else {
            return
        }

        let destination = destinationIndex(
            fromIndex: fromIndex,
            targetIndex: toIndex,
            insertAfterTarget: locationY > targetFrame.midY
        )
        guard destination != fromIndex else {
            return
        }

        withAnimation(.snappy(duration: 0.18)) {
            var nextVisualModes = selectedVisualModes
            let movedMode = nextVisualModes.remove(at: fromIndex)
            nextVisualModes.insert(movedMode, at: destination)
            selectedModes = MenuBarDisplayMode.storedMenuBarOrder(fromVisualOrder: nextVisualModes)
        }
    }

    private func endDrag() {
        withAnimation(.snappy(duration: 0.18)) {
            draggedMode = nil
        }
    }

    private func targetMode(at locationY: CGFloat, excluding mode: MenuBarDisplayMode) -> MenuBarDisplayMode? {
        let candidates = selectedVisualModes.filter { $0 != mode }

        if let containingMode = candidates.first(where: { candidate in
            guard let frame = rowFrames[candidate] else {
                return false
            }
            return locationY >= frame.minY && locationY <= frame.maxY
        }) {
            return containingMode
        }

        return candidates.min { lhs, rhs in
            abs((rowFrames[lhs]?.midY ?? .greatestFiniteMagnitude) - locationY)
                < abs((rowFrames[rhs]?.midY ?? .greatestFiniteMagnitude) - locationY)
        }
    }

    private func destinationIndex(fromIndex: Int, targetIndex: Int, insertAfterTarget: Bool) -> Int {
        var destination = targetIndex + (insertAfterTarget ? 1 : 0)
        if fromIndex < destination {
            destination -= 1
        }
        return min(max(destination, 0), selectedModes.count - 1)
    }
}

private struct MenuBarDisplayModeFramePreferenceKey: PreferenceKey {
    static let defaultValue: [MenuBarDisplayMode: CGRect] = [:]

    static func reduce(value: inout [MenuBarDisplayMode: CGRect], nextValue: () -> [MenuBarDisplayMode: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private extension PingMenuBarColorBand {
    var previewColor: Color {
        switch self {
        case .good:
            return StarBarTheme.success
        case .warning:
            return StarBarTheme.warning
        case .poor:
            return StarBarTheme.danger
        case .unavailable:
            return StarBarTheme.secondaryText
        }
    }
}

private struct MenuBarPreviewStrip: View {
    var snapshot: StarlinkSnapshot
    var modes: [MenuBarDisplayMode]
    var usesPingColorCoding: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Preview")
                .font(StarBarTypography.sectionLabel)
                .foregroundStyle(StarBarTheme.secondaryText)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(modes) { mode in
                        MenuBarPreviewItem(
                            snapshot: snapshot,
                            mode: mode,
                            usesPingColorCoding: usesPingColorCoding
                        )
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            .frame(height: 42)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(StarBarTheme.border, lineWidth: 1)
            )
        }
    }
}

private struct MenuBarPreviewItem: View {
    var snapshot: StarlinkSnapshot
    var mode: MenuBarDisplayMode
    var usesPingColorCoding: Bool

    var body: some View {
        Group {
            if mode == .events {
                eventsPreview
            } else if mode == .throughput, let title = MenuBarDisplayPresentation.stackedMenuBarTitle(for: snapshot, mode: mode) {
                throughputPreview(title)
            } else if let title = MenuBarDisplayPresentation.stackedMenuBarTitle(for: snapshot, mode: mode) {
                stackedPreview(title)
            } else {
                normalPreview
            }
        }
        .foregroundStyle(previewForeground)
        .frame(minHeight: 28)
    }

    private var previewForeground: Color {
        guard mode == .ping, usesPingColorCoding else {
            return Color.white.opacity(0.92)
        }

        return PingMenuBarColorBand
            .band(forPingSuccessPercent: snapshot.history?.pingSuccessPercent)
            .previewColor
    }

    private var normalPreview: some View {
        HStack(spacing: 6) {
            Image(systemName: MenuBarDisplayPresentation.statusIconName(for: snapshot, mode: mode))
                .font(.system(size: 11, weight: .medium))
                .frame(width: 12, height: 12)
            Text(snapshot.menuBarTitle(mode: mode))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    private func stackedPreview(_ title: String) -> some View {
        let parts = title.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        return VStack(spacing: -2) {
            Text(parts.first ?? mode.title.uppercased())
                .font(.system(size: 7.5, weight: .semibold))
            Text(parts.dropFirst().first ?? snapshot.menuBarTitle(mode: mode))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
        .multilineTextAlignment(.center)
    }

    private func throughputPreview(_ title: String) -> some View {
        let rows = title
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { row in
                row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            }

        return VStack(alignment: .leading, spacing: -1) {
            ForEach(Array(rows.prefix(2).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 2) {
                    Text(row.indices.contains(0) ? row[0] : "")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 9, alignment: .center)
                    Text(row.indices.contains(1) ? row[1] : "--")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .frame(minWidth: 25, alignment: .trailing)
                    Text(row.indices.contains(2) ? row[2] : "")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                }
            }
        }
    }

    private var eventsPreview: some View {
        let events = snapshot.history?.events
        let countText = events.map { "\($0.count)" } ?? "--"
        let countColor = events == nil
            ? Color.white.opacity(0.45)
            : ((events?.isEmpty ?? true) ? Color.white.opacity(0.62) : StarBarTheme.danger)

        return HStack(spacing: 6) {
            Text(countText)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(countColor)
                .frame(minWidth: 12, alignment: .trailing)

            MenuBarEventTimelinePreview(events: events)
                .frame(width: 54, height: 14)
        }
        .frame(width: MenuBarDisplayPresentation.eventsMenuBarWidth, alignment: .center)
    }
}

private struct MenuBarEventTimelinePreview: View {
    var events: [StarlinkEvent]?

    var body: some View {
        Canvas { context, size in
            let centerY = size.height / 2
            let baseline = Path { path in
                path.move(to: CGPoint(x: 0, y: centerY))
                path.addLine(to: CGPoint(x: size.width, y: centerY))
            }
            context.stroke(
                baseline,
                with: .color(Color.white.opacity(0.18)),
                style: StrokeStyle(lineWidth: 1, dash: [2, 4])
            )

            let binCount = max(18, min(34, Int(size.width / 1.7)))
            let bins = EventTimelineGeometry.bins(for: events ?? [], count: binCount)
            EventTimelineGeometry.drawBins(
                bins,
                in: &context,
                size: size,
                tint: StarBarTheme.danger
            )
        }
        .accessibilityHidden(true)
    }
}

struct MenuBarDisplayRows: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MenuBarDisplayConfigurator()
            SummaryRow(
                title: "Menu Bar",
                value: MenuBarDisplayMode.visualMenuBarOrder(from: MenuBarDisplayMode.storedOrder)
                    .map(\.title)
                    .joined(separator: ", "),
                detail: "Enabled items appear left to right in this order."
            )
        }
    }
}

private struct MenuBarDisplayModeRow: View {
    var mode: MenuBarDisplayMode
    var isSelected: Bool
    var previewValue: String?
    var canToggle: Bool
    var canMoveUp: Bool
    var canMoveDown: Bool
    var canDrag: Bool
    var isDragging: Bool
    var toggle: () -> Void
    var moveUp: () -> Void
    var moveDown: () -> Void
    var dragChanged: (DragGesture.Value) -> Void
    var dragEnded: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: toggle) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(canToggle ? (isSelected ? StarBarTheme.accent : StarBarTheme.muted) : StarBarTheme.muted)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .disabled(canToggle == false)

            if canDrag {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isDragging ? StarBarTheme.primaryText : StarBarTheme.muted)
                    .frame(width: 18, height: 24)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .named(menuBarDisplayConfiguratorCoordinateSpace))
                            .onChanged(dragChanged)
                            .onEnded { _ in dragEnded() }
                    )
                    .help("Drag to reorder")
            } else {
                Color.clear
                    .frame(width: 18, height: 24)
            }

            Image(systemName: mode.systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(StarBarTheme.secondaryText)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(mode.title)
                    .font(StarBarFonts.bold(14))
                    .foregroundStyle(StarBarTheme.primaryText)
                Text(mode.detail)
                    .font(StarBarFonts.regular(12))
                    .foregroundStyle(StarBarTheme.secondaryText)
            }

            Spacer(minLength: 0)

            if let previewValue {
                Text(previewValue)
                    .font(StarBarTypography.tinyValue)
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? StarBarTheme.secondaryText : StarBarTheme.muted)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .frame(minHeight: 24)
                    .background(StarBarTheme.elevated, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }

            if isSelected {
                HStack(spacing: 4) {
                    Button(action: moveUp) {
                        Image(systemName: "chevron.up")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(canMoveUp ? StarBarTheme.primaryText : StarBarTheme.muted)
                    .disabled(canMoveUp == false)

                    Button(action: moveDown) {
                        Image(systemName: "chevron.down")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(canMoveDown ? StarBarTheme.primaryText : StarBarTheme.muted)
                    .disabled(canMoveDown == false)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(StarBarTheme.surface.opacity(isDragging ? 0.72 : 1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
    }
}

#Preview {
    MenuBarDisplayRows()
        .padding()
        .background(StarBarTheme.background)
}
