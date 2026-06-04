import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    var body: some View {
        Form {
            AppLifecycleSettings()

            SoftwareUpdateSettings()

            MenuBarDisplayConfigurator()

            #if DEBUG
            if StarBarAppSettings.allowsDebugDemoModeSettings {
                DebugDemoModeSettings()
            }
            #endif

            AppInfoSettings()
        }
        .padding(24)
        .frame(width: 460)
    }
}

private struct AppLifecycleSettings: View {
    @State private var launchesAtStartup = SMAppService.mainApp.status == .enabled
    @State private var launchAtStartupError: String?

    var body: some View {
        Section("App") {
            Toggle("Launch at startup", isOn: launchAtStartupBinding)

            Button("Quit StarBar", role: .destructive) {
                NSApp.terminate(nil)
            }

            if let launchAtStartupError {
                Text(launchAtStartupError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear {
            refreshLaunchAtStartupState()
        }
    }

    private var launchAtStartupBinding: Binding<Bool> {
        Binding {
            launchesAtStartup
        } set: { newValue in
            setLaunchAtStartup(newValue)
        }
    }

    private func setLaunchAtStartup(_ isEnabled: Bool) {
        do {
            if isEnabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchesAtStartup = SMAppService.mainApp.status == .enabled
            launchAtStartupError = nil
        } catch {
            refreshLaunchAtStartupState()
            launchAtStartupError = error.localizedDescription
        }
    }

    private func refreshLaunchAtStartupState() {
        launchesAtStartup = SMAppService.mainApp.status == .enabled
    }
}

private struct SoftwareUpdateSettings: View {
    @State private var state: UpdateCheckState = .idle
    private let checker = StarBarUpdateChecker()

    var body: some View {
        Section("Updates") {
            switch state {
            case .idle:
                Text("Check GitHub Releases for a newer public build.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .checking:
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Checking GitHub Releases...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            case .upToDate:
                Text("StarBar is up to date.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case let .available(release):
                UpdateAvailableView(release: release)
            case let .failed(message):
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button(updateButtonTitle, action: checkForUpdates)
                    .disabled(state.isChecking)

                Button("View Releases") {
                    NSWorkspace.shared.open(StarBarAppSettings.releasesURL)
                }
            }
        }
    }

    private var updateButtonTitle: String {
        state.isChecking ? "Checking..." : "Check for Updates"
    }

    private func checkForUpdates() {
        state = .checking

        Task {
            do {
                let result = try await checker.checkForUpdates()
                await MainActor.run {
                    switch result {
                    case .upToDate:
                        state = .upToDate
                    case let .updateAvailable(release):
                        state = .available(release)
                    }
                }
            } catch {
                await MainActor.run {
                    state = .failed(error.localizedDescription)
                }
            }
        }
    }
}

private struct UpdateAvailableView: View {
    var release: StarBarRelease

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent("Available", value: release.version)

            Text(release.name)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)

            Text(release.releaseNotes)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .lineLimit(8)
                .fixedSize(horizontal: false, vertical: true)

            Button("Download Update") {
                NSWorkspace.shared.open(release.downloadURL)
            }
        }
    }
}

private enum UpdateCheckState {
    case idle
    case checking
    case upToDate
    case available(StarBarRelease)
    case failed(String)

    var isChecking: Bool {
        if case .checking = self {
            return true
        }

        return false
    }
}

private struct AppInfoSettings: View {
    var body: some View {
        Section("About") {
            LabeledContent("Version", value: AppInfo.version)
            LabeledContent("Build Number", value: AppInfo.buildNumber)
            LabeledContent("Bundle ID", value: AppInfo.bundleIdentifier)
            LabeledContent("Mode", value: "Menu bar only")
        }
    }
}

#if DEBUG
private struct DebugDemoModeSettings: View {
    @State private var isDemoModeEnabled = StarBarAppSettings.isDemoModeEnabled
    @State private var isRealAccessUnlockedForTesting = StarBarAppSettings.isRealAccessUnlockedForTesting

    var body: some View {
        Section("Debug") {
            Toggle("Force Real Access", isOn: realAccessBinding)
            Toggle("Demo Mode", isOn: demoModeBinding)
                .disabled(isRealAccessUnlockedForTesting)
        }
        .onReceive(NotificationCenter.default.publisher(for: StarBarAppSettings.demoModeDidChangeNotification)) { notification in
            isDemoModeEnabled = notification.userInfo?["isDemoModeEnabled"] as? Bool ?? StarBarAppSettings.isDemoModeEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: StarBarAppSettings.forceRealAccessDidChangeNotification)) { notification in
            isRealAccessUnlockedForTesting = notification.userInfo?["isRealAccessUnlockedForTesting"] as? Bool ?? StarBarAppSettings.isRealAccessUnlockedForTesting
            isDemoModeEnabled = StarBarAppSettings.isDemoModeEnabled
        }
    }

    private var demoModeBinding: Binding<Bool> {
        Binding(
            get: {
                isDemoModeEnabled
            },
            set: { newValue in
                isDemoModeEnabled = newValue
                StarBarAppSettings.isDemoModeEnabled = newValue
            }
        )
    }

    private var realAccessBinding: Binding<Bool> {
        Binding(
            get: {
                isRealAccessUnlockedForTesting
            },
            set: { newValue in
                isRealAccessUnlockedForTesting = newValue
                StarBarAppSettings.isRealAccessUnlockedForTesting = newValue
                isDemoModeEnabled = StarBarAppSettings.isDemoModeEnabled
            }
        )
    }
}
#endif

#Preview {
    SettingsView()
}
