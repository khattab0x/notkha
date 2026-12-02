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

    /// Notification types shown in Settings → Notifications → Notification Types.
    enum Kind {
        case general, appAdded, appUpdated, news
    }

    static let appAddedKey = "settings.notifications.appAdded"
    static let appUpdatedKey = "settings.notifications.appUpdated"
    static let newsKey = "settings.notifications.news"

    static func isTypeEnabled(_ kind: Kind) -> Bool {
        let key: String
        switch kind {
        case .general: return true
        case .appAdded: key = appAddedKey
        case .appUpdated: key = appUpdatedKey
        case .news: key = newsKey
        }
        return UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }

    /// Whether a notification about `app` should be delivered right now.
    static func shouldNotify(about app: RepoApp?, kind: Kind = .general) -> Bool {
        guard isEnabled, isTypeEnabled(kind) else { return false }
        guard favoritesOnly else { return true }
        guard let app else { return false }
        let raw = UserDefaults.standard.string(forKey: "favorites.ids") ?? ""
        return Favorites.ids(raw).contains(app.favoriteKey)
    }

    static func requestPermission(completion: (() -> Void)? = nil) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
            DispatchQueue.main.async { completion?() }
        }
    }

    /// Whether iOS itself allows this app to show notifications
    /// (not-yet-asked counts as allowed so the first switch-on looks right).
    static func fetchSystemAllowed(_ completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let allowed: Bool
            switch settings.authorizationStatus {
            case .denied: allowed = false
            default: allowed = true
            }
            DispatchQueue.main.async { completion(allowed) }
        }
    }

    static func postIfEnabled(title: String, body: String, app: RepoApp? = nil, kind: Kind = .general) {
        guard shouldNotify(about: app, kind: kind) else { return }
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
