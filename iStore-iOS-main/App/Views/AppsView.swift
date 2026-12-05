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
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                            // Zero-height anchor used by the fast scroller to jump to the very top.
                            Color.clear.frame(height: 0).id("appsTop")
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
                        .background(
                            GeometryReader { geo in
                                let frame = geo.frame(in: .named("appsScroll"))
                                Color.clear.preference(
                                    key: AppsScrollMetricsKey.self,
                                    value: AppsScrollMetrics(minY: frame.minY, maxY: frame.maxY)
                                )
                            }
                        )
                    }
                    .coordinateSpace(name: "appsScroll")
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    .scrollContentBackground(.hidden)
                    .background { ForgeBackdrop() }
                    .overlayPreferenceValue(AppsScrollMetricsKey.self) { metrics in
                        AppsFastScroller(metrics: metrics, apps: displayedApps, proxy: proxy)
                    }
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
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(iconColor)
                .frame(width: 52, height: 43)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .fLiquidGlassPill(in: Capsule())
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
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(iconColor)
                .frame(width: 48, height: 43)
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
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(iconColor)
                .frame(width: 48, height: 43)
                .contentShape(Capsule())
        }

        let pill = HStack(spacing: 0) {
            download
            filter
        }
        .padding(.horizontal, 3.5)
        .frame(height: 43)
        .fLiquidGlassPill(in: Capsule())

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

// MARK: - Fast scroller (drag the bar on the left edge to move up / down the list)

/// Frame of the apps list content inside the "appsScroll" coordinate space.
private struct AppsScrollMetrics: Equatable {
    var minY: CGFloat = 0
    var maxY: CGFloat = 0
}

private struct AppsScrollMetricsKey: PreferenceKey {
    static let defaultValue = AppsScrollMetrics()
    static func reduce(value: inout AppsScrollMetrics, nextValue: () -> AppsScrollMetrics) {
        value = nextValue()
    }
}

/// A slim, iOS-style thumb on the physical left edge. It follows the list while scrolling
/// and can be grabbed and dragged to move quickly up / down through the apps.
/// It stays between the bell button and the tab bar, so it never goes under either of them.
private struct AppsFastScroller: View {
    @Environment(\.forgeTheme) private var T

    let metrics: AppsScrollMetrics
    let apps: [RepoApp]
    let proxy: ScrollViewProxy

    @State private var restMinY: CGFloat?
    @State private var isActive = false
    @State private var isScrubbing = false
    @State private var scrubProgress: CGFloat = 0
    @State private var scrubIndex = -1
    @State private var grabOffset: CGFloat?
    @State private var dragIgnored = false
    @State private var hideTask: Task<Void, Never>?
    @State private var haptics = UISelectionFeedbackGenerator()

    private let topInset: CGFloat = 105      // just below the bell / filter capsules
    private let bottomInset: CGFloat = 90    // just above the floating tab bar
    private let thumbHeight: CGFloat = 90
    private let grabWidth: CGFloat = 16      // touch area; stays left of the install buttons
    private let grabMargin: CGFloat = 24     // extra touch room above / below the thumb

    var body: some View {
        GeometryReader { geo in
            let trackHeight = max(geo.size.height - topInset - bottomInset, thumbHeight + 1)
            let travel = trackHeight - thumbHeight
            let progress = isScrubbing ? scrubProgress : scrollProgress(viewport: geo.size.height)
            let thumbY = topInset + progress * travel

            ZStack(alignment: .topLeading) {
                if apps.count >= 8 {
                    Capsule()
                        .fill((T.isDark ? Color.white : Color.black).opacity(isScrubbing ? 0.75 : 0.45))
                        .frame(width: isScrubbing ? 5 : 3, height: thumbHeight)
                        .offset(x: 3, y: thumbY)
                        .opacity(isActive || isScrubbing ? 1 : 0)
                        .animation(.easeOut(duration: 0.25), value: isActive)
                        .animation(.easeOut(duration: 0.15), value: isScrubbing)
                        .allowsHitTesting(false)

                    // Touch area that follows the thumb, so the rest of the edge keeps scrolling normally.
                    Color.clear
                        .frame(width: grabWidth, height: thumbHeight + grabMargin * 2)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .named("fastScroller"))
                                .onChanged { value in
                                    if grabOffset == nil && !dragIgnored {
                                        let grab = value.startLocation.y - thumbY
                                        if grab >= -grabMargin && grab <= thumbHeight + grabMargin {
                                            grabOffset = min(max(grab, 0), thumbHeight)
                                            beginScrub(from: progress)
                                        } else {
                                            dragIgnored = true
                                        }
                                    }
                                    guard let grab = grabOffset else { return }
                                    scrub(toY: value.location.y - grab - topInset, travel: travel)
                                }
                                .onEnded { _ in
                                    if grabOffset != nil { endScrub() }
                                    grabOffset = nil
                                    dragIgnored = false
                                }
                        )
                        .position(x: grabWidth / 2, y: thumbY + thumbHeight / 2)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .coordinateSpace(name: "fastScroller")
        }
        .ignoresSafeArea()
        // The bar stays on the physical left in every language.
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { captureRestPosition() }
        .onChange(of: metrics.maxY) { _ in captureRestPosition() }
        .onChange(of: metrics.minY) { _ in
            if !isScrubbing { flash() }
        }
    }

    /// The content's resting position (before the user scrolls) is the reference for progress.
    private func captureRestPosition() {
        guard restMinY == nil, metrics.maxY > 0 else { return }
        restMinY = metrics.minY
    }

    private func scrollProgress(viewport: CGFloat) -> CGFloat {
        let rest = restMinY ?? metrics.minY
        let scrolled = max(rest - metrics.minY, 0)
        let remaining = max(metrics.maxY - viewport, 0)
        let total = scrolled + remaining
        guard total > 1 else { return 0 }
        return min(scrolled / total, 1)
    }

    private func beginScrub(from progress: CGFloat) {
        isScrubbing = true
        scrubProgress = progress
        hideTask?.cancel()
        haptics.prepare()
    }

    /// `y` is the top of the thumb measured from the top of the track.
    private func scrub(toY y: CGFloat, travel: CGFloat) {
        let fraction = min(max(y / max(travel, 1), 0), 1)
        scrubProgress = fraction
        guard !apps.isEmpty else { return }

        let index = Int((fraction * CGFloat(apps.count - 1)).rounded())
        guard index != scrubIndex else { return }
        scrubIndex = index
        haptics.selectionChanged()

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if index == 0 {
                proxy.scrollTo("appsTop", anchor: .top)
            } else {
                proxy.scrollTo(index, anchor: .top)
            }
        }
    }

    private func endScrub() {
        isScrubbing = false
        scrubIndex = -1
        flash()
    }

    /// Show the thumb while the list moves, then fade it out shortly after it stops (like the system bar).
    private func flash() {
        if !isActive { isActive = true }
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { isActive = false }
        }
    }
}
