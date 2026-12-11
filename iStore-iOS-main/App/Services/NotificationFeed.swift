import Foundation
import SwiftUI

/// One row of the in-app notification feed (bell button in the Apps tab).
struct FeedNotification: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case appAdded
        case appUpdated
    }

    let id: UUID
    let kind: Kind
    let appName: String
    /// `RepoApp.favoriteKey` - used to find the app again when a row is tapped.
    let appKey: String
    let iconURL: URL?
    let version: String?
    let date: Date
    var isRead: Bool

    init(
        id: UUID = UUID(),
        kind: Kind,
        appName: String,
        appKey: String,
        iconURL: URL?,
        version: String?,
        date: Date = .now,
        isRead: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.appName = appName
        self.appKey = appKey
        self.iconURL = iconURL
        self.version = version
        self.date = date
        self.isRead = isRead
    }
}

/// Persistent list behind the bell button. `RepositoryStore` adds an entry
/// whenever a refreshed source contains a new app or a new app version, and
/// the bell shows the number of unread entries as a red badge.
@MainActor
final class NotificationFeed: ObservableObject {
    static let shared = NotificationFeed()

    private static let storageKey = "notifications.feed.v1"
    private static let maxItems = 100
    /// A notification disappears 7 days after it first appeared.
    static let lifetime: TimeInterval = 7 * 24 * 60 * 60

    @Published private(set) var items: [FeedNotification] = []

    var unreadCount: Int { items.lazy.filter { !$0.isRead }.count }

    private init() {
        load()
        pruneExpired()
        // Also clean up whenever the app comes back to the foreground, so the
        // bell badge never counts notifications that are already 7 days old.
        NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.pruneExpired() }
        }
    }

    /// Removes every notification older than 7 days (counted from `date`,
    /// the moment it was added). Safe to call as often as needed.
    func pruneExpired(now: Date = .now) {
        let kept = items.filter { now.timeIntervalSince($0.date) < Self.lifetime }
        guard kept.count != items.count else { return }
        items = kept
        save()
    }

    /// Adds entries for apps that appeared in a source or got a new version.
    /// Each kind respects its own switch in Settings -> Notifications.
    func record(added: [RepoApp], updated: [RepoApp]) {
        var fresh: [FeedNotification] = []

        for app in added where LocalNotifier.shouldNotify(about: app, kind: .appAdded) {
            fresh.append(FeedNotification(
                kind: .appAdded,
                appName: app.name,
                appKey: app.favoriteKey,
                iconURL: app.iconURL,
                version: app.version
            ))
        }
        for app in updated where LocalNotifier.shouldNotify(about: app, kind: .appUpdated) {
            fresh.append(FeedNotification(
                kind: .appUpdated,
                appName: app.name,
                appKey: app.favoriteKey,
                iconURL: app.iconURL,
                version: app.version
            ))
        }
        guard !fresh.isEmpty else { return }

        items = Array((fresh.reversed() + items).prefix(Self.maxItems))
        pruneExpired()
        save()
    }

    func markAllRead() {
        guard items.contains(where: { !$0.isRead }) else { return }
        for index in items.indices { items[index].isRead = true }
        save()
    }

    func remove(_ item: FeedNotification) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        items = []
        save()
    }

    // MARK: Persistence

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([FeedNotification].self, from: data)
        else { return }
        items = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}
