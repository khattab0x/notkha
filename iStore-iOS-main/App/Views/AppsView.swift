import SwiftUI
/// Apps tab — a compact storefront for apps discovered from connected sources.
struct AppsView: View {
    @EnvironmentObject private var repositories: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.layoutDirection) private var layoutDirection
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @AppStorage("settings.autoRefreshSources") private var autoRefresh = true
    @AppStorage("favorites.ids") private var favoritesRaw = ""
    @State private var selectedApp: RepoApp?
    @State private var showSettings = false
    @State private var showLibrary = false
    @State private var searchText = ""
    @State private var showNotifications = false
    @ObservedObject private var notificationFeed = NotificationFeed.shared
    /// "default", "az" or "za" — chosen from the filter button in the top bar.
    @State private var sortMode = "default"
    @State private var displayedApps: [RepoApp] = []
    @State private var didInitialRefresh = false
    @FocusState private var searchFieldFocused: Bool

    private var allApps: [RepoApp] {
        repositories.repositories.flatMap { repo in
            repositories.catalog[repo.id]?.apps ?? []
        }
    }

    private func refreshDisplayedApps() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var result: [RepoApp]
        if query.isEmpty {
            result = allApps
        } else {
            result = allApps.filter { app in
                app.name.localizedCaseInsensitiveContains(query) ||
                (app.developerName?.localizedCaseInsensitiveContains(query) ?? false) ||
                (app.localizedDescription?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }
        switch sortMode {
        case "az":
            result.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case "za":
            result.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedDescending }
        default:
            break
        }
        displayedApps = result
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            searchBar
                                .padding(.horizontal, T.pad)
                                .padding(.vertical, 8)
                            if displayedApps.isEmpty {
                                emptyState
                            } else {
                                // Do not nest a LazyVStack inside the section's
                                // lazy container: nested lazy layout can preserve
                                // stale row positions while filtering.
                                ForEach(displayedApps.indices, id: \.self) { index in
                                    appRow(displayedApps[index])
                                        .padding(.horizontal, T.pad)
                                        .transaction { transaction in
                                            transaction.animation = nil
                                        }
                                }
                            }
                        } header: {
                            // No background: rows scroll visibly under the capsules.
                            titleHeader
                                .zIndex(2)
                        }
                    }
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
                .scrollContentBackground(.hidden)
                .background { ForgeBackdrop() }
                .toolbar(.hidden, for: .navigationBar)
                .overlay(alignment: .top) {
                    LinearGradient(
                        colors: [
                            T.bg.opacity(0.88),
                            T.bg.opacity(0.45),
                            .clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 64)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
                }
                .task {
                    guard !didInitialRefresh else { return }
                    while !repositories.catalogCacheLoaded {
                        try? await Task.sleep(nanoseconds: 20_000_000)
                    }
                    refreshDisplayedApps()
                    didInitialRefresh = true
                    if autoRefresh { await refreshAll() }
                    refreshDisplayedApps()
                }
                .refreshable {
                    await refreshAll()
                    refreshDisplayedApps()
                }
                .task(id: searchText) {
                    do {
                        try await Task.sleep(nanoseconds: 120_000_000)
                    } catch {
                        return
                    }
                    guard !Task.isCancelled else { return }
                    refreshDisplayedApps()
                }
            }
            .contentShape(Rectangle())
            .sheet(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
            }
            .topActionSheets(showSettings: $showSettings, showLibrary: $showLibrary)
            .onChange(of: sortMode) { _ in refreshDisplayedApps() }
            .fullScreenCover(isPresented: $showNotifications) {
                NotificationsFeedView()
            }
            .alert(
                AppLanguage.usesArabicScript(languageCode) ? "تعذر تثبيت التطبيق" : "App Installation Failed",
                isPresented: Binding(
                    get: { repositories.downloadError != nil || repositories.installError != nil },
                    set: { isPresented in
                        if !isPresented {
                            repositories.downloadError = nil
                            repositories.installError = nil
                        }
                    }
                )
            ) {
                Button(AppLanguage.usesArabicScript(languageCode) ? "حسناً" : "OK", role: .cancel) {
                    repositories.downloadError = nil
                    repositories.installError = nil
                }
            } message: {
                Text(repositories.downloadError ?? repositories.installError ?? "")
            }
        }
    }

    private func refreshAll() async {
        let repos = repositories.repositories
        await withTaskGroup(of: Void.self) { group in
            for repo in repos {
                group.addTask {
                    await repositories.refresh(repo)
                }
            }
        }
    }

    private var titleHeader: some View {
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        let iconColor: Color = T.isDark ? .white : .black

        // Round glass bell on the left → Notifications feed. A red badge shows
        // how many notifications have not been opened yet.
        let unread = notificationFeed.unreadCount
        let bell = Button {
            ForgeInteractionFeedback.playLightHaptic()
            showNotifications = true
        } label: {
            Image(systemName: "bell")
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(iconColor)
                .frame(width: 46, height: 39)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .appsTopGlass(in: Capsule())
        .overlay(alignment: .topLeading) {
            if unread > 0 {
                Text(unread > 99 ? "99+" : "\(unread)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .frame(minWidth: 24, minHeight: 24)
                    .background(Color(red: 0.93, green: 0.33, blue: 0.31), in: Capsule())
                    .overlay(Capsule().stroke(Color.black.opacity(T.isDark ? 0.9 : 0.15), lineWidth: 2))
                    .offset(x: -8, y: -9)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(isArabic ? "الإشعارات" : "Notifications")

        // Glass pill on the right: download → Signing screen, filter → sort menu.
        let download = Button {
            ForgeInteractionFeedback.playLightHaptic()
            showLibrary = true
        } label: {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(iconColor)
                .frame(width: 43, height: 39)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(isArabic ? "التوقيع" : "Signing")

        let filter = Menu {
            Button {
                sortMode = "default"
            } label: {
                Label(isArabic ? "الافتراضي" : "Default",
                      systemImage: sortMode == "default" ? "checkmark" : "list.bullet")
            }
            Button {
                sortMode = "az"
            } label: {
                Label(isArabic ? "الاسم (أ - ي)" : "Name (A–Z)",
                      systemImage: sortMode == "az" ? "checkmark" : "textformat.abc")
            }
            Button {
                sortMode = "za"
            } label: {
                Label(isArabic ? "الاسم (ي - أ)" : "Name (Z–A)",
                      systemImage: sortMode == "za" ? "checkmark" : "textformat.abc")
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(iconColor)
                .frame(width: 43, height: 39)
                .contentShape(Capsule())
        }

        let pill = HStack(spacing: 0) {
            download
            filter
        }
        .padding(.horizontal, 3)
        .frame(height: 39)
        .appsTopGlass(in: Capsule())

        return HStack(spacing: 12) {
            bell
            Spacer(minLength: 8)
            pill
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, T.pad)
        .padding(.top, 8)
        .padding(.bottom, 12)
        // No dark gradient behind the glass buttons: the header stays fully
        // transparent so the Liquid Glass can refract the real content.
        // Bell stays on the physical left, pill on the right in every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            if AppLanguage.usesArabicScript(languageCode) {
                searchField
                searchIcon
            } else {
                searchIcon
                searchField
            }
        }
        // Keep the explicit semantic order above from being mirrored a second time.
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(
            Capsule().fill(T.isDark ? Color(white: 0.12) : Color(white: 0.93))
        )
        .overlay(
            Capsule().stroke(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 1)
        )
        .contentShape(Capsule())
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: languageCode)
    }

    private var searchIcon: some View {
        Button {
            searchFieldFocused = false
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 32, height: 32, alignment: .center)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var searchField: some View {
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        let textAlignment: TextAlignment = isArabic ? .trailing : .leading
        let frameAlignment: Alignment = isArabic ? .trailing : .leading
        let placeholder = isArabic ? "ألعاب وتطبيقات والمزيد" : "Games, apps and more"

        return ZStack(alignment: frameAlignment) {
            if searchText.isEmpty {
                Text(placeholder)
                    .font(T.sans(18, .bold))
                    .foregroundColor(T.isDark ? .white.opacity(0.48) : .black.opacity(0.35))
                    .frame(maxWidth: .infinity, alignment: frameAlignment)
                    .allowsHitTesting(false)
            }

            TextField("", text: $searchText)
                .textFieldStyle(.plain)
                .font(T.sans(18, .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .multilineTextAlignment(textAlignment)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($searchFieldFocused)
                .onSubmit { searchFieldFocused = false }
        }
        .environment(\.layoutDirection, .leftToRight)
        .layoutPriority(1)
    }

    private var emptyState: some View {
        VStack(spacing: T.gap) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 20))
                .foregroundColor(T.ink3)
            Text(AppLanguage.usesArabicScript(languageCode) ? "لا توجد تطبيقات بعد" : "No apps yet")
                .font(T.sans(15, .medium))
                .foregroundColor(T.ink)
            MonoText(text: AppLanguage.usesArabicScript(languageCode) ? "أضف مصدراً من تبويب التوقيع لاكتشاف التطبيقات هنا." : "Add a source from the Sign tab to discover apps here.", size: 10, color: T.ink3)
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
        let isFavorite = Favorites.ids(favoritesRaw).contains(app.favoriteKey)
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        return HStack(spacing: 14) {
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
            .contextMenu {
                // The heart button was removed from the row for a cleaner
                // storefront look; favorites stay available on long press.
                Button {
                    favoritesRaw = Favorites.toggled(app.favoriteKey, in: favoritesRaw)
                    TopBannerCenter.shared.show(isFavorite
                        ? (isArabic ? "تمت الإزالة من المفضلة" : "Removed from Favorites")
                        : (isArabic ? "تمت الإضافة إلى المفضلة" : "Added to Favorites"))
                } label: {
                    Label(
                        isFavorite
                            ? (isArabic ? "إزالة من المفضلة" : "Remove from Favorites")
                            : (isArabic ? "إضافة إلى المفضلة" : "Add to Favorites"),
                        systemImage: isFavorite ? "heart.slash" : "heart"
                    )
                }
            }

            getButton(app)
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

    private func getButton(_ app: RepoApp) -> some View {
        let isLoading = repositories.activeInstallID == app.id
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        let isDisabled = app.downloadURL == nil ||
            (repositories.activeInstallID != nil && repositories.activeInstallID != app.id)
        return Button {
            guard !isDisabled else { return }
            ForgeInteractionFeedback.playLightHaptic()
            if repositories.activeInstallID == app.id {
                repositories.cancelInstallAttempt(app.id)
            } else {
                // The primary button always means a normal installation. The
                // explicit second-copy action lives in the detail sheet so a stale
                // local record can never change this button's meaning.
                ForgeInteractionFeedback.playPressSound()
                repositories.clearInstalled(app.id)
                Task { await repositories.download(app) }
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


// MARK: - Apps tab top capsules (bell + download/filter pill)

/// Dark translucent glass used only by the Apps tab capsules: a thin material
/// with a dark tint, a soft rim and a light shadow, so the rows that scroll
/// underneath show through it.
private struct AppsTopGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.forgeTheme) private var T

    func body(content: Content) -> some View {
        let dark = T.isDark
        return content
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(
                        shape.fill(dark ? Color(white: 0.10).opacity(0.60) : Color.white.opacity(0.35))
                    )
                    .allowsHitTesting(false)
            }
            .overlay {
                shape
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(dark ? 0.26 : 0.60),
                                .white.opacity(dark ? 0.05 : 0.15)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(dark ? 0.35 : 0.10), radius: 6, y: 2)
    }
}

private extension View {
    func appsTopGlass<S: InsettableShape>(in shape: S) -> some View {
        modifier(AppsTopGlassModifier(shape: shape))
    }
}
