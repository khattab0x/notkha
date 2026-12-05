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
    /// "all", "iq" or "jailbreak" — chosen from the filter menu in the top bar.
    @State private var selectedCategory = "all"
    @State private var displayedApps: [RepoApp] = []
    @State private var didInitialRefresh = false
    // Reads / drives the list's UIScrollView. Held in @State (not observed) so scrolling never re-renders this view.
    @State private var scrollController = AppsScrollController()
    @FocusState private var searchFieldFocused: Bool

    /// Each category has its own AltStore-style apps.json on GitHub. Upload the
    /// apps of a category to its file and they show up under that category only.
    private static let iqSourceURL =
        "https://raw.githubusercontent.com/khattab0x/Ksignipa/refs/heads/main/iq.json"
    private static let jailbreakSourceURL =
        "https://raw.githubusercontent.com/khattab0x/Ksignipa/refs/heads/main/jailbreak.json"

    /// Adds the category files as sources (once) so they are fetched like any other source.
    private func registerCategorySources() {
        repositories.add(urlString: Self.iqSourceURL)
        repositories.add(urlString: Self.jailbreakSourceURL)
    }

    private var allApps: [RepoApp] {
        repositories.repositories
            .filter { matchesSelectedCategory($0) }
            .flatMap { repo in
                repositories.catalog[repo.id]?.apps ?? []
            }
    }

    /// "All" shows every source; "iQ" and "Jailbreak" show only their own file.
    private func matchesSelectedCategory(_ repo: Repository) -> Bool {
        switch selectedCategory {
        case "iq":
            return repo.url.absoluteString == Self.iqSourceURL
        case "jailbreak":
            return repo.url.absoluteString == Self.jailbreakSourceURL
        default:
            return true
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
                    .background(AppsScrollFinder(controller: scrollController))
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
                .scrollContentBackground(.hidden)
                .background { ForgeBackdrop() }
                .overlay {
                    AppsFastScroller(scroll: scrollController, itemCount: displayedApps.count)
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
                    registerCategorySources()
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
            .onChange(of: selectedCategory) { _ in refreshDisplayedApps() }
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
                selectedCategory = "all"
            } label: {
                if selectedCategory == "all" {
                    Label(isArabic ? "الكل" : "All", systemImage: "checkmark")
                } else {
                    Text(isArabic ? "الكل" : "All")
                }
            }
            Button {
                selectedCategory = "iq"
            } label: {
                if selectedCategory == "iq" {
                    Label(isArabic ? "أدوات iQ" : "iQ Tools", systemImage: "checkmark")
                } else {
                    Text(isArabic ? "أدوات iQ" : "iQ Tools")
                }
            }
            Button {
                selectedCategory = "jailbreak"
            } label: {
                if selectedCategory == "jailbreak" {
                    Label(isArabic ? "تطبيقات الجلبريك" : "Jailbreak Apps", systemImage: "checkmark")
                } else {
                    Text(isArabic ? "تطبيقات الجلبريك" : "Jailbreak Apps")
                }
            }
            Divider()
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

// MARK: - Fast scroller (a slim bar on the left edge that follows the list and can be dragged)

/// Finds the UIScrollView behind the SwiftUI ScrollView, so its real offset can be read
/// (any scroll, from anywhere on the screen) and driven (when the bar is dragged).
@MainActor
final class AppsScrollController: ObservableObject {
    @Published private(set) var scrolledDistance: CGFloat = 0
    @Published private(set) var progress: CGFloat = 0

    private weak var scrollView: UIScrollView?
    private var observations: [NSKeyValueObservation] = []

    func attach(_ scrollView: UIScrollView) {
        guard self.scrollView !== scrollView else { return }
        self.scrollView = scrollView
        observations = [
            scrollView.observe(\.contentOffset, options: [.initial, .new]) { [weak self] _, _ in
                Task { @MainActor in self?.refresh() }
            },
            scrollView.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.refresh() }
            }
        ]
    }

    private func metrics(_ sv: UIScrollView) -> (top: CGFloat, maxScroll: CGFloat) {
        let top = sv.adjustedContentInset.top
        let bottom = sv.adjustedContentInset.bottom
        let maxScroll = max(sv.contentSize.height - sv.bounds.height + top + bottom, 0)
        return (top, maxScroll)
    }

    private func refresh() {
        guard let sv = scrollView else { return }
        let m = metrics(sv)
        let scrolled = max(sv.contentOffset.y + m.top, 0)
        let newProgress = m.maxScroll > 1 ? min(scrolled / m.maxScroll, 1) : 0
        if abs(scrolled - scrolledDistance) > 0.5 { scrolledDistance = scrolled }
        if abs(newProgress - progress) > 0.0005 { progress = newProgress }
    }

    /// Scrolls the list to a fraction (0 = top, 1 = bottom) of its full length.
    func scroll(toFraction fraction: CGFloat) {
        guard let sv = scrollView else { return }
        let m = metrics(sv)
        let y = -m.top + min(max(fraction, 0), 1) * m.maxScroll
        sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: y), animated: false)
    }
}

private struct AppsScrollFinder: UIViewRepresentable {
    let controller: AppsScrollController

    func makeUIView(context: Context) -> FinderView {
        let view = FinderView()
        view.isUserInteractionEnabled = false
        view.controller = controller
        return view
    }

    func updateUIView(_ view: FinderView, context: Context) {
        view.controller = controller
        view.attachIfNeeded()
    }

    final class FinderView: UIView {
        weak var controller: AppsScrollController?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachIfNeeded()
        }

        func attachIfNeeded() {
            guard window != nil, let controller else { return }
            var current: UIView? = superview
            while let view = current {
                if let scrollView = view as? UIScrollView {
                    controller.attach(scrollView)
                    return
                }
                current = view.superview
            }
        }
    }
}

/// A slim, iOS-style thumb on the physical left edge. It appears when the list is scrolled
/// (from anywhere on the screen) and stays until the list is back at the top. Grab it and drag
/// to move through the apps; it stays between the bell button and the tab bar.
private struct AppsFastScroller: View {
    @Environment(\.forgeTheme) private var T
    @ObservedObject var scroll: AppsScrollController
    let itemCount: Int

    @State private var dragStartProgress: CGFloat?
    @State private var dragStartY: CGFloat = 0
    @State private var dragIgnored = false
    @State private var lastIndex = -1
    @State private var haptics = UISelectionFeedbackGenerator()

    private let topInset: CGFloat = 105      // just below the bell / filter capsules
    private let bottomInset: CGFloat = 90    // just above the floating tab bar
    private let thumbHeight: CGFloat = 96
    private let grabWidth: CGFloat = 16      // touch area; stays left of the install buttons
    private let grabMargin: CGFloat = 24     // extra touch room above / below the thumb
    private let dragSpeed: CGFloat = 0.5     // 1 = list follows the finger 1:1, 0.5 = half as fast

    var body: some View {
        GeometryReader { geo in
            let trackHeight = max(geo.size.height - topInset - bottomInset, thumbHeight + 1)
            let travel = trackHeight - thumbHeight
            let thumbY = topInset + scroll.progress * travel
            let isDragging = dragStartProgress != nil
            let showBar = isDragging || scroll.scrolledDistance > 24

            ZStack(alignment: .topLeading) {
                if itemCount >= 8 {
                    Capsule()
                        .fill((T.isDark ? Color.white : Color.black).opacity(isDragging ? 0.85 : 0.6))
                        .frame(width: isDragging ? 7 : 3, height: thumbHeight)
                        .offset(x: 3, y: thumbY)
                        .opacity(showBar ? 1 : 0)
                        .animation(.easeOut(duration: 0.25), value: showBar)
                        .animation(.easeOut(duration: 0.15), value: isDragging)
                        .allowsHitTesting(false)

                    // Touch area that follows the thumb, so the rest of the edge keeps scrolling normally.
                    Color.clear
                        .frame(width: grabWidth, height: thumbHeight + grabMargin * 2)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .named("fastScroller"))
                                .onChanged { value in
                                    if dragStartProgress == nil && !dragIgnored {
                                        let grab = value.startLocation.y - thumbY
                                        if showBar && grab >= -grabMargin && grab <= thumbHeight + grabMargin {
                                            dragStartProgress = scroll.progress
                                            dragStartY = value.startLocation.y
                                            lastIndex = -1
                                            haptics.prepare()
                                        } else {
                                            dragIgnored = true
                                        }
                                    }
                                    guard let start = dragStartProgress else { return }
                                    let delta = (value.location.y - dragStartY) / max(travel, 1)
                                    let fraction = min(max(start + delta * dragSpeed, 0), 1)
                                    scroll.scroll(toFraction: fraction)

                                    let index = Int((fraction * CGFloat(max(itemCount - 1, 0))).rounded())
                                    if index != lastIndex {
                                        lastIndex = index
                                        haptics.selectionChanged()
                                    }
                                }
                                .onEnded { _ in
                                    dragStartProgress = nil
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
    }
}
