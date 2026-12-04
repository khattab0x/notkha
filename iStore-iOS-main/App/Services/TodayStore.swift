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
    let app: RepoApp

    var id: String { app.id }

    private enum CodingKeys: String, CodingKey {
        case title, subtitle, badge, bannerURL, bannerAsset, gradient, height, app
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

/// Loads the local app library (`apps.json`, bundled inside the app).
@MainActor
final class TodayStore: ObservableObject {
    @Published private(set) var cards: [TodayCard] = []
    private var didLoad = false

    func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        reload()
    }

    func reload() {
        guard let url = Bundle.main.url(forResource: "apps", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let feed = try? JSONDecoder().decode(TodayFeed.self, from: data) else {
            cards = []
            return
        }
        cards = feed.cards
    }
}
