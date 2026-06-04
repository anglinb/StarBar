import AppKit
import SwiftUI

struct PointingHandCursorModifier: ViewModifier {
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                if hovering, isHovering == false {
                    NSCursor.pointingHand.push()
                    isHovering = true
                } else if hovering == false, isHovering {
                    NSCursor.pop()
                    isHovering = false
                }
            }
            .onDisappear {
                if isHovering {
                    NSCursor.pop()
                    isHovering = false
                }
            }
    }
}

extension View {
    func pointingHandCursor() -> some View {
        modifier(PointingHandCursorModifier())
    }
}

struct DemoUnlockPillView: View {
    var openLicenseKeyWindow: () -> Void

    var body: some View {
        Button(action: openLicenseKeyWindow) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Demo Mode")
                        .font(StarBarFonts.bold(12))
                    Text("All Data Simulated")
                        .font(StarBarFonts.regular(10))
                        .opacity(0.68)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(Color.black.opacity(0.16))
                    .frame(width: 1, height: 24)

                HStack(spacing: 5) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Click to Unlock")
                        .font(StarBarFonts.bold(12))
                }
                .fixedSize()
            }
            .foregroundStyle(Color.black)
            .padding(.horizontal, 14)
            .frame(width: 332, height: 42)
            .background(StarBarTheme.accent, in: Capsule())
            .overlay {
                Capsule()
                    .stroke(Color.black.opacity(0.16), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .pointingHandCursor()
        .fixedSize()
    }
}

struct LicenseKeyWindowView: View {
    private enum Screen {
        case menu
        case licenseKey
    }

    private enum FocusedField {
        case licenseKey
    }

    @ObservedObject var licenseController: StarBarLicenseController
    var openLicenseKeyForm: () -> Void
    var close: () -> Void

    @State private var screen: Screen = .menu
    @State private var licenseKey = ""
    @State private var activationMessage: String?
    @State private var activationConflict: StarBarActivationConflict?
    @State private var isActivating = false
    @FocusState private var focusedField: FocusedField?

    init(
        licenseController: StarBarLicenseController,
        showsLicenseKeyFormInitially: Bool = false,
        openLicenseKeyForm: (() -> Void)? = nil,
        close: @escaping () -> Void
    ) {
        self.licenseController = licenseController
        self.openLicenseKeyForm = openLicenseKeyForm ?? {}
        self.close = close
        _screen = State(initialValue: showsLicenseKeyFormInitially ? .licenseKey : .menu)
    }

    var body: some View {
        Group {
            switch screen {
            case .menu:
                licenseMenu
            case .licenseKey:
                licenseKeyForm
            }
        }
        .padding(24)
        .frame(width: 420)
        .background(StarBarTheme.background)
        .preferredColorScheme(.dark)
    }

    private var licenseMenu: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Unlock StarBar")
                    .font(StarBarFonts.bold(24))
                    .foregroundStyle(.white)
                Text("Choose how you want to leave demo mode.")
                    .font(StarBarFonts.regular(14))
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                licenseMenuButton(background: Color.white, action: showLicenseKeyForm) {
                    Text("Already Purchased?")
                        .font(StarBarFonts.bold(15))
                }

                licenseMenuButton(background: StarBarTheme.accent, action: openPurchaseOnline) {
                    HStack(spacing: 7) {
                        Text("Purchase Online")
                            .font(StarBarFonts.bold(15))
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
            }

            Button("Cancel", action: close)
                .buttonStyle(.plain)
                .font(StarBarFonts.bold(14))
                .foregroundStyle(StarBarTheme.secondaryText)
                .frame(height: 28)
                .pointingHandCursor()
        }
    }

    private var licenseKeyForm: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("License Key")
                    .font(StarBarFonts.bold(24))
                    .foregroundStyle(.white)
                Text("Enter your license key to leave demo mode and use live Starlink telemetry.")
                    .font(StarBarFonts.regular(14))
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("License key")
                    .font(StarBarFonts.bold(12))
                    .foregroundStyle(StarBarTheme.secondaryText)
                TextField("XXXX-XXXX-XXXX-XXXX", text: $licenseKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                    .focused($focusedField, equals: .licenseKey)
                    .disabled(isActivating)
                    .contextMenu {
                        Button("Paste") {
                            pasteLicenseKeyFromPasteboard()
                        }
                    }
                    .onSubmit(submitLicense)

                Button {
                    openForgotLicense()
                } label: {
                    HStack(spacing: 5) {
                        Text("Find your license")
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 10, weight: .semibold))
                    }
                }
                .buttonStyle(.plain)
                .font(StarBarFonts.bold(12))
                .foregroundStyle(StarBarTheme.accent)
                .pointingHandCursor()
            }

            if let activationConflict {
                activationConflictCard(activationConflict)
            } else if let activationMessage {
                Text(activationMessage)
                    .font(StarBarFonts.regular(13))
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(StarBarTheme.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack(spacing: 10) {
                Button("Back") {
                    focusedField = nil
                    screen = .menu
                }
                    .buttonStyle(.plain)
                    .font(StarBarFonts.bold(14))
                    .foregroundStyle(StarBarTheme.secondaryText)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .pointingHandCursor()

                Spacer(minLength: 0)

                if activationConflict == nil {
                    Button(isActivating ? "Checking..." : "Unlock") {
                        submitLicense()
                    }
                    .buttonStyle(.plain)
                    .font(StarBarFonts.bold(14))
                    .foregroundStyle(canSubmit ? Color.black : StarBarTheme.muted)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(canSubmit ? Color.white : StarBarTheme.elevated, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .disabled(!canSubmit || isActivating)
                    .pointingHandCursor()
                }
            }
        }
        .onAppear {
            if licenseKey.isEmpty, let storedLicenseKey = licenseController.snapshot.licenseKey {
                licenseKey = storedLicenseKey
            }
            focusLicenseKeyField()
        }
    }

    private func activationConflictCard(_ conflict: StarBarActivationConflict) -> some View {
        let otherDevice = conflict.otherDevice

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "desktopcomputer.trianglebadge.exclamationmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(StarBarTheme.warning)
                    .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: 5) {
                    Text("This is already being used on another Mac")
                        .font(StarBarFonts.bold(15))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("It is currently active on another Mac. Would you like to move it here? This will de-activate the other device.")
                        .font(StarBarFonts.regular(13))
                        .foregroundStyle(StarBarTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let otherDevice {
                VStack(spacing: 7) {
                    activationDeviceRow(title: "Name", value: otherDevice.deviceName ?? "Unknown")
                    activationDeviceRow(title: "Model", value: otherDevice.deviceModel ?? "Unknown")
                    activationDeviceRow(title: "OS", value: otherDevice.osVersion ?? "Unknown")
                    activationDeviceRow(title: "StarBar", value: otherDevice.appVersion ?? "Unknown")
                    activationDeviceRow(title: "Last used", value: formattedDeviceDate(otherDevice.lastCheckedAt))
                }
                .padding(10)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack(spacing: 10) {
                Button("Not now") {
                    activationConflict = nil
                    activationMessage = nil
                }
                .buttonStyle(.plain)
                .font(StarBarFonts.bold(13))
                .foregroundStyle(StarBarTheme.secondaryText)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .pointingHandCursor()

                Spacer(minLength: 0)

                Button(isActivating ? "Moving..." : "Move license here") {
                    transferLicenseHere()
                }
                .buttonStyle(.plain)
                .font(StarBarFonts.bold(13))
                .foregroundStyle(canSubmit ? Color.black : StarBarTheme.muted)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(canSubmit ? StarBarTheme.accent : StarBarTheme.elevated, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .disabled(!canSubmit || isActivating)
                .pointingHandCursor()
            }
        }
        .padding(12)
        .background(StarBarTheme.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(StarBarTheme.warning.opacity(0.65), lineWidth: 1)
        }
    }

    private func activationDeviceRow(title: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(StarBarFonts.bold(11))
                .foregroundStyle(StarBarTheme.muted)
                .frame(width: 62, alignment: .leading)
            Text(value)
                .font(StarBarFonts.regular(12))
                .foregroundStyle(StarBarTheme.secondaryText)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var canSubmit: Bool {
        licenseKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    private func openForgotLicense() {
        NSWorkspace.shared.open(StarBarAppSettings.forgotLicenseURL)
    }

    private func openPurchaseOnline() {
        NSWorkspace.shared.open(StarBarAppSettings.purchaseURL)
        showLicenseKeyForm()
    }

    private func showLicenseKeyForm() {
        openLicenseKeyForm()
        screen = .licenseKey
        activationConflict = nil
        focusLicenseKeyField()
    }

    private func licenseMenuButton<Label: View>(
        background: Color,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) -> some View {
        Button(action: action) {
            label()
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.black)
        .background(background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .pointingHandCursor()
    }

    private func focusLicenseKeyField() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            focusedField = .licenseKey
        }
    }

    private func pasteLicenseKeyFromPasteboard() {
        guard let pastedText = NSPasteboard.general.string(forType: .string),
              pastedText.isEmpty == false
        else {
            return
        }

        licenseKey = pastedText
        focusedField = .licenseKey
    }

    private func submitLicense() {
        guard canSubmit, isActivating == false else {
            return
        }

        isActivating = true
        activationMessage = nil
        activationConflict = nil

        Task {
            let result = await licenseController.activate(licenseKey: licenseKey)
            activationConflict = result.activationConflict
            activationMessage = result.activationConflict == nil ? result.message : nil
            isActivating = false

            if result.isSuccess {
                try? await Task.sleep(for: .milliseconds(500))
                close()
            }
        }
    }

    private func transferLicenseHere() {
        guard canSubmit, isActivating == false else {
            return
        }

        isActivating = true
        activationMessage = nil

        Task {
            let result = await licenseController.transferActivation(licenseKey: licenseKey)
            activationMessage = result.message
            isActivating = false

            if result.isSuccess {
                activationConflict = nil
                try? await Task.sleep(for: .milliseconds(500))
                close()
            }
        }
    }

    private func formattedDeviceDate(_ string: String) -> String {
        let isoWithFractionalSeconds = ISO8601DateFormatter()
        isoWithFractionalSeconds.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let iso = ISO8601DateFormatter()
        let date = isoWithFractionalSeconds.date(from: string) ?? iso.date(from: string)

        guard let date else {
            return string
        }

        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

#Preview {
    LicenseKeyWindowView(licenseController: StarBarLicenseController(), close: {})
}
