import Foundation

/// The handful of values that belong to *your* build of Cactus rather than to
/// the app itself.
///
/// This is the only Swift file with values you're expected to edit before
/// shipping. Identifiers Xcode needs at build time — bundle IDs, the App
/// Group, the development team — live in `project.yml` instead, each marked
/// `CHANGE ME`.
enum AppConfiguration {

    /// CHANGE ME — where the home-screen quick action writes to. Empty means
    /// no support address: the action is a no-op, which is why it ships
    /// commented out in `Cactus/Info.plist`. Fill this in, then uncomment it.
    static let supportEmail = ""

    /// Must stay identical to `UIApplicationShortcutItemType` in
    /// `Cactus/Info.plist` — iOS matches the two by string.
    static let contactShortcutType = "com.example.cactus.contactUs"

    /// Nil while no support address is set, which leaves the quick action
    /// doing nothing rather than opening a broken `mailto:`.
    static var supportMailURL: URL? {
        guard !supportEmail.isEmpty else { return nil }
        let subject = Copy.contactSubject
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "mailto:\(supportEmail)?subject=\(subject)")
    }
}
