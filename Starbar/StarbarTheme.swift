import SwiftUI

enum StarbarTheme {
    static let background = Color.black
    static let surface = Color(red: 0.07, green: 0.07, blue: 0.07)
    static let elevated = Color(red: 0.10, green: 0.10, blue: 0.10)
    static let divider = Color.white.opacity(0.08)
    static let border = Color.white.opacity(0.10)
    static let primaryText = Color.white
    static let secondaryText = Color.white.opacity(0.62)
    static let muted = Color.white.opacity(0.38)
    static let accent = Color(red: 0.84, green: 0.55, blue: 0.22)
    static let success = Color(red: 0.36, green: 0.78, blue: 0.50)
    static let warning = Color(red: 0.84, green: 0.55, blue: 0.22)
    static let danger = Color(red: 0.93, green: 0.32, blue: 0.32)
}

enum StarbarTypography {
    static let headerTitle = StarbarFonts.bold(17)
    static let headerSubtitle = StarbarFonts.regular(12)
    static let sectionLabel = StarbarFonts.bold(12)

    static let heroTitle = StarbarFonts.bold(19)
    static let body = StarbarFonts.regular(15)
    static let rowTitle = StarbarFonts.bold(17)
    static let rowDetail = StarbarFonts.regular(13)

    static let metricTitle = StarbarFonts.bold(13)
    static let cardTitle = StarbarFonts.bold(17)
    static let metricValue = StarbarFonts.bold(32)
    static let metricUnit = StarbarFonts.bold(15)
    static let metricCaption = StarbarFonts.regular(12)

    static let eventTime = StarbarFonts.regular(13)
    static let eventTitle = StarbarFonts.regular(15)
    static let eventBadge = StarbarFonts.bold(12)

    static let chip = StarbarFonts.bold(12)
    static let tinyLabel = StarbarFonts.regular(10)
    static let tinyValue = StarbarFonts.bold(12)

    static let buttonTitle = StarbarFonts.bold(15)
    static let searchPlaceholder = StarbarFonts.regular(15)
}
