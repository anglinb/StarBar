import SwiftUI

struct SettingsView: View {
    var body: some View {
        Form {
            MenuBarDisplayConfigurator()

            LabeledContent("Bundle ID", value: AppInfo.bundleIdentifier)
            LabeledContent("Mode", value: "Menu bar only")
        }
        .padding(24)
        .frame(width: 420)
    }
}

#Preview {
    SettingsView()
}
