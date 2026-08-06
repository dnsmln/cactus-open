import ManagedSettings
import ManagedSettingsUI
import UIKit

class ShieldConfigurationExtension: ShieldConfigurationDataSource {

    // MARK: - Overrides

    // Tokens are optional in the ManagedSettings API — iOS can hand us an
    // Application/WebDomain/ActivityCategory without one. A missing token must
    // never crash the extension mid-render (the user would see a broken block
    // screen), so each override falls back to the generic branded shield with
    // the "<name> is blocked." subtitle instead of force-unwrapping.

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        // Cactus must never be lockable out of itself: if iOS is asking us to
        // shield our own app, capture the token (the app can't mint it),
        // exempt it, and rewrite the shield. This frame renders blank; the
        // next open goes straight through.
        if CactusSelfProtection.captureIfSelf(application) {
            return ShieldConfiguration()
        }
        guard let token = application.token else {
            return buildConfiguration(for: application.localizedDisplayName, matching: { _ in false })
        }
        return buildConfiguration(for: application.localizedDisplayName, matching: { $0.selection.applicationTokens.contains(token) })
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        if CactusSelfProtection.captureIfSelf(application) {
            return ShieldConfiguration()
        }
        guard let token = category.token else {
            return buildConfiguration(for: application.localizedDisplayName, matching: { _ in false })
        }
        return buildConfiguration(for: application.localizedDisplayName, matching: { $0.selection.categoryTokens.contains(token) })
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        guard let token = webDomain.token else {
            return buildConfiguration(for: webDomain.domain, matching: { _ in false })
        }
        return buildConfiguration(for: webDomain.domain, matching: { $0.selection.webDomainTokens.contains(token) })
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        guard let token = category.token else {
            return buildConfiguration(for: webDomain.domain, matching: { _ in false })
        }
        return buildConfiguration(for: webDomain.domain, matching: { $0.selection.categoryTokens.contains(token) })
    }

    // MARK: - Branding

    // One design for every shield.

    /// Tint laid over the blurred snapshot of the blocked app.
    ///
    /// This is `Color.c000` (16/16/16) from the main app, but at **alpha < 1**.
    /// The alpha is the whole trick: `backgroundBlurStyle` below already frosts
    /// the app behind the shield, but an *opaque* fill would paint straight over
    /// that frost and flatten it into a solid dark rectangle (which is what the
    /// old `alpha: 1` value did). Dropping to ~0.5 lets the blurred app show
    /// through as translucent frosted glass while the dark tint keeps the white
    /// title/subtitle legible over bright content.
    ///
    /// Knob: 0.0 = pure blur, no darkening (most see-through); 1.0 = solid,
    /// blur invisible (old behaviour). ~0.4–0.6 reads as "blocked" yet glassy.
    private static let background = UIColor(red: 16/255, green: 16/255, blue: 16/255, alpha: 0.5)

    /// Matches Color.c075 in the main app (167/167/167). Unused while the
    /// shield has no subtitle — it's the colour to give one if you add it back.
    private static let secondary = UIColor(red: 167/255, green: 167/255, blue: 167/255, alpha: 1)

    /// The lock glyph, rendered crisp.
    ///
    /// `UIImage(systemName:)` with no configuration comes out at the default
    /// text point size (~17pt). The shield then scales that small bitmap up to
    /// fill its icon slot, which is what made the lock look soft/pixelated.
    /// Generating the symbol at a generous point size means the system only ever
    /// has to *downscale* it, so the edges stay sharp. SF Symbols are vector, so
    /// asking for a larger point size costs nothing in fidelity.
    ///
    /// (Swapping in a brand mark instead of the lock: load it from an SVG
    /// imageset with `preserves-vector-representation` rather than a PNG, or
    /// it upscales and pixelates at this size.)
    private static let icon: UIImage? = {
        let config = UIImage.SymbolConfiguration(pointSize: 48, weight: .semibold)
        return UIImage(systemName: "lock.fill", withConfiguration: config)?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
    }()

    private func buildConfiguration(for name: String?, matching predicate: (CactusRule) -> Bool) -> ShieldConfiguration {
        let appLabel = (name?.isEmpty == false) ? name! : Copy.Shield.unknownAppLabel
        // Find the specific active rule that is blocking this app/website.
        // No fallback to an arbitrary rule: if none matches the predicate,
        // show the generic "is blocked." line rather than another rule's
        // (possibly wrong) unlock time.
        let activeRule = AppGroupStore.shared.loadRules()
            .filter { $0.isCurrentlyActive }
            .first(where: predicate)
        let description = activeRule?.availableAgainDescription
            .map { Copy.Shield.availability(appLabel, $0) }
            ?? Copy.Shield.blocked(appLabel)

        // `.systemUltraThinMaterialDark` is the most translucent of the dark
        // materials, so paired with the semi-transparent tint above the blocked
        // app reads through as frosted glass. Step up to `.systemThinMaterialDark`
        // or `.systemMaterialDark` for progressively more opaque frost.
        //
        // ADD YOUR OWN — the shield has two text slots and this uses one. The
        // shipping app put a short line of its own in the title and pushed the
        // "<app> is blocked." status down to the subtitle; here the status is
        // the whole shield. Put a line back in `title` and move `description`
        // to `subtitle` if you have something to say.
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: Self.background,
            icon: Self.icon,
            title: ShieldConfiguration.Label(text: description, color: .white),
            subtitle: nil,
            primaryButtonLabel: ShieldConfiguration.Label(text: Copy.Shield.closeButton, color: Self.background),
            primaryButtonBackgroundColor: .white,
            secondaryButtonLabel: nil
        )
    }
}
