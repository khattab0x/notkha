import SwiftUI
import UIKit

/// Sources tab — add AltStore-style repository URLs, browse their apps, and
/// download an IPA. A finished download is handed to the Sign tab (via
/// `RepositoryStore.pendingIPA`) so the user signs + installs exactly as today.
struct SourcesView: View {
    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var newRepoURL = ""
    @State private var addError: String?
    @State private var selectedRepo: Repository?
    @State private var repoPendingDeletion: Repository?
    @State private var showDeleteConfirmation = false

    var body: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    VStack(spacing: 0) {
                        addSection
                        if let addError {
                            Text(addError)
                                .font(T.mono(10))
                                .foregroundColor(T.bad)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, T.pad)
                                .padding(.top, 12)
                        }
                        reposSection
                    }
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .background { ForgeBackdrop() }
                .navigationTitle("Sources")
                .navigationBarTitleDisplayMode(.inline)
                .sheet(item: $selectedRepo) { repo in
                    RepoDetailSheet(repo: repo)
                }
                .alert(
                    "Delete source?",
                    isPresented: $showDeleteConfirmation
                ) {
                    Button("Cancel", role: .cancel) {
                        repoPendingDeletion = nil
                    }
                    Button("Delete", role: .destructive) {
                        if let repoPendingDeletion {
                            store.remove(repoPendingDeletion)
                        }
                        self.repoPendingDeletion = nil
                    }
                } message: {
                    Text("This source and its cached apps will be removed from the store.")
                }
            }
        }
        .floatingGlassBackButton(action: { dismiss() })
    }

    private var cardFill: Color {
        T.isDark ? Color(red: 0.11, green: 0.11, blue: 0.118) : Color(white: 0.94)
    }

    private var cardStroke: Color {
        T.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
    }

    private var addSection: some View {
        let isEmpty = newRepoURL.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(spacing: 0) {
            TextField(LocalizedStringKey("https://…"), text: $newRepoURL)
                .textFieldStyle(.plain)
                .font(T.sans(18, .semibold))
                .foregroundColor(T.ink)
                .multilineTextAlignment(.leading)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .padding(.horizontal, 18)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(cardFill))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(cardStroke, lineWidth: 1))
                .padding(.horizontal, T.pad)
                .padding(.top, 20)

            Button(action: add) {
                Text(LocalizedStringKey("Save Source"))
                    .font(T.sans(17, .bold))
                    .foregroundColor(.white.opacity(isEmpty ? 0.45 : 1))
                    .frame(width: 148, height: 42)
                    .background(
                        Capsule().fill(Color(red: 0.0, green: 0.35, blue: 0.85).opacity(isEmpty ? 0.30 : 1))
                    )
                    .contentShape(Capsule())
            }
            .buttonStyle(GlassTactileButtonStyle())
            .disabled(isEmpty)
            .padding(.top, 14)
        }
    }

    private var sectionTitle: some View {
        HStack(spacing: 14) {
            Rectangle().fill(cardStroke).frame(height: 1)
            Text(LocalizedStringKey("Repositories"))
                .font(T.sans(22, .bold))
                .foregroundColor(T.ink)
                .fixedSize()
            Rectangle().fill(cardStroke).frame(height: 1)
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 26)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private var reposSection: some View {
        if store.repositories.isEmpty {
            emptyState
        } else {
            VStack(spacing: 0) {
                sectionTitle
                VStack(spacing: 9) {
                    ForEach(store.repositories) { repo in
                        repoRow(repo)
                    }
                }
                .padding(.horizontal, T.pad)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: T.gap) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 20))
                .foregroundColor(T.ink3)
            Text("No repositories yet")
                .font(T.sans(15))
                .foregroundColor(T.ink)
            MonoText(text: "Add a source URL to browse and download apps.", size: 10, color: T.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, T.pad)
        .fGlass(cornerRadius: 16)
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(T.rule, lineWidth: AppStroke.hairline)
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 24)
    }

    private func repoRow(_ repo: Repository) -> some View {
        HStack(spacing: 10) {
            Button {
                selectedRepo = repo
            } label: {
                Text(repo.name)
                    .font(T.sans(20, .bold))
                    .foregroundColor(T.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                repoPendingDeletion = repo
                showDeleteConfirmation = true
            } label: {
                Text(LocalizedStringKey("Delete"))
                    .font(T.sans(17, .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundColor(.white)
                    .frame(width: 82, height: 32)
                    .background(Capsule().fill(Color(red: 1.0, green: 0.26, blue: 0.30)))
                    .contentShape(Capsule())
            }
            .buttonStyle(GlassTactileButtonStyle())
            .accessibilityLabel(LocalizedStringKey("Delete"))
        }
        .padding(.horizontal, 18)
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(cardFill))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(cardStroke, lineWidth: 1))
    }

    private func add() {
        switch store.add(urlString: newRepoURL) {
        case .success(let repo):
            newRepoURL = ""
            addError = nil
            Task { await store.refresh(repo) }
        case .failure(let failure):
            addError = failure.errorDescription
        }
    }
}

// MARK: - Repo detail (apps list)

/// Sheet listing one repository's apps with a per-app download ("Get") action.
struct RepoDetailSheet: View {
    let repo: Repository

    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var selectedApp: RepoApp?

    var body: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    VStack(spacing: 0) {
                        content
                    }
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .background { ForgeBackdrop() }
                .navigationTitle(repo.name)
                .navigationBarTitleDisplayMode(.inline)
                .refreshable { await store.refresh(repo) }
                .sheet(item: $selectedApp) { app in
                    RepoAppDetailSheet(app: app)
                }
            }
        }
        .floatingGlassBackButton(action: { dismiss() })
        .presentationDetents([.large])
        .task { if store.catalog[repo.id] == nil { await store.refresh(repo) } }
    }

    @ViewBuilder
    private var content: some View {
        if let source = store.catalog[repo.id] {
            if source.apps.isEmpty {
                message(icon: "tray", "This source has no apps.")
            } else {
                GlassSection("Apps") {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(source.apps.enumerated()), id: \.element.id) { index, app in
                            appRow(app)
                            if index < source.apps.count - 1 {
                                GlassRowDivider()
                            }
                        }
                    }
                }
                if let downloadError = store.downloadError {
                    Text(downloadError)
                        .font(T.mono(10))
                        .foregroundColor(T.bad)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, T.pad)
                        .padding(.top, 12)
                }
            }
        } else if store.loadingRepoID == repo.id {
            loadingState
        } else if let error = store.fetchError[repo.id] {
            message(icon: "exclamationmark.triangle", error)
        }
    }

    private var loadingState: some View {
        VStack(spacing: T.gap) {
            ProgressView().tint(T.accent)
            MonoText(text: "Loading repository…", size: 10, color: T.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.top, 24)
    }

    private func message(icon: String, _ text: String) -> some View {
        VStack(spacing: T.gap) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(T.ink3)
            Text(text)
                .font(T.mono(11))
                .foregroundColor(T.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, T.pad)
        .fGlass(cornerRadius: 16)
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(T.rule, lineWidth: AppStroke.hairline)
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 24)
    }

    private func appRow(_ app: RepoApp) -> some View {
        HStack(spacing: 12) {
            appIcon(app)

            VStack(alignment: .leading, spacing: 3) {
                Text(app.name)
                    .font(T.sans(15, .medium))
                    .foregroundColor(T.ink)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let version = app.version {
                        Text("v\(version)").font(T.mono(10)).foregroundColor(T.ink3)
                    }
                    if let size = app.size {
                        Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                            .font(T.mono(10)).foregroundColor(T.ink3)
                    }
                    if let dev = app.developerName {
                        Text(dev).font(T.mono(10)).foregroundColor(T.ink4)
                            .lineLimit(1).truncationMode(.tail)
                    }
                    if app.versions.count > 1 {
                        Text("\(app.versions.count) versions")
                            .font(T.mono(9))
                            .foregroundColor(T.accent2)
                    }
                    if let description = app.localizedDescription, !description.isEmpty {
                        Text(description)
                            .font(T.mono(9))
                            .foregroundColor(T.ink4)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }

            Spacer(minLength: 8)

            Button {
                selectedApp = app
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(T.ink3)
                    .frame(width: 28, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(GlassTactileButtonStyle())

            getButton(app)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func appIcon(_ app: RepoApp) -> some View {
        CachedAppIcon(url: app.iconURL, size: 38, cornerRadius: 10)
    }

    @ViewBuilder
    private func getButton(_ app: RepoApp) -> some View {
        if store.activeDownloadID == app.id {
            ProgressView().tint(T.accent).frame(width: 52)
        } else {
            Button {
                Task { await store.download(app) }
            } label: {
                Text("GET")
                    .font(T.mono(11, .semibold))
                    .foregroundColor(app.downloadURL == nil ? T.ink4 : T.accent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .overlay {
                        Capsule().stroke((app.downloadURL == nil ? T.ink4 : T.accent).opacity(0.4),
                                         lineWidth: AppStroke.hairline)
                    }
            }
            .buttonStyle(GlassTactileButtonStyle())
            .disabled(app.downloadURL == nil || store.activeDownloadID != nil)
        }
    }
}

/// Detail inspector for a source app. Normal GET and the explicit second-copy
/// action are kept separate so each button has one predictable meaning.
struct RepoAppDetailSheet: View {
    let app: RepoApp

    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("favorites.ids") private var favoritesRaw = ""

    @State private var isDownloading = false
    @State private var isRepeating = false
    @State private var showReinstallConfirmation = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                sheetBackground

                ScrollView {
                    VStack(spacing: 0) {
                        header
                        fullDivider
                        actionButtons
                        insetDivider
                        infoPills
                        favoriteButton
                        if !app.screenshotURLs.isEmpty {
                            screenshotsSection
                                .padding(.top, 24)
                        }
                    }
                    // Keep the content below the floating back control.
                    .padding(.top, 150)
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
            }
        }
        .floatingGlassBackButton(action: { dismiss() })
        .presentationDetents([.large])
        .presentationCornerRadius(34)
        .presentationDragIndicator(.hidden)
        .presentationBackground { flatSheetColor }
        .alert(
            AppLanguage.usesArabicScript(languageCode) ? "تكرار التطبيق" : "Repeat app",
            isPresented: $showReinstallConfirmation
        ) {
            Button(AppLanguage.usesArabicScript(languageCode) ? "تكرار" : "Repeat") {
                startDownload(asAdditionalCopy: true)
            }
            Button(AppLanguage.usesArabicScript(languageCode) ? "إلغاء" : "Cancel", role: .cancel) {}
        } message: {
            Text(AppLanguage.usesArabicScript(languageCode)
                 ? "سيتم إنشاء نسخة مستقلة جديدة بمعرّف مختلف عن التطبيق الأصلي. يمكنك تكرارها أكثر من مرة."
                 : "A new independent copy with a different bundle identifier will be created. You can repeat it multiple times.")
        }
    }

    private var flatSheetColor: Color {
        T.isDark ? Color(red: 0.11, green: 0.11, blue: 0.118) : Color(red: 0.95, green: 0.95, blue: 0.97)
    }

    /// Flat sheet with a soft blurred glow of the app icon fading in at the top.
    private var sheetBackground: some View {
        ZStack(alignment: .top) {
            flatSheetColor.ignoresSafeArea()

            AsyncImage(url: app.iconURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Color.gray.opacity(0.25)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 300)
            .blur(radius: 40)
            .scaleEffect(1.3)
            .opacity(0.55)
            .clipped()
            .mask {
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            appIcon

            Text(app.name.isEmpty ? "Untitled" : app.name)
                .font(T.sans(26, .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, T.pad)
        .padding(.bottom, 18)
    }

    private var fullDivider: some View {
        Rectangle()
            .fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
            .frame(height: 1)
            .padding(.horizontal, 22)
    }

    private var insetDivider: some View {
        Rectangle()
            .fill(T.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08))
            .frame(height: 1)
            .padding(.horizontal, 38)
            .padding(.top, 14)
    }

    private var actionButtons: some View {
        HStack(spacing: 8) {
            getButton
            repeatButton
        }
        .padding(.horizontal, 56)
        .padding(.top, 18)
    }

    private var favoriteButton: some View {
        let isFavorite = Favorites.ids(favoritesRaw).contains(app.id)
        return Button {
            ForgeInteractionFeedback.playLightHaptic()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                favoritesRaw = Favorites.toggled(app.id, in: favoritesRaw)
            }
        } label: {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(.system(size: 30, weight: .regular))
                .foregroundColor(isFavorite ? Color.red : (T.isDark ? .white : .black))
                .frame(width: 64, height: 64)
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(isFavorite
            ? localized("Remove from Favorites", "إزالة من المفضلة")
            : localized("Add to Favorites", "إضافة إلى المفضلة"))
        .padding(.top, 14)
    }

    private var infoPills: some View {
        HStack(alignment: .center, spacing: 12) {
            infoPill(title: localized("Version", "الإصدار"), value: localizedDigits(app.version ?? "—"))
            infoPill(title: localized("App Size", "حجم التطبيق"), value: localizedSizeValue)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 74)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    private var localizedSizeValue: String {
        guard let size = app.size else { return "—" }
        let megabytes = Double(size) / 1_000_000
        let formatted = String(
            format: "%.1f",
            locale: Locale(identifier: "en_US_POSIX"),
            megabytes
        )
        return localizedDigits(formatted)
    }

    private func localized(_ english: String, _ arabic: String) -> String {
        AppLanguage.usesArabicScript(languageCode) ? arabic : english
    }

    private func localizedDigits(_ value: String) -> String {
        guard AppLanguage.usesArabicScript(languageCode) else { return value }
        let western = Array("0123456789")
        let eastern = Array("٠١٢٣٤٥٦٧٨٩")
        return String(value.map { character in
            guard let index = western.firstIndex(of: character) else { return character }
            return eastern[western.distance(from: western.startIndex, to: index)]
        })
    }

    private var screenshotsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(app.screenshotURLs.enumerated()), id: \.offset) { _, url in
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .scaledToFill()
                            case .failure:
                                Color.gray.opacity(0.18)
                                    .overlay {
                                        Image(systemName: "photo")
                                            .foregroundColor(T.ink3)
                                    }
                            case .empty:
                                ProgressView()
                                    .tint(T.ink3)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(Color.gray.opacity(0.12))
                            @unknown default:
                                Color.gray.opacity(0.18)
                            }
                        }
                        .frame(width: 220, height: 390)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(T.rule, lineWidth: AppStroke.hairline)
                        }
                    }
                }
                .padding(.horizontal, T.pad)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 30)
    }

    private var installBlue: Color {
        Color(red: 0.15, green: 0.35, blue: 0.93)
    }

    private var getButton: some View {
        let isInstalling = isDownloading || store.activeInstallID == app.id
        let isDisabled = app.downloadURL == nil ||
            (store.activeInstallID != nil && store.activeInstallID != app.id)
        return Button {
            guard !isDisabled else { return }
            ForgeInteractionFeedback.playLightHaptic()
            if store.activeInstallID == app.id {
                store.cancelInstallAttempt(app.id)
                isDownloading = false
                isRepeating = false
            } else {
                // Install always means a normal installation. The second-copy path
                // is intentionally available only through the Repeat button.
                ForgeInteractionFeedback.playPressSound()
                store.clearInstalled(app.id)
                startDownload()
            }
        } label: {
            Group {
                if isInstalling && !isRepeating {
                    InstallLoadingAnimation(color: .white)
                } else {
                    Text(localized("Install", "تثبيت"))
                        .font(T.sans(20, .bold))
                }
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(installBlue, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.52 : 1)
    }

    private var repeatButton: some View {
        let isBusy = isDownloading || store.activeInstallID != nil
        return Button {
            guard !isBusy else { return }
            ForgeInteractionFeedback.playLightHaptic()
            ForgeInteractionFeedback.playPressSound()
            showReinstallConfirmation = true
        } label: {
            Group {
                if isRepeating {
                    InstallLoadingAnimation(color: .white)
                } else {
                    Text(localized("Repeat", "تكرار"))
                        .font(T.sans(20, .bold))
                }
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(Color(red: 0.36, green: 0.71, blue: 0.40), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isBusy)
        .opacity(isBusy ? 0.48 : 1)
    }

    private var repeatGreen: Color {
        Color(red: 0.18, green: 0.72, blue: 0.36)
    }

    private func startDownload(asAdditionalCopy: Bool = false) {
        isDownloading = true
        isRepeating = asAdditionalCopy
        Task {
            await store.download(app, asAdditionalCopy: asAdditionalCopy)
            await MainActor.run {
                isDownloading = false
                isRepeating = false
            }
        }
    }

    private var appIcon: some View {
        AsyncImage(url: app.iconURL) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: .fill)
            default:
                Image(systemName: "app.fill")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundColor(T.accent2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white)
            }
        }
        .frame(width: 94, height: 94)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.8), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.20), radius: 14, y: 8)
    }

    private func infoPill(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(T.sans(10, .semibold))
                .foregroundColor(T.isDark ? .white.opacity(0.72) : .black.opacity(0.62))
            Text(value)
                .font(T.sans(16, .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .lineLimit(1)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .frame(height: 52, alignment: .center)
        .padding(.horizontal, 8)
        .fClearGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: true)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(T.isDark ? Color.gray.opacity(0.24) : Color.gray.opacity(0.18))
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
