import Foundation

/// One card on the Today page. Decoded from the bundled `apps.json`.
/// The `app` block uses the same keys as an AltStore source app, so it is
/// installed through the exact same path as the Apps tab.
struct TodayCard: Identifiable, Decodable, Sendable {
    let title: String
    let subtitle: String?
    let badge: String?
    let bannerURL: URL?
    /// Name of an image inside Assets.xcassets (optional, used before bannerURL).
    let bannerAsset: String?
    /// Two hex colors shown behind / instead of the banner image.
    let gradient: [String]
    let height: Double
    /// Optional hex color (e.g. "8A4B6B") for the card frame and the badge.
    let borderColor: String?
    let app: RepoApp

    var id: String { app.id }

    private enum CodingKeys: String, CodingKey {
        case title, subtitle, badge, bannerURL, bannerAsset, gradient, height, borderColor, app
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedApp = try c.decode(RepoApp.self, forKey: .app)
        app = decodedApp
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? decodedApp.name
        subtitle = try? c.decodeIfPresent(String.self, forKey: .subtitle)
        badge = try? c.decodeIfPresent(String.self, forKey: .badge)
        bannerAsset = try? c.decodeIfPresent(String.self, forKey: .bannerAsset)
        if let raw = try? c.decodeIfPresent(String.self, forKey: .bannerURL) {
            bannerURL = URL(string: raw)
        } else {
            bannerURL = nil
        }
        gradient = (try? c.decodeIfPresent([String].self, forKey: .gradient)) ?? []
        height = (try? c.decodeIfPresent(Double.self, forKey: .height)) ?? 440
        borderColor = try? c.decodeIfPresent(String.self, forKey: .borderColor)
    }
}

struct TodayFeed: Decodable, Sendable {
    let cards: [TodayCard]

    private enum CodingKeys: String, CodingKey { case cards }

    /// One broken card is skipped instead of failing the whole file.
    private struct FailableCard: Decodable {
        let value: TodayCard?
        init(from decoder: Decoder) throws { value = try? TodayCard(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = (try? c.decode([FailableCard].self, forKey: .cards)) ?? []
        cards = raw.compactMap(\.value)
    }
}

/// Loads the Today cards ONLY from the remote `apps.json` on GitHub.
/// The cached copy and the bundled copy are never shown.
@MainActor
final class TodayStore: ObservableObject {
    static let remoteFeedURL = URL(string: "https://raw.githubusercontent.com/khattab0x/TodayStore/main/apps.json")

    @Published private(set) var cards: [TodayCard] = []
    @Published private(set) var isRefreshing = false
    private var didLoad = false

    /// Only used internally (e.g. so a bell row can open its app). Never displayed on the Today page.
    private var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("today-apps.json")
    }

    func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        reload()
    }

    func reload() {
        Task { await fetchRemote() }
    }

    /// Pull-to-refresh / refresh button: always re-downloads the latest
    /// `apps.json` from GitHub and waits until it finishes.
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await fetchRemote()
    }

    private func fetchRemote() async {
        guard let base = Self.remoteFeedURL else { return }
        // A changing query value defeats GitHub's raw-file cache.
        var url = base
        if var components = URLComponents(url: base, resolvingAgainstBaseURL: false) {
            components.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]
            url = components.url ?? base
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let feed = Self.decode(data), !feed.cards.isEmpty else { return }
        cards = feed.cards
        try? data.write(to: cacheURL, options: .atomic)
        announceNewCards(feed.cards)
    }

    private static let seenKey = "today.seenCardIDs.v1"

    /// Apps of the last downloaded Today feed (lets a bell row open its app).
    static func cachedApps() -> [RepoApp] {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("today-apps.json")
        guard let data = try? Data(contentsOf: url), let feed = decode(data) else { return [] }
        return feed.cards.map(\.app)
    }

    /// Phone notification for every card that was not in the Today feed before.
    /// The first run only remembers the current cards, so nothing is announced then.
    private func announceNewCards(_ newCards: [TodayCard]) {
        let defaults = UserDefaults.standard
        let ids = newCards.map(\.id)
        guard let saved = defaults.stringArray(forKey: Self.seenKey) else {
            defaults.set(ids, forKey: Self.seenKey)
            return
        }
        let seen = Set(saved)
        let fresh = newCards.filter { !seen.contains($0.id) }
        defaults.set(Array(seen.union(ids)), forKey: Self.seenKey)
        guard !fresh.isEmpty else { return }

        // Bell button in the Apps tab.
        NotificationFeed.shared.record(added: fresh.map(\.app), updated: [])

        let english = defaults.string(forKey: "app.language") == "en"
        if fresh.count > 3 {
            LocalNotifier.postIfEnabled(
                title: "Ksign",
                body: english ? "\(fresh.count) new apps were added." : "تمت إضافة \(fresh.count) تطبيقات جديدة.",
                kind: .appAdded
            )
        } else {
            for card in fresh {
                LocalNotifier.postIfEnabled(
                    title: card.app.name,
                    body: english ? "New app added." : "تمت إضافة تطبيق جديد.",
                    app: card.app,
                    kind: .appAdded
                )
            }
        }
    }

    private static func decode(_ data: Data) -> TodayFeed? {
        try? JSONDecoder().decode(TodayFeed.self, from: data)
    }
}
