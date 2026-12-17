import SwiftUI
import AppKit

/// A provider's name with its logo in front, for the provider pickers (the AI
/// Models page, the action editor). The onboarding guide's provider buttons use
/// `icon` alone.
///
/// The logos are in `Assets.xcassets/ProviderLogos`, named `ProviderLogo-<id>`:
/// the services' marks from Lobe Icons (github.com/lobehub/lobe-icons, MIT), the
/// bird from Magpie's own app icon, and slider lines for "Custom". Each sits on a
/// white rounded tile, so a coloured mark stays visible on a menu's blue
/// highlight and in dark mode. They are 16 points square, the size of a menu
/// item's image (a menu draws an image at its own size).
struct ProviderLabel: View {
    let provider: String

    var body: some View {
        Label {
            Text(LLMConfig.displayName(provider))
        } icon: {
            Self.icon(provider)
        }
    }

    /// The logo; a provider added later without one gets "Custom"'s.
    ///
    /// Sadoyo's bundle carries no QDuo asset catalog (the Lobe Icons marks stay
    /// in QDuo), so the lookup answers with an SF Symbol when the mark is not in
    /// the bundle: the row keeps an icon, and nothing is fetched or drawn blank.
    static func icon(_ provider: String) -> Image {
        let name = "ProviderLogo-\(provider)"
        if NSImage(named: name) != nil { return Image(name) }
        if NSImage(named: "ProviderLogo-custom") != nil { return Image("ProviderLogo-custom") }
        return Image(systemName: "sparkles")
    }
}
