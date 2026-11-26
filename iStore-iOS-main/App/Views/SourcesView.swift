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
                LazyVStack(spacing: 0) {
                    ForEach(source.apps) { app in
                        appRow(app)
                    }
                }
                .padding(.horizontal, T.pad)
                .padding(.top, 8)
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
        HStack(spacing: 14) {
            Button {
                selectedApp = app
            } label: {
                HStack(spacing: 14) {
                    CachedAppIcon(url: app.iconURL, size: 54, cornerRadius: 13)

                    Text(app.name)
                        .font(T.sans(20, .bold))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            installButton(app)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            // Hairline from the button edge up to the name, inset past the icon.
            Rectangle()
                .fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
                .frame(height: 1)
                .padding(.leading, 13 + 54 + 11)
                .padding(.trailing, 13)
        }
    }

    private func installButton(_ app: RepoApp) -> some View {
        let isLoading = store.activeInstallID == app.id
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        let isDisabled = app.downloadURL == nil ||
            (store.activeInstallID != nil && store.activeInstallID != app.id)
        return Button {
            guard !isDisabled else { return }
            ForgeInteractionFeedback.playLightHaptic()
            if store.activeInstallID == app.id {
                store.cancelInstallAttempt(app.id)
            } else {
                ForgeInteractionFeedback.playPressSound()
                store.clearInstalled(app.id)
                Task { await store.download(app) }
            }
        } label: {
            Group {
                if isLoading {
                    InstallLoadingAnimation(color: .white)
                } else {
                    Text(isArabic ? "تثبيت" : "GET")
                        .font(T.sans(isArabic ? 18 : 16, .bold))
                }
            }
            .foregroundColor(.white)
            .frame(width: 70, height: 32)
            .background(Color(red: 0.15, green: 0.35, blue: 0.93), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.52 : 1)
    }
}

/// Detail page for a source app: blurred hero, icon + title row, Download /
/// Repeat buttons, size + version boxes, screenshots and description.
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

    private let lavender = Color(red: 0.66, green: 0.57, blue: 0.86)

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                flatSheetColor.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 0) {
                        hero
                        header
                        fullDivider
                        infoBoxes
                        fullDivider
                        if !app.screenshotURLs.isEmpty {
                            screenshotsSection
                            fullDivider
                        }
                        descriptionSection
                    }
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .top)

                topBar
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
        T.isDark ? Color.black : Color(red: 0.95, green: 0.95, blue: 0.97)
    }

    private var primaryText: Color { T.isDark ? .white : .black }
    private var secondaryText: Color { T.isDark ? .white.opacity(0.55) : .black.opacity(0.5) }

    // MARK: Top bar (share + favorite on the left, title in the middle)

    private var topBar: some View {
        let isFavorite = Favorites.ids(favoritesRaw).contains(app.favoriteKey)
        return ZStack {
            Text(app.name.isEmpty ? "Untitled" : app.name)
                .font(T.sans(17, .bold))
                .foregroundColor(primaryText)
                .lineLimit(1)
                .padding(.horizontal, 100)

            HStack {
                HStack(spacing: 18) {
                    ShareLink(item: app.downloadURL?.absoluteString ?? app.name) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundColor(primaryText)
                    }
                    Button {
                        ForgeInteractionFeedback.playLightHaptic()
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                            favoritesRaw = Favorites.toggled(app.favoriteKey, in: favoritesRaw)
                        }
                        TopBannerCenter.shared.show(isFavorite
                            ? localized("Removed from Favorites", "تمت الإزالة من المفضلة")
                            : localized("Added to Favorites", "تمت الإضافة إلى المفضلة"))
                    } label: {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundColor(isFavorite ? Color.red : primaryText)
                    }
                    .accessibilityLabel(isFavorite
                        ? localized("Remove from Favorites", "إزالة من المفضلة")
                        : localized("Add to Favorites", "إضافة إلى المفضلة"))
                }
                .padding(.horizontal, 18)
                .frame(height: 48)
                .background(Capsule().fill(T.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)))
                Spacer(minLength: 0)
            }
            .padding(.leading, 12)
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    // MARK: Hero

    private var hero: some View {
        ZStack(alignment: .bottom) {
            AsyncImage(url: app.screenshotURLs.first ?? app.iconURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Color.gray.opacity(0.25)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 300)
            .blur(radius: 45)
            .scaleEffect(1.4)
            .clipped()

            LinearGradient(
                colors: [flatSheetColor.opacity(0.0), flatSheetColor],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 140)
        }
        .frame(height: 300)
        .clipped()
        .allowsHitTesting(false)
    }

    // MARK: Header (icon on the leading edge, name + subtitle, buttons)

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            appIcon

            VStack(alignment: .leading, spacing: 6) {
                Text(app.name.isEmpty ? "Untitled" : app.name)
                    .font(T.sans(26, .bold))
                    .foregroundColor(primaryText)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let subtitle = subtitleText {
                    Text(subtitle)
                        .font(T.sans(17, .medium))
                        .foregroundColor(secondaryText)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer(minLength: 4)

                HStack(spacing: 10) {
                    getButton
                    repeatButton
                }
            }
            .frame(height: 112)
        }
        .padding(.horizontal, 22)
        .padding(.top, -50)
        .padding(.bottom, 18)
    }

    private var subtitleText: String? {
        if let category = app.category, !category.isEmpty { return category }
        if let developer = app.developerName, !developer.isEmpty { return developer }
        return nil
    }

    private var fullDivider: some View {
        Rectangle()
            .fill(T.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.10))
            .frame(height: 1)
            .padding(.horizontal, 22)
    }

    // MARK: Info boxes

    private var infoBoxes: some View {
        HStack(spacing: 12) {
            infoBox(
                icon: "tag",
                value: localizedDigits(app.version ?? "—"),
                highlighted: true
            )
            infoBox(
                icon: "archivebox",
                value: localizedSizeValue,
                highlighted: false
            )
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
    }

    private func infoBox(icon: String, value: String, highlighted: Bool) -> some View {
        HStack(spacing: 8) {
            Text(value)
                .font(T.sans(17, .bold))
                .foregroundColor(primaryText)
                .lineLimit(1)
            Image(systemName: icon)
                .font(.system(size: 17, weight: .regular))
                .foregroundColor(highlighted ? lavender : secondaryText)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(highlighted
                      ? lavender.opacity(0.14)
                      : (T.isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
        )
    }

    private var localizedSizeValue: String {
        guard let size = app.size else { return "—" }
        let gigabytes = Double(size) / 1_000_000_000
        let text: String
        if gigabytes >= 1 {
            text = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), gigabytes)
                + localized(" GB", " غ.ب.")
        } else {
            let megabytes = Double(size) / 1_000_000
            text = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), megabytes)
                + localized(" MB", " م.ب.")
        }
        return localizedDigits(text)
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

    // MARK: Screenshots

    private var screenshotsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localized("Screenshots", "لقطات الشاشة"))
                .font(T.sans(26, .bold))
                .foregroundColor(primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(app.screenshotURLs.enumerated()), id: \.offset) { _, url in
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .scaledToFit()
                            case .failure:
                                Color.gray.opacity(0.18)
                                    .frame(width: 200)
                                    .overlay {
                                        Image(systemName: "photo")
                                            .foregroundColor(T.ink3)
                                    }
                            case .empty:
                                ProgressView()
                                    .tint(T.ink3)
                                    .frame(width: 200)
                                    .frame(maxHeight: .infinity)
                                    .background(Color.gray.opacity(0.12))
                            @unknown default:
                                Color.gray.opacity(0.18).frame(width: 200)
                            }
                        }
                        .frame(height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(T.rule, lineWidth: AppStroke.hairline)
                        }
                    }
                }
                .padding(.horizontal, 22)
            }
        }
        .padding(.vertical, 18)
    }

    // MARK: Description

    @ViewBuilder
    private var descriptionSection: some View {
        if let text = app.localizedDescription, !text.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(localized("Description", "الوصف"))
                    .font(T.sans(26, .bold))
                    .foregroundColor(primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(text)
                    .font(T.sans(18, .regular))
                    .foregroundColor(primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
        }
    }

    // MARK: Buttons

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
                // Download always means a normal installation. The second-copy path
                // is intentionally available only through the Repeat button.
                ForgeInteractionFeedback.playPressSound()
                store.clearInstalled(app.id)
                startDownload()
            }
        } label: {
            Group {
                if isInstalling && !isRepeating {
                    InstallLoadingAnimation(color: lavender)
                } else {
                    Text(localized("Download", "تنزيل"))
                        .font(T.sans(19, .bold))
                }
            }
            .foregroundColor(lavender)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                Capsule().fill(T.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.07))
            )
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
                    InstallLoadingAnimation(color: .black)
                } else {
                    Text(localized("Repeat", "تكرار"))
                        .font(T.sans(19, .bold))
                }
            }
            .foregroundColor(Color.black.opacity(0.75))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(Capsule().fill(lavender))
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isBusy)
        .opacity(isBusy ? 0.48 : 1)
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
        .frame(width: 112, height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white.opacity(0.25), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
    }
}
