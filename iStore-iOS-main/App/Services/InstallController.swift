import Foundation
import SwiftUI
import UIKit

/// Owns the semi-local OTA install flow (local HTTP IPA + remote HTTPS
/// plist via `api.palera.in`). Opens `itms-services` directly for a seamless
/// install prompt (1.0 behaviour); Safari is the fallback only.
@MainActor
final class InstallController: ObservableObject {
    @Published var installServer: LocalInstallServer?
    @Published var installStatus = "" {
        didSet {
            guard installStatus.hasPrefix("Install failed") else { return }
            dismissSheet()
            TopBannerCenter.shared.show(installStatus)
        }
    }

    /// Drives the glass install card (`InstallSheetOverlay`).
    @Published var sheet: InstallSheetState?

    private var progressTask: Task<Void, Never>?
    private var progressTarget = 0.0
    private var progressStep = 0.05

    private var installTask: Task<Void, Never>?
    private var installGeneration = UUID()

    /// Called when the currently served IPA has been fully downloaded.
    var onDelivered: (() -> Void)?

    func install(ipa: URL, bundleId: String, version: String, title: String = "iStore",
                 iconURL: URL? = nil,
                 showsCard: Bool = true) {
        // The glass card belongs to the Signing screen only.
        if showsCard {
            presentSheet(ipa: ipa, title: title, version: version, bundleId: bundleId, iconURL: iconURL)
        } else {
            dismissSheet()
        }
        installTask?.cancel()
        installServer?.stop()
        installServer = nil

        let generation = UUID()
        installGeneration = generation
        installStatus = "Starting install server…"

        // Keep the app (and its local server) alive while the iOS installer
        // downloads. A background task alone only buys ~30 seconds; silent
        // audio playback holds the `audio` background mode for large IPAs.
        var bgTask: UIBackgroundTaskIdentifier = .invalid
        bgTask = UIApplication.shared.beginBackgroundTask(withName: "forgesign.install") {
            UIApplication.shared.endBackgroundTask(bgTask)
            bgTask = .invalid
        }
        InstallKeepAlive.shared.start()

        installTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if bgTask != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTask)
                    bgTask = .invalid
                }
                if self.installGeneration == generation {
                    self.installTask = nil
                }
            }
            do {
                guard self.installGeneration == generation, !Task.isCancelled else { return }
                let server = LocalInstallServer()
                _ = try await server.start(ipa: ipa, bundleId: bundleId,
                                           bundleVersion: version,
                                           title: title)
                guard self.installGeneration == generation, !Task.isCancelled else {
                    server.stop()
                    return
                }
                installServer = server
                server.onIPAProgress = { @Sendable [weak self] sent in
                    Task { @MainActor [weak self] in
                        guard let self, self.installGeneration == generation,
                              self.sheet?.phase != .done else { return }
                        // The download only starts after the user accepts.
                        self.sheet?.phase = .installing
                        self.progressTarget = max(self.progressTarget, 0.5 + 0.4 * sent)
                    }
                }
                    server.onIPADelivered = { [weak self] in
                        Task { @MainActor in
                            guard let self, self.installGeneration == generation else { return }
                            CleanupManager.shared.markIPAForPostInstallDeletion(ipa)
                            self.installStatus = "IPA delivered. Installing… accept the iOS prompt if shown."
                            InstallKeepAlive.shared.stop()
                            self.finishSheet(ipa: ipa)
                            self.onDelivered?()
                    }
                }

                // Confirm the local IPA endpoint answers before handing off. Retry
                // briefly (the listener may not be accepting yet) and never abort a
                // healthy install over one transient loopback error such as
                // "The network connection was lost".
                let health = URL(string: "\(server.installBaseURL)/health")!
                var healthRequest = URLRequest(url: health)
                healthRequest.timeoutInterval = 5
                healthRequest.cachePolicy = .reloadIgnoringLocalCacheData
                let healthConfig = URLSessionConfiguration.ephemeral
                healthConfig.timeoutIntervalForRequest = 5
                let healthSession = URLSession(configuration: healthConfig)
                for _ in 1...3 {
                    if let result = try? await healthSession.data(for: healthRequest),
                       (result.1 as? HTTPURLResponse)?.statusCode == 200 {
                        break
                    }
                    guard self.installGeneration == generation, !Task.isCancelled else {
                        healthSession.invalidateAndCancel()
                        server.stop()
                        return
                    }
                    try? await Task.sleep(nanoseconds: 300_000_000)
                }
                healthSession.finishTasksAndInvalidate()

                // Do not fetch the remote plist here before opening the handoff.
                // That duplicated the request iOS immediately makes itself and
                // added avoidable latency before the install prompt appeared.
                // Validate the URL shape locally, then let iOS resolve it once.
                guard URL(string: server.remoteManifestURL) != nil else {
                    throw NSError(domain: "forgesign.install", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "Bad remote manifest URL."])
                }

                // With the card on screen, the iOS prompt appears at 50%.
                if showsCard {
                    while let card = self.sheet, card.progress < 0.5 {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                        guard self.installGeneration == generation, !Task.isCancelled else {
                            server.stop()
                            return
                        }
                    }
                    // The card was closed before reaching 50%: cancel.
                    guard self.sheet != nil else {
                        server.stop()
                        self.installServer = nil
                        InstallKeepAlive.shared.stop()
                        return
                    }
                }

                // Open itms-services after the local endpoint is ready.
                // iOS resolves the trusted remote HTTPS manifest itself; Safari is
                // only a fallback if the direct open is gated.
                // iOS refuses to open the installer from the background:
                // wait until the user is back.
                while UIApplication.shared.applicationState == .background {
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    guard self.installGeneration == generation, !Task.isCancelled else {
                        server.stop()
                        return
                    }
                }
                guard let itmsURL = URL(string: server.itmsServicesURL) else {
                    throw NSError(domain: "forgesign.install", code: 4,
                                  userInfo: [NSLocalizedDescriptionKey: "Bad itms-services URL."])
                }
                installStatus = "Triggering installer…"
                UIApplication.shared.open(itmsURL) { [weak self] opened in
                    Task { @MainActor in
                        guard let self else { return }
                        if opened {
                            self.installStatus = "Install prompted. Accept the iOS dialog and keep the app open."
                            if !showsCard {
                                let languageCode = UserDefaults.standard.string(forKey: "app.language") ?? AppLanguage.english.rawValue
                                TopBannerCenter.shared.show(
                                    AppLanguage.usesArabicScript(languageCode) ? "اضغط موافق للتثبيت." : "Tap Install to continue.",
                                    autoHide: 8
                                )
                            }
                        } else {
                            self.installStatus = "Direct open gated — opening Safari install page…"
                            if let page = URL(string: "\(server.installBaseURL)/install") {
                                UIApplication.shared.open(page) { [weak self] pageOpened in
                                    guard !pageOpened else { return }
                                    Task { @MainActor in
                                        guard let self, self.installGeneration == generation else { return }
                                        self.installStatus = "Install failed: iOS could not open the installation page."
                                        self.installServer?.stop()
                                        self.installServer = nil
                                        InstallKeepAlive.shared.stop()
                                    }
                                }
                            } else {
                                self.installStatus = "Install failed: iOS could not open the installation page."
                                self.installServer?.stop()
                                self.installServer = nil
                                InstallKeepAlive.shared.stop()
                            }
                        }
                    }
                }

                try? await Task.sleep(nanoseconds: 30 * 60 * 1_000_000_000)
                guard self.installGeneration == generation, !Task.isCancelled else { return }
            } catch {
                guard self.installGeneration == generation, !Task.isCancelled else { return }
                installStatus = "Install failed: \(error.localizedDescription)"
                installServer?.stop()
                installServer = nil
                InstallKeepAlive.shared.stop()
            }
        }
    }

    // MARK: - Install card

    func dismissSheet() {
        progressTask?.cancel()
        progressTask = nil
        sheet = nil
    }

    private func presentSheet(ipa: URL, title: String, version: String, bundleId: String, iconURL: URL?) {
        progressTask?.cancel()
        // Read the icon now: the file may be cleaned up during the install.
        sheet = InstallSheetState(title: title, version: version, bundleId: bundleId,
                                  icon: iconURL.flatMap { UIImage(contentsOfFile: $0.path) })
        // Counts to 50% at a speed that depends on the app size (1–8 s),
        // then waits there for the user to accept the iOS prompt.
        let bytes = (try? ipa.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let seconds = min(1 + Double(bytes) / 200_000_000, 8)
        progressTarget = 0.5
        progressStep = 0.5 / (seconds / 0.03)
        progressTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000)
                guard !Task.isCancelled, let self, var state = self.sheet else { return }
                if state.progress < self.progressTarget {
                    state.progress = min(state.progress + self.progressStep, self.progressTarget)
                    self.sheet = state
                }
                if state.progress >= 1 {
                    self.sheet?.phase = .done
                    return
                }
            }
        }
    }

    /// iOS reports nothing while it installs, so the last part is an estimate
    /// based on the IPA size.
    private func finishSheet(ipa: URL) {
        guard sheet != nil, sheet?.phase != .done else { return }
        sheet?.phase = .installing
        let bytes = (try? ipa.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let seconds = min(3 + Double(bytes) / 100_000_000, 20)
        let remaining = 1 - (sheet?.progress ?? 0.5)
        progressStep = max(remaining / (seconds / 0.03), 0.0005)
        progressTarget = 1
    }

    /// Re-opens the local HTTP install page in Safari.
    func openInstallPage() {
        guard let server = installServer else { return }
        guard let page = URL(string: "\(server.installBaseURL)/install") else { return }
        installStatus = "Opening install page in Safari…"
        UIApplication.shared.open(page)
    }
}
