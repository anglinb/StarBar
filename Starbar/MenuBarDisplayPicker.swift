import SwiftUI

struct MenuBarDisplayConfigurator: View {
    @State private var selectedModes = MenuBarDisplayMode.storedOrder

    var body: some View {
        VStack(spacing: 8) {
            ForEach(MenuBarDisplayMode.allCases) { mode in
                MenuBarDisplayModeRow(
                    mode: mode,
                    isSelected: selectedModes.contains(mode),
                    canMoveUp: canMove(mode, offset: -1),
                    canMoveDown: canMove(mode, offset: 1),
                    toggle: { toggle(mode) },
                    moveUp: { move(mode, offset: -1) },
                    moveDown: { move(mode, offset: 1) }
                )
            }
        }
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

    private func canMove(_ mode: MenuBarDisplayMode, offset: Int) -> Bool {
        guard let index = selectedModes.firstIndex(of: mode) else {
            return false
        }
        return selectedModes.indices.contains(index + offset)
    }

    private func move(_ mode: MenuBarDisplayMode, offset: Int) {
        guard let index = selectedModes.firstIndex(of: mode) else {
            return
        }

        let newIndex = index + offset
        guard selectedModes.indices.contains(newIndex) else {
            return
        }

        selectedModes.swapAt(index, newIndex)
    }
}

struct MenuBarDisplayRows: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MenuBarDisplayConfigurator()
            SummaryRow(
                title: "Menu Bar",
                value: MenuBarDisplayMode.storedOrder.map(\.title).joined(separator: ", "),
                detail: "Enabled items appear individually in this order."
            )
        }
    }
}

private struct MenuBarDisplayModeRow: View {
    var mode: MenuBarDisplayMode
    var isSelected: Bool
    var canMoveUp: Bool
    var canMoveDown: Bool
    var toggle: () -> Void
    var moveUp: () -> Void
    var moveDown: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: toggle) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isSelected ? StarbarTheme.accent : StarbarTheme.muted)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)

            Image(systemName: mode.systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(StarbarTheme.secondaryText)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(mode.title)
                    .font(StarbarFonts.bold(14))
                    .foregroundStyle(StarbarTheme.primaryText)
                Text(mode.detail)
                    .font(StarbarFonts.regular(12))
                    .foregroundStyle(StarbarTheme.secondaryText)
            }

            Spacer(minLength: 0)

            if isSelected {
                HStack(spacing: 4) {
                    Button(action: moveUp) {
                        Image(systemName: "chevron.up")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(canMoveUp ? StarbarTheme.primaryText : StarbarTheme.muted)
                    .disabled(canMoveUp == false)

                    Button(action: moveDown) {
                        Image(systemName: "chevron.down")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(canMoveDown ? StarbarTheme.primaryText : StarbarTheme.muted)
                    .disabled(canMoveDown == false)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(StarbarTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
    }
}

#Preview {
    MenuBarDisplayRows()
        .padding()
        .background(StarbarTheme.background)
}
