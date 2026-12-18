import Foundation
import UIKit

// MARK: - Persisted repository record

/// A user-added app source (AltStore-style). Only the URL + a display name are
/// persisted; the fetched catalog is kept in memory and re-fetched on demand.
struct Repository: Codable, Identifiable, Equatable, Hashable {
    let id: UUID
    let url: URL
    var name: String
    let addedAt: Date

    init(id: UUID = UUID(), url: URL, name: String, addedAt: Date = .now) {
        self.id = id
        self.url = url
        self.name = name
        self.addedAt = addedAt
    }
}

// MARK: - AltStore source JSON (lenient)

/// A decoded AltStore/SideStore source. Decoding is deliberately forgiving: one
/// malformed app entry is skipped rather than failing the whole feed, and every
/// non-essential field is optional — this is untrusted data off the network.
struct RepoSource: Codable, Equatable, Sendable {
    let name: String?
    let identifier: String?
    let iconURL: URL?
    let apps: [RepoApp]

    private enum CodingKeys: String, CodingKey { case name, identifier, iconURL, apps }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try? c.decodeIfPresent(String.self, forKey: .name)
        identifier = try? c.decodeIfPresent(String.self, forKey: .identifier)
        iconURL = LenientDecode.url(c, .iconURL)
        // Skip individual bad entries instead of nuking the entire list.
        let raw = (try? c.decode([FailableApp].self, forKey: .apps)) ?? []
        apps = raw.compactMap(\.value)
    }

    /// Wrapper so a single un-decodable app doesn't fail the whole array.
    private struct FailableApp: Decodable {
        let value: RepoApp?
        init(from decoder: Decoder) throws { value = try? RepoApp(from: decoder) }
    }
}

/// A published version in a source catalog. Keeping the complete version list
/// lets the UI explain update history while the existing download path still
/// uses the same first-version fields as before.
struct RepoVersion: Codable, Equatable, Identifiable, Sendable {
    let version: String?
    let downloadURL: URL?
    let size: Int64?
    /// Release date string as published by the source (ISO-8601 or yyyy-MM-dd).
    let date: String?

    var id: String {
        "\(version ?? "")|\(downloadURL?.absoluteString ?? "")"
    }

    init(version: String?, downloadURL: URL?, size: Int64?, date: String? = nil) {
        self.version = version
        self.downloadURL = downloadURL
        self.size = size
        self.date = date
    }

    private enum CodingKeys: String, CodingKey { case version, downloadURL, size, date }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try? c.decodeIfPresent(String.self, forKey: .version)
        downloadURL = LenientDecode.url(c, .downloadURL)
        size = LenientDecode.int64(c, .size)
        date = try? c.decodeIfPresent(String.self, forKey: .date)
    }
}

/// One app in a source. Handles both the flat v1 shape (`version`,
/// `downloadURL`, `size` at the top level) and the newer v2 shape where those
/// live in a `versions` array — the first version still drives downloads.
struct RepoApp: Codable, Identifiable, Equatable, Sendable {
    let name: String
    let bundleIdentifier: String
    let developerName: String?
    let localizedDescription: String?
    let category: String?
    let iconURL: URL?
    /// Optional wide banner shown on top of the detail page (Ksign apps).
    let bannerURL: URL?
    let urlSchemes: [String]
    let screenshotURLs: [URL]
    /// iPad screenshots, when the source lists them separately (AltStore v2 `screenshots.ipad`).
    let ipadScreenshotURLs: [URL]
    let version: String?
    let downloadURL: URL?
    let size: Int64?
    let versionDate: String?
    let versions: [RepoVersion]

    var id: String { bundleIdentifier.isEmpty ? name : bundleIdentifier }

    /// When the current version was released, if the source says so.
    var updatedDate: Date? {
        RepoDateParser.parse(versions.first?.date ?? versionDate)
    }

    private enum CodingKeys: String, CodingKey {
        case name, bundleIdentifier, developerName, localizedDescription, category
        case iconURL, urlSchemes, urlScheme, screenshotURLs, ipadScreenshotURLs, screenshots, version, downloadURL, size, versions, versionDate
        case bannerURL, headerURL, headerImageURL
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Untitled"
        bundleIdentifier = (try? c.decodeIfPresent(String.self, forKey: .bundleIdentifier)) ?? ""
        developerName = try? c.decodeIfPresent(String.self, forKey: .developerName)
        localizedDescription = try? c.decodeIfPresent(String.self, forKey: .localizedDescription)
        category = try? c.decodeIfPresent(String.self, forKey: .category)
        iconURL = LenientDecode.url(c, .iconURL)
        bannerURL = LenientDecode.url(c, .bannerURL)
            ?? LenientDecode.url(c, .headerURL)
            ?? LenientDecode.url(c, .headerImageURL)
        var decodedSchemes = (try? c.decodeIfPresent([String].self, forKey: .urlSchemes)) ?? []
        if let singleScheme = try? c.decode(String.self, forKey: .urlScheme) {
            decodedSchemes.append(singleScheme)
        }
        urlSchemes = decodedSchemes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
            .reduce(into: [String]()) { result, scheme in
                if !result.contains(scheme) { result.append(scheme) }
            }

        // Screenshot fields are messy in the wild: ["url"], [{"imageURL": ...}],
        // {"iphone": [...], "ipad": [...]}, or even a string such as "['url', 'url']".
        // Pull every image link out, whatever the shape.
        let primaryShots = (try? c.decodeIfPresent(LooseJSON.self, forKey: .screenshotURLs))?.deviceSplit
        let listedShots = (try? c.decodeIfPresent(LooseJSON.self, forKey: .screenshots))?.deviceSplit
        let savedPadShots = (try? c.decodeIfPresent(LooseJSON.self, forKey: .ipadScreenshotURLs))?.urls ?? []
        screenshotURLs = LooseJSON.unique((primaryShots?.phone ?? []) + (listedShots?.phone ?? []))
        ipadScreenshotURLs = LooseJSON.unique(savedPadShots + (primaryShots?.pad ?? []) + (listedShots?.pad ?? []))

        let flatVersion = try? c.decodeIfPresent(String.self, forKey: .version)
        let flatURL = LenientDecode.url(c, .downloadURL)
        let flatSize = LenientDecode.int64(c, .size)
        let flatDate = try? c.decodeIfPresent(String.self, forKey: .versionDate)
        let decodedVersions = (try? c.decodeIfPresent([RepoVersion].self, forKey: .versions)) ?? []
        var uniqueVersions: [RepoVersion] = []
        var seenVersionIDs = Set<String>()
        for candidate in decodedVersions where seenVersionIDs.insert(candidate.id).inserted {
            uniqueVersions.append(candidate)
        }
        let first = uniqueVersions.first
        versions = uniqueVersions.isEmpty && (flatVersion != nil || flatURL != nil || flatSize != nil)
            ? [RepoVersion(version: flatVersion, downloadURL: flatURL, size: flatSize, date: flatDate)]
            : uniqueVersions
        version = flatVersion ?? first?.version
        downloadURL = flatURL ?? first?.downloadURL
        size = flatSize ?? first?.size
        versionDate = flatDate ?? first?.date
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(bundleIdentifier, forKey: .bundleIdentifier)
        try c.encodeIfPresent(developerName, forKey: .developerName)
        try c.encodeIfPresent(localizedDescription, forKey: .localizedDescription)
        try c.encodeIfPresent(category, forKey: .category)
        try c.encodeIfPresent(iconURL?.absoluteString, forKey: .iconURL)
        try c.encodeIfPresent(bannerURL?.absoluteString, forKey: .bannerURL)
        try c.encode(urlSchemes, forKey: .urlSchemes)
        try c.encode(screenshotURLs.map(\.absoluteString), forKey: .screenshotURLs)
        try c.encode(ipadScreenshotURLs.map(\.absoluteString), forKey: .ipadScreenshotURLs)
        try c.encodeIfPresent(version, forKey: .version)
        try c.encodeIfPresent(downloadURL?.absoluteString, forKey: .downloadURL)
        try c.encodeIfPresent(size, forKey: .size)
        try c.encodeIfPresent(versionDate, forKey: .versionDate)
        try c.encode(versions, forKey: .versions)
    }
}

/// Any JSON value, decoded without failing. Used for screenshot fields whose
/// shape differs from source to source.
private enum LooseJSON: Decodable {
    case string(String)
    case array([LooseJSON])
    case object([String: LooseJSON])
    case other

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let text = try? c.decode(String.self) {
            self = .string(text)
        } else if let items = try? c.decode([LooseJSON].self) {
            self = .array(items)
        } else if let fields = try? c.decode([String: LooseJSON].self) {
            self = .object(fields)
        } else {
            self = .other
        }
    }

    /// Every http(s) link inside this value, in order.
    var urls: [URL] {
        switch self {
        case .string(let text):
            return Self.extractURLs(text)
        case .array(let items):
            return items.flatMap(\.urls)
        case .object(let fields):
            // A single screenshot object: use its image link key.
            for key in ["imageURL", "imageUrl", "url", "image", "src"] {
                if let found = fields[key]?.urls, !found.isEmpty { return found }
            }
            return []
        case .other:
            return []
        }
    }

    /// Splits `{"iphone": [...], "ipad": [...]}`; anything else is iPhone.
    var deviceSplit: (phone: [URL], pad: [URL]) {
        if case .object(let fields) = self {
            let lowered = Dictionary(fields.map { ($0.key.lowercased(), $0.value) },
                                     uniquingKeysWith: { first, _ in first })
            if lowered["iphone"] != nil || lowered["ipad"] != nil {
                return (lowered["iphone"]?.urls ?? [], lowered["ipad"]?.urls ?? [])
            }
        }
        return (urls, [])
    }

    static func unique(_ urls: [URL]) -> [URL] {
        var seen = Set<URL>()
        return urls.filter { seen.insert($0).inserted }
    }

    private static func extractURLs(_ text: String) -> [URL] {
        guard let regex = try? NSRegularExpression(pattern: #"https?://[^\s'"<>\\\]\[,]+"#) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).flatMap { URL(string: String(text[$0])) }
        }
    }
}

/// URLs and numbers in real-world feeds are inconsistent (bad URL strings,
/// sizes as strings). Decode them without throwing so one odd value can't sink
/// the whole parse.
private enum LenientDecode {
    static func url<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> URL? {
        guard let s = try? c.decodeIfPresent(String.self, forKey: key) else { return nil }
        return URL(string: s)
    }
    static func int64<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> Int64? {
        if let n = try? c.decodeIfPresent(Int64.self, forKey: key) { return n }
        if let s = try? c.decodeIfPresent(String.self, forKey: key) { return Int64(s) }
        return nil
    }
}

// MARK: - Store

/// Remembers added repositories on-device (Application Support), fetches their
/// AltStore JSON catalogs, and downloads an app's IPA into the container. A
/// completed download is surfaced via `pendingIPA` for the silent installer to adopt.
@MainActor
final class RepositoryStore: ObservableObject {
    @Published private(set) var repositories: [Repository] = []

    /// Built-in category sources (Jailbreak Apps / iQ Tools). They are fetched like
    /// any other source but never listed in the Sources screen.
    static let hiddenSourceURLs: Set<String> = [
        "https://raw.githubusercontent.com/khattab0x/Ksignipa/refs/heads/main/iq.json",
        "https://raw.githubusercontent.com/khattab0x/Ksignipa/refs/heads/main/jailbreak.json",
        "https://raw.githubusercontent.com/khattab0x/Ksignipa/refs/heads/main/games.json"
    ]

    /// Sources the user added themselves (what the Sources screen shows).
    var visibleRepositories: [Repository] {
        repositories.filter { !Self.hiddenSourceURLs.contains($0.url.absoluteString) }
    }

    /// Last successfully fetched catalog per repository (in memory only).
    @Published var catalog: [UUID: RepoSource] = [:]
    @Published var fetchError: [UUID: String] = [:]
    @Published var loadingRepoID: UUID?
    @Published private(set) var catalogCacheLoaded = false

    /// Bundle id of the app currently downloading, if any.
    @Published var activeDownloadID: String?
    /// 0...1 progress of the download in `activeDownloadID` (0 = unknown yet).
    @Published var downloadFraction: Double = 0
    /// Estimated seconds left: nil = unknown yet, 0 = download finished.
    @Published var remainingSeconds: Int?
    private var countdownTask: Task<Void, Never>?
    /// Remains active from GET through signing and the iOS install handoff.
    @Published var activeInstallID: String?
    /// 0...1 counter shown on the Install button (download + signing).
    @Published var ringProgress: Double = 0
    private var ringTask: Task<Void, Never>?
    @Published var downloadError: String?
    @Published var installError: String?
    /// Source apps that have reached the iOS installer. The UI verifies this
    /// state when Open is tapped and clears it if iOS cannot open the app.
    @Published private(set) var installedAppIDs: Set<String>
    @Published private(set) var installedVersions: [String: String]
    @Published var pendingAppID: String?
    @Published var pendingAppName: String?
    /// True only when the user explicitly requested a separately signed copy.
    @Published var pendingInstallAsAdditionalCopy = false
    /// Optional name / bundle ID typed in the "Customize" sheet for a repeated copy.
    @Published var pendingCustomName: String?
    @Published var pendingCustomBundleID: String?
    /// Icon picked in the Customize App sheet; applied when the copy is signed.
    @Published var pendingCustomIconURL: URL?

    /// Set when a download finishes — the silent installer observes this and loads it.
    @Published var pendingIPA: URL?

    private let indexURL: URL
    private let cacheURL: URL
    let downloadsDir: URL
    private var installWatchdogTask: Task<Void, Never>?

    private struct Index: Codable { var repositories: [Repository] = [] }
    private let repositoriesDefaultsKey = "istore.repositories.index"

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        indexURL = base.appendingPathComponent("repositories.json")
        cacheURL = base.appendingPathComponent("repository-catalog-cache.json")
        downloadsDir = base.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
        installedAppIDs = Set(UserDefaults.standard.stringArray(forKey: "istore.installed-app-ids") ?? [])
        installedVersions = UserDefaults.standard.dictionary(forKey: "istore.installed-app-versions") as? [String: String] ?? [:]
        load()
        seedDefaultRepositories()
        Task { @MainActor [weak self] in
            await self?.loadCatalogCache()
        }
        #if DEBUG
        RepoSource._selfTest()
        #endif
    }

    // MARK: Default sources

    /// Deleted sources: also removed from devices that already saved them.
    private static let removedSourceURLs: Set<String> = [
        "https://repository.apptesters.org",
        "https://bit.ly/quantumsource-min",
        "https://appstore.sidelix.vip/repos/esign.php",
        "https://taurine.app/altstore/taurinestore.json",
        "https://theodyssey.dev/altstore/odysseysource.json",
        "https://provenance-emu.com/apps.json",
        "https://flyinghead.github.io/flycast-builds/altstore.json",
        "https://altstore.oatmealdome.me",
        "https://9ani.app/api/altstore"
    ]

    private func seedDefaultRepositories() {
        let defaults: [(String, String)] = [
            ("https://raw.githubusercontent.com/AbdTench/SwiftSource/refs/heads/main/My%20Source", "Cinemana")
        ]
        let migrationKey = "sources.two-only.migrated"
        if !UserDefaults.standard.bool(forKey: migrationKey) {
            repositories.removeAll()
            for (rawURL, name) in defaults {
                if let url = URL(string: rawURL) {
                    repositories.append(Repository(url: url, name: name))
                }
            }
            UserDefaults.standard.set(true, forKey: migrationKey)
            save()
            return
        }
        var changed = false
        let sourceCountBeforeCleanup = repositories.count
        repositories.removeAll { repo in
            repo.name == "FastSign" ||
            repo.name == "Alan's Gigantic Repo" ||
            repo.url.absoluteString == "https://fastsign.dev/repo.json" ||
            Self.removedSourceURLs.contains(repo.url.absoluteString)
        }
        changed = repositories.count != sourceCountBeforeCleanup
        for (rawURL, name) in defaults {
            guard let url = URL(string: rawURL),
                  !repositories.contains(where: { $0.url == url }) else { continue }
            repositories.append(Repository(url: url, name: name))
            changed = true
        }
        if changed { save() }
    }

    // MARK: Repo list

    enum AddError: LocalizedError {
        case invalidURL, duplicate
        var errorDescription: String? {
            switch self {
            case .invalidURL: return "Enter a valid http(s) repository URL."
            case .duplicate: return "That repository is already added."
            }
        }
    }

    @discardableResult
    func add(urlString: String) -> Result<Repository, AddError> {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return .failure(.invalidURL)
        }
        guard !repositories.contains(where: { $0.url == url }) else {
            return .failure(.duplicate)
        }
        let repo = Repository(url: url, name: url.host ?? trimmed)
        repositories.append(repo)
        save()
        return .success(repo)
    }

    func remove(_ repo: Repository) {
        repositories.removeAll { $0.id == repo.id }
        catalog[repo.id] = nil
        fetchError[repo.id] = nil
        save()
    }

    // MARK: Networking

    func refresh(_ repo: Repository) async {
        loadingRepoID = repo.id
        fetchError[repo.id] = nil
        defer { if loadingRepoID == repo.id { loadingRepoID = nil } }
        do {
            var req = URLRequest(url: repo.url)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.timeoutInterval = 120
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
                fetchError[repo.id] = "The repository server returned an error."
                return
            }
            let source = try await Task.detached(priority: .utility) {
                try JSONDecoder().decode(RepoSource.self, from: data)
            }.value
            let previousApps = catalog[repo.id]?.apps
            catalog[repo.id] = source
            saveCatalogCache()
            // Only compare against a catalog we already had, so the very
            // first load of a source never floods the user with "new app" alerts.
            if let previousApps {
                // Only the built-in category sources (Jailbreak Apps / iQ Tools)
                // produce notifications (bell + phone). Sources the user adds
                // himself stay silent. Today cards are handled by TodayStore.
                announceChanges(old: previousApps, new: source.apps,
                                isCategorySource: Self.hiddenSourceURLs.contains(repo.url.absoluteString))
            }
            // Adopt the source's own display name once we know it.
            if let name = source.name, !name.isEmpty,
               let i = repositories.firstIndex(where: { $0.id == repo.id }),
               repositories[i].name != name {
                repositories[i].name = name
                save()
            }
        } catch {
            fetchError[repo.id] = error.localizedDescription
        }
    }

    /// Posts "app added" / "app updated" notifications (each one respects its
    /// own switch in Settings → Notifications).
    private func announceChanges(old: [RepoApp], new: [RepoApp], isCategorySource: Bool) {
        let oldByKey = Dictionary(old.map { ($0.favoriteKey, $0) }, uniquingKeysWith: { first, _ in first })
        var added: [RepoApp] = []
        var updated: [RepoApp] = []
        for app in new {
            guard let before = oldByKey[app.favoriteKey] else {
                added.append(app)
                continue
            }
            if let version = app.version, !version.isEmpty, version != before.version {
                updated.append(app)
            }
        }
        // Sources the user added himself never notify (neither added nor updated).
        guard isCategorySource else { return }

        let english = UserDefaults.standard.string(forKey: "app.language") == "en"

        // Every new / updated app also goes into the in-app feed that the bell
        // button in the Apps tab opens (one row per app, with its icon).
        NotificationFeed.shared.record(added: added, updated: updated)

        do {
            if added.count > 3 {
                LocalNotifier.postIfEnabled(
                    title: "Ksign",
                    body: english ? "\(added.count) new apps were added." : "تمت إضافة \(added.count) تطبيقات جديدة.",
                    kind: .appAdded
                )
            } else {
                for app in added {
                    LocalNotifier.postIfEnabled(
                        title: app.name,
                        body: english ? "New app added." : "تمت إضافة تطبيق جديد.",
                        app: app,
                        kind: .appAdded
                    )
                }
            }
        }

        if updated.count > 3 {
            LocalNotifier.postIfEnabled(
                title: "Ksign",
                body: english ? "\(updated.count) apps were updated." : "تم تحديث \(updated.count) تطبيقات.",
                kind: .appUpdated
            )
        } else {
            for app in updated {
                LocalNotifier.postIfEnabled(
                    title: app.name,
                    body: english
                        ? "Updated to version \(app.version ?? "")."
                        : "تم التحديث إلى الإصدار \(app.version ?? "").",
                    app: app,
                    kind: .appUpdated
                )
            }
        }
    }

    private func startRing(_ appID: String) {
        ringTask?.cancel()
        ringProgress = 0.02
        ringTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 50_000_000)
                guard !Task.isCancelled, let self, self.activeInstallID == appID else { return }
                if self.activeDownloadID == appID {
                    // The download fills up to 80%.
                    let target = self.downloadFraction * 0.8
                    if target > self.ringProgress {
                        self.ringProgress = min(self.ringProgress + 0.03, target)
                    } else if self.downloadFraction == 0, self.ringProgress < 0.15 {
                        // Server sent no file size yet: show it is still alive.
                        self.ringProgress += 0.0005
                    }
                } else if self.ringProgress < 0.95 {
                    // Signing reports no progress: creep towards 95%.
                    self.ringProgress += (0.95 - self.ringProgress) * 0.015
                }
            }
        }
    }

    /// Fills the ring to 100% and keeps it visible briefly, so the iOS
    /// install prompt only appears after the counter is complete.
    func finishRing() async {
        ringTask?.cancel()
        while ringProgress < 1 {
            ringProgress = min(ringProgress + 0.02, 1)
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try? await Task.sleep(nanoseconds: 800_000_000)
    }

    func beginInstallAttempt(_ appID: String) {
        startRing(appID)
        installWatchdogTask?.cancel()
        activeInstallID = appID
        installError = nil
        installWatchdogTask = Task { @MainActor [weak self] in
            do {
                // No attempt should permanently disable every GET button after
                // a broken download, signing run, or iOS handoff.
                try await Task.sleep(nanoseconds: 5 * 60 * 1_000_000_000)
            } catch {
                return
            }
            guard let self, self.activeInstallID == appID else { return }
            self.installError = "The installation timed out. Please try again."
            self.activeInstallID = nil
            self.activeDownloadID = nil
            self.pendingIPA = nil
            self.pendingAppID = nil
            self.pendingAppName = nil
            self.pendingInstallAsAdditionalCopy = false
            self.pendingCustomName = nil
            self.pendingCustomBundleID = nil
            self.pendingCustomIconURL = nil
            self.installWatchdogTask = nil
        }
    }

    func completeInstallAttempt(_ appID: String?, error: String? = nil) {
        if let error, !error.isEmpty {
            installError = error
            InstallKeepAlive.shared.stop()
        }
        if activeInstallID == appID {
            activeInstallID = nil
            activeDownloadID = nil
            pendingIPA = nil
            pendingAppID = nil
            pendingAppName = nil
            pendingInstallAsAdditionalCopy = false
            pendingCustomName = nil
            pendingCustomBundleID = nil
            pendingCustomIconURL = nil
            installWatchdogTask?.cancel()
            installWatchdogTask = nil
        }
    }

    func cancelInstallAttempt(_ appID: String) {
        guard activeInstallID == appID else { return }
        InstallKeepAlive.shared.stop()
        activeInstallID = nil
        activeDownloadID = nil
        pendingAppID = nil
        pendingAppName = nil
        pendingInstallAsAdditionalCopy = false
        pendingCustomName = nil
        pendingCustomBundleID = nil
        pendingCustomIconURL = nil
        pendingIPA = nil
        installError = nil
        installWatchdogTask?.cancel()
        installWatchdogTask = nil
    }

    /// Removes only IPAs downloaded by the repository flow. Files selected by
    /// the user from another location are never touched.
    func removeDownloadedIPA(_ url: URL) {
        let downloadsPath = downloadsDir.standardizedFileURL.path
        let filePath = url.standardizedFileURL.path
        guard filePath.hasPrefix(downloadsPath + "/") else { return }
        try? FileManager.default.removeItem(at: url)
    }

    func markInstalled(_ appID: String, version: String? = nil) {
        installedAppIDs.insert(appID)
        if let version, !version.isEmpty {
            installedVersions[appID] = version
        }
        UserDefaults.standard.set(Array(installedAppIDs), forKey: "istore.installed-app-ids")
        UserDefaults.standard.set(installedVersions, forKey: "istore.installed-app-versions")
    }

    func clearInstalled(_ appID: String) {
        installedAppIDs.remove(appID)
        installedVersions.removeValue(forKey: appID)
        UserDefaults.standard.set(Array(installedAppIDs), forKey: "istore.installed-app-ids")
        UserDefaults.standard.set(installedVersions, forKey: "istore.installed-app-versions")
    }

    func isUpdateAvailable(for app: RepoApp) -> Bool {
        guard installedAppIDs.contains(app.id),
              let installed = installedVersions[app.id],
              let latest = app.version,
              !installed.isEmpty, !latest.isEmpty else { return false }
        return compareVersions(latest, installed) == .orderedDescending
    }

    private func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = lhs.split(separator: ".").map { Int($0.filter("0123456789".contains)) ?? 0 }
        let right = rhs.split(separator: ".").map { Int($0.filter("0123456789".contains)) ?? 0 }
        for index in 0..<max(left.count, right.count) {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a < b ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    /// Honors the "Cellular" switch in App Settings (on by default).
    /// A fresh session per attempt avoids re-using a stale keep-alive connection
    /// (a common cause of "The network connection was lost") and waits for the
    /// network to come back instead of failing immediately.
    private static func downloadConfiguration() -> URLSessionConfiguration {
        let allowed = UserDefaults.standard.object(forKey: "settings.allowCellular") as? Bool ?? true
        let configuration = URLSessionConfiguration.default
        configuration.allowsCellularAccess = allowed
        // Fail with a message instead of waiting silently.
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 60 * 60
        configuration.httpShouldUsePipelining = false
        configuration.httpAdditionalHeaders = [
            "Accept": "*/*",
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
        ]
        return configuration
    }

    private static let transientDownloadErrors: Set<URLError.Code> = [
        .networkConnectionLost, .timedOut, .notConnectedToInternet,
        .cannotConnectToHost, .dnsLookupFailed, .cannotFindHost
    ]

    /// Retries transient network failures (up to 3 attempts) before giving up.
    private static func downloadWithRetry(_ request: URLRequest,
                                          progress: (@Sendable (Double) -> Void)? = nil) async throws -> (URL, URLResponse) {
        let maxAttempts = 3
        for attempt in 1...maxAttempts {
            // A session delegate is needed: the async download API does not
            // report progress reliably, which left the counter frozen.
            do {
                return try await ImportDownloader().download(
                    request,
                    configuration: downloadConfiguration(),
                    progress: progress ?? { _ in })
            } catch let error as URLError {
                guard transientDownloadErrors.contains(error.code),
                      attempt < maxAttempts,
                      !Task.isCancelled else { throw error }
                try await Task.sleep(nanoseconds: UInt64(attempt) * 1_500_000_000)
            }
        }
        throw URLError(.networkConnectionLost)
    }

    private static func friendlyDownloadMessage(_ error: Error) -> String {
        let code = UserDefaults.standard.string(forKey: "app.language") ?? ""
        let arabic = AppLanguage.usesArabicScript(code)
        guard let urlError = error as? URLError else { return error.localizedDescription }
        switch urlError.code {
        case .networkConnectionLost:
            return arabic
                ? "انقطع الاتصال أثناء تنزيل التطبيق. تأكد من الإنترنت وابقَ داخل التطبيق ثم أعد المحاولة. إذا تكرر ذلك فقد تكون المشكلة من سيرفر المصدر."
                : "The connection dropped while downloading. Check your internet, stay in the app and try again. If it keeps happening, the source's server may be the problem."
        case .notConnectedToInternet:
            return arabic ? "لا يوجد اتصال بالإنترنت." : "You are not connected to the internet."
        case .timedOut:
            return arabic ? "انتهت مهلة التنزيل. حاول مرة أخرى." : "The download timed out. Please try again."
        default:
            return error.localizedDescription
        }
    }

    func download(
        _ app: RepoApp,
        asAdditionalCopy: Bool = false,
        customName: String? = nil,
        customBundleID: String? = nil,
        customIconURL: URL? = nil
    ) async {
        guard let url = app.downloadURL else {
            downloadError = "This app has no download URL."
            return
        }
        activeDownloadID = app.id
        downloadFraction = 0
        remainingSeconds = nil
        countdownTask?.cancel()
        let startedAt = Date()
        // Rough time to sign and prepare the file, from the app size.
        let prepareSeconds = app.size.map { 2 + Int($0 / 40_000_000) } ?? 5
        beginInstallAttempt(app.id)
        pendingAppID = app.id
        pendingAppName = app.name
        pendingInstallAsAdditionalCopy = asAdditionalCopy
        pendingCustomName = customName
        pendingCustomBundleID = customBundleID
        pendingCustomIconURL = customIconURL
        downloadError = nil

        // Keep downloading if the user leaves the app or the screen locks: a plain
        // URLSession task is suspended in the background and the connection drops.
        var backgroundTask: UIBackgroundTaskIdentifier = .invalid
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "istore.download") {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
        InstallKeepAlive.shared.start()
        var downloadSucceeded = false
        defer {
            if activeDownloadID == app.id { activeDownloadID = nil }
            downloadFraction = 0
            if backgroundTask != .invalid {
                UIApplication.shared.endBackgroundTask(backgroundTask)
                backgroundTask = .invalid
            }
            // On success the signing/install flow takes over the keep-alive.
            if !downloadSucceeded { InstallKeepAlive.shared.stop() }
        }
        do {
            // Streams to a temp file — safe for large IPAs (no full in-memory load).
            var request = URLRequest(url: url)
            request.timeoutInterval = 60
            let (tempURL, resp) = try await Self.downloadWithRetry(request, progress: { [weak self] fraction in
                Task { @MainActor in
                    guard let self, self.activeDownloadID == app.id else { return }
                    self.downloadFraction = fraction
                    let elapsed = Date().timeIntervalSince(startedAt)
                    if elapsed > 1, fraction > 0.02 {
                        self.remainingSeconds = prepareSeconds + max(1, Int((elapsed * (1 - fraction) / fraction).rounded(.up)))
                    }
                }
            })
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
                let message = "Download failed — the server returned an error."
                downloadError = message
                completeInstallAttempt(app.id, error: message)
                return
            }
            // Never reuse the previous path: iOS can still be reading the old
            // served IPA while the user retries after deleting the app. A unique
            // destination also guarantees pendingIPA emits a new value.
            let baseName = (Self.ipaName(for: app) as NSString).deletingPathExtension
            let destination = downloadsDir.appendingPathComponent(
                "\(baseName)-\(UUID().uuidString).ipa"
            )
            // A cross-volume move can become a large copy. Keep it away from
            // the main actor so the app remains responsive when downloads end.
            try await Task.detached(priority: .utility) {
                let fileManager = FileManager.default
                try? fileManager.removeItem(at: destination)
                try fileManager.moveItem(at: tempURL, to: destination)
            }.value
            // Stop was pressed while downloading: don't sign or install.
            guard activeInstallID == app.id else {
                try? FileManager.default.removeItem(at: destination)
                return
            }
            downloadSucceeded = true
            activeDownloadID = nil
            remainingSeconds = prepareSeconds
            // Count down while signing; hold at 1 until the iOS prompt.
            countdownTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    guard !Task.isCancelled, let self, self.activeInstallID == app.id,
                          let left = self.remainingSeconds, left > 1 else { return }
                    self.remainingSeconds = left - 1
                }
            }
            pendingIPA = destination
            LocalNotifier.postIfEnabled(
                title: app.name,
                body: UserDefaults.standard.string(forKey: "app.language") == "en"
                    ? "Download finished."
                    : "اكتمل التنزيل.",
                app: app
            )
        } catch {
            let message = Self.friendlyDownloadMessage(error)
            downloadError = message
            completeInstallAttempt(app.id, error: message)
        }
    }

    /// A safe on-disk filename like `AppName-1.2.3.ipa`.
    private static func ipaName(for app: RepoApp) -> String {
        let base = app.name.isEmpty ? app.id : app.name
        let stem = base.components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: "-")
        let version = app.version.map { "-\($0)" } ?? ""
        return "\(stem)\(version).ipa"
    }

    // MARK: Persistence

    private func loadCatalogCache() async {
        let sourceURL = cacheURL
        let cached: [UUID: RepoSource]? = await Task.detached(priority: .utility) {
            guard let data = try? Data(contentsOf: sourceURL) else { return nil }
            return try? JSONDecoder().decode([UUID: RepoSource].self, from: data)
        }.value
        if let cached {
            for repo in repositories {
                if let source = cached[repo.id] {
                    catalog[repo.id] = source
                }
            }
        }
        catalogCacheLoaded = true
    }

    private func saveCatalogCache() {
        let snapshot = catalog
        let destination = cacheURL
        Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: destination, options: .atomic)
        }
    }

    private func load() {
        let fileData = try? Data(contentsOf: indexURL)
        let backupData = UserDefaults.standard.data(forKey: repositoriesDefaultsKey)
        if let data = fileData, let index = try? JSONDecoder().decode(Index.self, from: data) {
            repositories = index.repositories
        } else if let backupData,
                  let index = try? JSONDecoder().decode(Index.self, from: backupData) {
            repositories = index.repositories
        }
    }

    private func save() {
        let index = Index(repositories: repositories)
        if let data = try? JSONEncoder().encode(index) {
            // Keep a small preferences backup as well as the Application Support
            // file. This prevents user-added sources disappearing when iOS delays
            // or rejects a protected-file write during app backgrounding/refresh.
            UserDefaults.standard.set(data, forKey: repositoriesDefaultsKey)
            try? data.write(to: indexURL, options: [.atomic])
        }
    }
}

#if DEBUG
extension RepoSource {
    /// Smallest check that fails if the lenient decoder breaks — decodes both the
    /// flat (v1) and versioned (v2) AltStore shapes. Called once at debug launch.
    static func _selfTest() {
        guard let flat = """
        {"name":"Flat","apps":[{"name":"A","bundleIdentifier":"com.a",
        "version":"1.0","downloadURL":"https://e.com/a.ipa","size":123}]}
        """.data(using: .utf8),
        let versioned = """
        {"name":"V2","apps":[{"name":"B","bundleIdentifier":"com.b","versions":[
        {"version":"2.0","downloadURL":"https://e.com/b.ipa","size":"456"}]}]}
        """.data(using: .utf8),
        let f = try? JSONDecoder().decode(RepoSource.self, from: flat),
        let v = try? JSONDecoder().decode(RepoSource.self, from: versioned)
        else { return }
        assert(f.apps.first?.downloadURL?.absoluteString == "https://e.com/a.ipa")
        assert(f.apps.first?.size == 123)
        assert(f.apps.first?.versions.count == 1)
        assert(v.apps.first?.version == "2.0")
        assert(v.apps.first?.downloadURL?.absoluteString == "https://e.com/b.ipa")
        assert(v.apps.first?.size == 456)
        assert(v.apps.first?.versions.count == 1)
    }
}
#endif

/// Parses the loosely formatted release dates found in AltStore-style feeds.
enum RepoDateParser {
    static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: raw) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: raw) { return d }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd", "yyyy/MM/dd", "MM/dd/yyyy"] {
            formatter.dateFormat = format
            if let d = formatter.date(from: raw) { return d }
        }
        return nil
    }
}

/// Reports download progress (0...1) for the async `download(for:delegate:)` call.
private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void

    init(_ onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress(min(1, max(0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))))
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        // The async API hands the finished file to the caller; nothing to do here.
    }
}
