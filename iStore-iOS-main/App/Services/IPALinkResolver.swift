import Foundation

/// One downloadable IPA found behind a link.
struct IPALinkCandidate: Identifiable, Equatable, Sendable {
    let name: String
    let url: URL
    let size: Int64?
    var id: String { url.absoluteString }
}

enum IPALinkResolution: Sendable {
    /// A single file: download it right away.
    case direct(IPALinkCandidate)
    /// A GitHub release with several IPA files: let the user pick one.
    case choices([IPALinkCandidate])
}

enum IPALinkError: Error {
    /// The text is not a usable web address.
    case invalidURL
    /// The GitHub project / release has no `.ipa` file attached.
    case noIPAFound
    /// GitHub refused the request (too many requests in a short time).
    case rateLimited
    /// Project / release does not exist or is private.
    case notFound
}

/// Turns what the user pasted into something `ImportDownloader` can download.
///
/// Supported links:
///  - a direct file link (`https://site.com/App.ipa`, GitHub `releases/download/...`)
///  - a GitHub project (`github.com/user/repo`) -> its latest release IPA
///  - a GitHub releases page (`.../releases`, `.../releases/latest`)
///  - a GitHub release (`.../releases/tag/v1.0`)
///  - a GitHub file page (`.../blob/main/App.ipa`) -> its raw file
enum IPALinkResolver {

    // MARK: Normalizing

    /// Accepts links pasted without `https://` too. Returns nil when the text
    /// cannot be a web address.
    static func normalize(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text) ?? text
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)
            .flatMap({ URL(string: $0) }),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, host.contains(".")
        else { return nil }
        return url
    }

    // MARK: Resolving

    static func resolve(_ url: URL) async throws -> IPALinkResolution {
        guard let host = url.host?.lowercased(),
              host == "github.com" || host == "www.github.com"
        else {
            return .direct(direct(url))
        }

        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count >= 2 else { throw IPALinkError.invalidURL }
        let owner = parts[0]
        var repo = parts[1]
        if repo.hasSuffix(".git") { repo = String(repo.dropLast(4)) }
        let rest = Array(parts.dropFirst(2))

        // Already a file: releases/download/<tag>/<file> or raw/<ref>/<file>.
        if rest.count >= 2, rest[0] == "releases", rest[1] == "download" {
            return .direct(direct(url))
        }
        if rest.first == "raw" {
            return .direct(direct(url))
        }
        // github.com/o/r/blob/<ref>/<path> -> raw.githubusercontent.com/o/r/<ref>/<path>
        if rest.count >= 3, rest[0] == "blob" {
            let path = rest.dropFirst().joined(separator: "/")
            if let raw = URL(string: "https://raw.githubusercontent.com/\(owner)/\(repo)/\(path)") {
                return .direct(direct(raw))
            }
            throw IPALinkError.invalidURL
        }

        // A specific release.
        if rest.count >= 3, rest[0] == "releases", rest[1] == "tag" {
            let tag = rest.dropFirst(2).joined(separator: "/")
            let release = try await fetchRelease(path: "repos/\(owner)/\(repo)/releases/tags/\(tag)")
            return try pick(from: [release])
        }

        // Project root / releases / releases/latest: newest release with an IPA.
        let releases = try await fetchReleases(owner: owner, repo: repo)
        return try pick(from: releases)
    }

    // MARK: Helpers

    private static func direct(_ url: URL) -> IPALinkCandidate {
        var name = url.lastPathComponent
        if name.isEmpty || name == "/" { name = url.host ?? "app" }
        let lowered = name.lowercased()
        if !(lowered.hasSuffix(".ipa") || lowered.hasSuffix(".zip")) { name += ".ipa" }
        return IPALinkCandidate(name: name, url: url, size: nil)
    }

    /// First release (newest first) that has at least one `.ipa` attached.
    private static func pick(from releases: [GitHubRelease]) throws -> IPALinkResolution {
        for release in releases where !release.draft {
            let ipas = release.assets
                .filter { $0.name.lowercased().hasSuffix(".ipa") }
                .compactMap { asset -> IPALinkCandidate? in
                    guard let url = URL(string: asset.browser_download_url) else { return nil }
                    return IPALinkCandidate(name: asset.name, url: url, size: asset.size)
                }
            if ipas.count == 1 { return .direct(ipas[0]) }
            if ipas.count > 1 { return .choices(ipas) }
        }
        throw IPALinkError.noIPAFound
    }

    private static func fetchReleases(owner: String, repo: String) async throws -> [GitHubRelease] {
        let data = try await request(path: "repos/\(owner)/\(repo)/releases?per_page=15")
        guard let list = try? JSONDecoder().decode([GitHubRelease].self, from: data) else {
            throw IPALinkError.noIPAFound
        }
        return list
    }

    private static func fetchRelease(path: String) async throws -> GitHubRelease {
        let data = try await request(path: path)
        guard let release = try? JSONDecoder().decode(GitHubRelease.self, from: data) else {
            throw IPALinkError.noIPAFound
        }
        return release
    }

    private static func request(path: String) async throws -> Data {
        guard let url = URL(string: "https://api.github.com/" + path) else {
            throw IPALinkError.invalidURL
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("iStore-iOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: return data
        case 403, 429: throw IPALinkError.rateLimited
        case 404: throw IPALinkError.notFound
        default: throw URLError(.badServerResponse)
        }
    }
}

// MARK: - GitHub API models (only what we need)

private struct GitHubRelease: Decodable {
    let draft: Bool
    let assets: [GitHubAsset]

    private enum CodingKeys: String, CodingKey { case draft, assets }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        draft = (try? c.decode(Bool.self, forKey: .draft)) ?? false
        assets = (try? c.decode([GitHubAsset].self, forKey: .assets)) ?? []
    }
}

private struct GitHubAsset: Decodable {
    let name: String
    let browser_download_url: String
    let size: Int64?
}
