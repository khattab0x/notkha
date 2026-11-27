import Foundation
import UserNotifications

/// Small helper behind the "Notifications" switch in App Settings.
enum LocalNotifier {
    static let key = "settings.notifications"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }

    /// "all" (default) or "favorites" — chosen in Settings → Notifications.
    static let scopeKey = "settings.notifications.scope"

    static var favoritesOnly: Bool {
        UserDefaults.standard.string(forKey: scopeKey) == "favorites"
    }

    /// Whether a notification about `app` should be delivered right now.
    static func shouldNotify(about app: RepoApp?) -> Bool {
        guard isEnabled else { return false }
        guard favoritesOnly else { return true }
        guard let app else { return false }
        let raw = UserDefaults.standard.string(forKey: "favorites.ids") ?? ""
        return Favorites.ids(raw).contains(app.favoriteKey)
    }

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func postIfEnabled(title: String, body: String, app: RepoApp? = nil) {
        guard shouldNotify(about: app) else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        )
        UNUserNotificationCenter.current().add(request)
    }
}
