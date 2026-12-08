import Foundation

/// Download counter shown on the app detail page (stat "التحميلات").
///
/// There is no database yet, so `count(for:)` returns nil and the page shows "—".
/// When you add your database, only fill the two functions below:
/// the detail page already calls them.
enum AppDownloadsService {

    /// Total installs of this app (use `app.bundleIdentifier` as the key).
    /// Return nil when the number is unknown.
    static func count(for app: RepoApp) async -> Int? {
        // TODO(database): read the counter of `app.bundleIdentifier` and return it.
        return nil
    }

    /// Called when the user taps Install on the detail page.
    /// Increase the counter in your database here.
    static func recordInstall(for app: RepoApp) async {
        // TODO(database): increment the counter of `app.bundleIdentifier`.
    }
}
