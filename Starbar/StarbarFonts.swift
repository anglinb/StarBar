import CoreText
import Foundation
import SwiftUI

enum StarbarFonts {
    static let regularName = "NeoDIN-Regular"
    static let boldName = "NeoDIN-Bold"
    static let monoName = "RobotoMono"

    static func registerBundledFonts() {
        ["NeoDIN-Regular", "NeoDIN-Bold", "RobotoMono"].forEach { name in
            guard let url = Bundle.main.url(forResource: name, withExtension: name == "RobotoMono" ? "ttf" : "otf") else {
                return
            }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static func regular(_ size: CGFloat) -> Font {
        .custom(regularName, size: size)
    }

    static func bold(_ size: CGFloat) -> Font {
        .custom(boldName, size: size)
    }

    static func mono(_ size: CGFloat) -> Font {
        .custom(monoName, size: size)
    }
}
