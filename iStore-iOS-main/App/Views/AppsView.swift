import SwiftUI
import PhotosUI
/// Apps tab — a compact storefront for apps discovered from connected sources.
struct AppsView: View {
    /// false = Apps tab, true = Games tab (same screen, its own separate source).
    let isGames: Bool
    /// true = the Search tab: starts empty, results appear only while typing in
    /// the system search field (apps and games from every source).
    let isSearchTab: Bool

    init(isGames: Bool = false, isSearchTab: Bool = false) {
        self.isGames = isGames
        self.isSearchTab = isSearchTab
    }

    @EnvironmentObject private var repositories: RepositoryStore
    @EnvironmentObject private var router: LibraryRouter
    @Environment(\.forgeTheme) private var T
    @Environment(\.layoutDirection) private var layoutDirection
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @AppStorage("settings.autoRefreshSources") private var autoRefresh = true
    /// Accent colour chosen in Settings > Colour; drives the install button.
    @AppStorage("app.accentHex") private var accentHex = "F7D54A"
    @State private var selectedApp: RepoApp?
    /// App whose "Customize App" sheet is open (long-press menu).
    @State private var customizeApp: RepoApp?
    @State private var showSettings = false
    @State private var showLibrary = false
    @State private var searchText = ""
    @State private var showNotifications = false
    @ObservedObject private var notificationFeed = NotificationFeed.shared
    /// "all", "iq", "jailbreak", "communication", "entertainment", "design",
    /// "modded" or "ai" — chosen from the filter menu in the top bar.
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

    /// The Games tab has its own file, kept completely separate from the Apps tab.
    private static let gamesSourceURL =
        "https://raw.githubusercontent.com/khattab0x/Ksignipa/refs/heads/main/games.json"

    /// Adds the category files as sources (once) so they are fetched like any other source.
    private func registerCategorySources() {
        if isSearchTab {
            repositories.add(urlString: Self.gamesSourceURL)
            for urls in Self.categorySources.values {
                for url in urls { repositories.add(urlString: url) }
            }
        } else if isGames {
            repositories.add(urlString: Self.gamesSourceURL)
        } else {
            for urls in Self.categorySources.values {
                for url in urls { repositories.add(urlString: url) }
            }
        }
    }

    /// Sources that belong to a category. Paste a source link inside the
    /// brackets of a category and all of its apps show under that category.
    /// "iq" and "jailbreak" show only their own sources; the topic categories
    /// also show apps from other sources whose `category` text matches.
    private static let categorySources: [String: [String]] = [
        "iq": [iqSourceURL],
        "jailbreak": [jailbreakSourceURL],
        "communication": [],
        "entertainment": [],
        "design": [],
        "modded": [],
        "ai": []
    ]

    private var allApps: [RepoApp] {
        // Search tab: every app and game from every source.
        if isSearchTab {
            return repositories.repositories.flatMap { repositories.catalog[$0.id]?.apps ?? [] }
        }
        let repos = repositories.repositories.filter { matchesSelectedCategory($0) }
        if isGames {
            let apps = repos.flatMap { repositories.catalog[$0.id]?.apps ?? [] }
            guard selectedCategory == "billiards" else { return apps }
            return apps.filter { Self.isBilliards($0) }
        }
        guard Self.categoryKeywords[selectedCategory] != nil else {
            return repos.flatMap { repositories.catalog[$0.id]?.apps ?? [] }
        }
        // Topic category: every app of its own sources, plus apps from any
        // other source whose `category` text matches the category.
        let own = Set(Self.categorySources[selectedCategory] ?? [])
        return repos.flatMap { repo -> [RepoApp] in
            let apps = repositories.catalog[repo.id]?.apps ?? []
            if own.contains(repo.url.absoluteString) { return apps }
            return apps.filter { Self.matches($0, category: selectedCategory) }
        }
    }

    /// Words that put an app under a topic category (matched against the
    /// app's `category` field in its source, Arabic or English).
    private static let categoryKeywords: [String: [String]] = [
        "communication": ["تواصل", "communication", "social", "messag"],
        "entertainment": ["ترفيه", "ترفية", "تسلية", "entertain"],
        "design": ["تصميم", "design", "graphic"],
        "modded": ["معدل", "modified", "modded", "tweak"],
        "ai": ["ذكاء", "artificial"]
    ]

    private static func matches(_ app: RepoApp, category key: String) -> Bool {
        guard let keywords = categoryKeywords[key] else { return true }
        let text = (app.category ?? "").lowercased()
        guard !text.isEmpty else { return false }
        if keywords.contains(where: { text.contains($0) }) { return true }
        // "AI" must be a whole word so it does not match "mail" or "main".
        return key == "ai" && text.split(whereSeparator: { !$0.isLetter }).contains("ai")
    }

    /// One row of the filter menu: a checkmark marks the selected category.
    @ViewBuilder
    private func categoryButton(_ key: String, ar: String, en: String) -> some View {
        let title = AppLanguage.usesArabicScript(languageCode) ? ar : en
        Button {
            selectedCategory = key
        } label: {
            if selectedCategory == key {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    /// Games-tab filter: only billiards / pool games.
    private static func isBilliards(_ app: RepoApp) -> Bool {
        let text = "\(app.name) \(app.category ?? "")".lowercased()
        return ["8 ball", "pool", "billiard", "بليارد"].contains { text.contains($0) }
    }

    /// "All" shows every source; "iQ" and "Jailbreak" show only their own file.
    private func matchesSelectedCategory(_ repo: Repository) -> Bool {
        let url = repo.url.absoluteString
        // Games tab: only the games file. Apps tab: never the games file.
        if isGames { return url == Self.gamesSourceURL }
        if url == Self.gamesSourceURL { return false }
        switch selectedCategory {
        case "iq", "jailbreak":
            return Self.categorySources[selectedCategory]?.contains(url) ?? false
        default:
            return true
        }
    }

    private func refreshDisplayedApps() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var result: [RepoApp]
        if query.isEmpty {
            // Search tab stays empty until something is typed.
            result = isSearchTab ? [] : allApps
        } else if isSearchTab {
            // Direct name matches first, then everything else.
            var first: [RepoApp] = []
            var rest: [RepoApp] = []
            for app in allApps {
                if AppSearchMatcher.nameMatches(app.name, query: query) {
                    first.append(app)
                } else if AppSearchMatcher.otherMatches(app, query: query) {
                    rest.append(app)
                }
            }
            result = first + rest
        } else {
            result = allApps.filter { app in
                app.name.localizedCaseInsensitiveContains(query) ||
                (app.developerName?.localizedCaseInsensitiveContains(query) ?? false) ||
                (app.localizedDescription?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }
        displayedApps = result
    }

    var body: some View {
        if isSearchTab {
            searchBody
        } else {
            storefrontBody
        }
    }

    // MARK: Search tab

    private var searchBody: some View {
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // Room for the pinned bar, only before typing. Results
                    // start right under the status bar.
                    if query.isEmpty {
                        Color.clear.frame(height: 40 + 12)
                    }
                    LazyVStack(spacing: 0) {
                        ForEach(displayedApps.indices, id: \.self) { index in
                            appRow(displayedApps[index])
                                .padding(.horizontal, T.pad)
                                .transaction { $0.animation = nil }
                        }
                    }
                }
                .padding(.bottom, 40)
            }
            .overlay(alignment: .top) { if query.isEmpty { searchTopBar } }
            .overlay {
                if query.isEmpty {
                    searchPlaceholder(
                        icon: "magnifyingglass",
                        text: isArabic ? "ابحث عن التطبيقات والألعاب" : "Search apps and games")
                } else if displayedApps.isEmpty {
                    searchPlaceholder(
                        icon: "magnifyingglass",
                        text: isArabic ? "لا توجد نتائج" : "No results")
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .searchable(text: $searchText,
                        prompt: Text(isArabic ? "ابحث عن التطبيقات" : "Search apps"))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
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
            .task(id: searchText) {
                do {
                    try await Task.sleep(nanoseconds: 120_000_000)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                refreshDisplayedApps()
            }
            .fullScreenCover(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
            }
            .sheet(item: $customizeApp) { app in
                AppCustomizeSheet(app: app) { name, bundleID, iconURL in
                    startCopies(app, count: 1, customName: name, customBundleID: bundleID, customIconURL: iconURL)
                }
            }
            .alert(
                isArabic ? "تعذر تثبيت التطبيق" : "App Installation Failed",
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
                Button(isArabic ? "حسناً" : "OK", role: .cancel) {
                    repositories.downloadError = nil
                    repositories.installError = nil
                }
            } message: {
                Text(repositories.downloadError ?? repositories.installError ?? "")
            }
        }
    }

    /// Same top bar as the Today page: round logo (Settings) on the left and a
    /// glass title capsule on the right.
    private var searchTopBar: some View {
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        return HStack(spacing: 12) {
            Button {
                ForgeInteractionFeedback.playLightHaptic()
                router.isPresented = false
                router.isSettingsPresented = true
            } label: {
                Image("KsignLogo")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 36, height: 36)
                    .clipShape(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(GlassTactileButtonStyle())
            .fLiquidGlassPill(in: Circle())
            .accessibilityLabel("Settings")

            Spacer(minLength: 8)

            Text(isArabic ? "بحث" : "Search")
                .font(T.sans(28, .heavy))
                .foregroundColor(T.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 69, height: 44)
                .contentShape(Capsule())
                .fLiquidGlassPill(in: Capsule())
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        // Logo left, title right in every language (same as Today).
        .environment(\.layoutDirection, .leftToRight)
    }

    private func searchPlaceholder(icon: String, text: String) -> some View {
        VStack(spacing: 15) {
            Image(systemName: icon)
                .font(.system(size: 40, weight: .light))
                .foregroundColor(T.ink3.opacity(0.65))
            Text(text)
                .font(T.sans(14.7, .medium))
                .foregroundColor(Color(red: 0.557, green: 0.557, blue: 0.576))
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .offset(y: 27)
        .allowsHitTesting(false)
    }

    // MARK: Storefront (Apps / Games tabs)

    private var storefrontBody: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            // Search now lives in its own Search tab.
                            Color.clear.frame(height: 12)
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
                    // Fades rows under the status bar only, never over the capsules.
                    Color.clear
                        .frame(height: 0)
                        .background {
                            LinearGradient(
                                colors: [T.bg.opacity(0.88), T.bg.opacity(0.45), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .ignoresSafeArea(edges: .top)
                        }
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
            .fullScreenCover(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
            }
            .sheet(item: $customizeApp) { app in
                AppCustomizeSheet(app: app) { name, bundleID, iconURL in
                    startCopies(app, count: 1, customName: name, customBundleID: bundleID, customIconURL: iconURL)
                }
            }
            .topActionSheets(showSettings: $showSettings, showLibrary: $showLibrary)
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
                .font(.system(size: 28, weight: .medium))
                .foregroundColor(iconColor)
                .frame(width: 53, height: 44)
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

        // Glass pill on the right: download → Signing screen, filter → category menu.
        let download = Button {
            ForgeInteractionFeedback.playLightHaptic()
            showLibrary = true
        } label: {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 28, weight: .medium))
                .foregroundColor(iconColor)
                .frame(width: 50, height: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(isArabic ? "التوقيع" : "Signing")

        let filter = Menu {
            if isGames {
                // Games menu has only this one option (toggle on / off).
                Button {
                    selectedCategory = selectedCategory == "billiards" ? "all" : "billiards"
                } label: {
                    if selectedCategory == "billiards" {
                        Label(isArabic ? "بلياردو" : "Billiards", systemImage: "checkmark")
                    } else {
                        Text(isArabic ? "بلياردو" : "Billiards")
                    }
                }
            } else {
            categoryButton("all", ar: "الكل", en: "All")
            categoryButton("communication", ar: "تطبيقات التواصل", en: "Communication Apps")
            categoryButton("entertainment", ar: "تطبيقات الترفيه", en: "Entertainment Apps")
            categoryButton("design", ar: "تطبيقات التصميم", en: "Design Apps")
            categoryButton("jailbreak", ar: "تطبيقات الجلبريك", en: "Jailbreak Apps")
            categoryButton("modded", ar: "تطبيقات المعدلة", en: "Modded Apps")
            categoryButton("ai", ar: "تطبيقات الذكاء الاصطناعي", en: "AI Apps")
            categoryButton("iq", ar: "أدوات iQ", en: "iQ Tools")
            }
        } label: {
            // Any category except "All": green capsule behind the filter icon.
            let isFiltered = selectedCategory != "all"
            ZStack {
                if isFiltered {
                    Capsule()
                        .fill(Color(red: 0.38, green: 0.87, blue: 0.47))
                        .frame(width: 28, height: 28)
                        .transition(.scale.combined(with: .opacity))
                }
                Image(systemName: isFiltered ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle")
                    .font(.system(size: isFiltered ? 14 : 28, weight: isFiltered ? .bold : .medium))
                    .foregroundColor(isFiltered ? Color.black.opacity(0.85) : iconColor)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isFiltered)
            .frame(width: 50, height: 44)
            .contentShape(Capsule())
        }
        // Neutral glass tint: the checkmark in the menu must not take the
        // accent color chosen in Appearance.
        .tint(T.isDark ? Color.white : Color.black)

        let pill = HStack(spacing: 3) {
            download
            filter
        }
        .frame(width: 103, height: 44)
        .fLiquidGlassPill(in: Capsule())

        return HStack(spacing: 12) {
            bell
            Spacer(minLength: 8)
            pill
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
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
            Image(systemName: isGames ? "gamecontroller" : "square.grid.2x2")
                .font(.system(size: 20))
                .foregroundColor(T.ink3)
            Text(AppLanguage.usesArabicScript(languageCode)
                 ? (isGames ? "لا توجد ألعاب بعد" : "لا توجد تطبيقات بعد")
                 : (isGames ? "No games yet" : "No apps yet"))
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
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        return HStack(spacing: 14) {
            Button {
                selectedApp = app
            } label: {
                HStack(spacing: 10) {
                    CachedAppIcon(url: app.iconURL, size: iconSize, cornerRadius: isSearchTab ? 12 : 13)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name)
                            .font(T.sans(isSearchTab ? 17 : 20, .bold))
                            .foregroundColor(T.ink)
                            .lineLimit(1)
                        // Category and version under the name, like the
                        // reference screenshot (all lists, not only games).
                        let subtitle = [app.category, app.version]
                            .compactMap { $0 }
                            .filter { !$0.isEmpty }
                            .joined(separator: " • ")
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(T.sans(isSearchTab ? 14 : 16, .medium))
                                .foregroundColor(T.ink3)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            getButton(app)
        }
        .padding(.horizontal, isSearchTab ? 0 : 2)
        .padding(.vertical, isSearchTab ? 16.5 : 15.5)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            // Hairline under the row (hidden, like the reference screenshot).
            if isSearchTab || Self.showRowDivider {
                rowDivider
            }
        }
        // Search results also have a line above the first row.
        .overlay(alignment: .top) {
            if isSearchTab && app.id == displayedApps.first?.id {
                rowDivider
            }
        }
        // Long press lifts the whole row, like the system context menu.
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contextMenu {
            // Repeat / Customize only in "Install from Server" mode. An empty
            // menu means a long press does nothing.
            if installMethod != "device" {
                Menu {
                    ForEach(1...5, id: \.self) { count in
                        Button {
                            ForgeInteractionFeedback.playLightHaptic()
                            startCopies(app, count: count)
                        } label: {
                            NeutralMenuLabel(title: isArabic ? "نسخة \(count)" : "Copy \(count)",
                                             icon: "\(count).circle")
                        }
                    }
                } label: {
                    NeutralMenuLabel(title: isArabic ? "تكرار التطبيق" : "Repeat App",
                          icon: "plus.square.on.square")
                }
                Button {
                    ForgeInteractionFeedback.playLightHaptic()
                    customizeApp = app
                } label: {
                    NeutralMenuLabel(title: isArabic ? "تخصيص التطبيق" : "Customize App",
                          icon: "slider.horizontal.3")
                }
            }
        }
    }

    private var iconSize: CGFloat { isSearchTab ? 50 : Self.rowIconSize }

    /// Thin line that stops before the icon.
    private var rowDivider: some View {
        Rectangle()
            .fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
            .frame(height: 1)
            .padding(.leading, isSearchTab ? iconSize + 10 : 2 + iconSize + 10)
            .padding(.trailing, isSearchTab ? 0 : 2)
    }

    /// Creates `count` separately signed copies one after another. A custom
    /// name / bundle ID (from the Customize sheet) is only used for one copy.
    private func startCopies(_ app: RepoApp, count: Int, customName: String? = nil, customBundleID: String? = nil, customIconURL: URL? = nil) {
        guard app.downloadURL != nil, repositories.activeInstallID == nil else { return }
        Task {
            await MainActor.run { repositories.installError = nil }
            for _ in 0..<max(count, 1) {
                await repositories.download(
                    app,
                    asAdditionalCopy: true,
                    customName: customName,
                    customBundleID: customBundleID,
                    customIconURL: customIconURL
                )
                // Stop if the download failed or was cancelled.
                let started = await MainActor.run {
                    repositories.activeInstallID != nil && repositories.downloadError == nil && repositories.installError == nil
                }
                if !started { break }
                // Wait for signing + installing of this copy before the next one.
                while await MainActor.run(body: { repositories.activeInstallID != nil }) {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    if Task.isCancelled { break }
                }
                let failed = await MainActor.run {
                    repositories.installError != nil || repositories.downloadError != nil
                }
                if failed { break }
            }
        }
    }

    /// App icon size in the list rows.
    private static let rowIconSize: CGFloat = 56
    /// Set to true to bring back the thin line between rows.
    private static let showRowDivider = false

    /// Colour of the install button text: follows the accent colour in Settings.
    private var getButtonColor: Color { Color(hex: accentHex) }

    @AppStorage("app.installMethod") private var installMethod = "server"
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
                    InstallStopRing(progress: repositories.ringProgress, color: getButtonColor)
                } else {
                    Text(installMethod == "device"
     ? (isArabic ? "تنزيل" : "DOWNLOAD")
     : (isArabic ? "تثبيت" : "GET"))
    .minimumScaleFactor(0.7)
    .lineLimit(1)
                        .font(T.sans(isArabic ? (isSearchTab ? 14 : 15) : 12, .bold))
                }
            }
            .foregroundColor(getButtonColor)
            .frame(width: isSearchTab ? 67 : 75, height: isSearchTab ? 27 : 30)
            .background(
                isLoading ? Color.clear
                    : (T.isDark ? Color(red: 0.08, green: 0.08, blue: 0.09) : Color.black.opacity(0.06)),
                in: Capsule()
            )
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.52 : 1)
    }
}

/// Search that understands Arabic: ignores hamza / ta marbuta / harakat and
/// spaces, and can find an English name typed with Arabic letters.
private enum AppSearchMatcher {
    static func nameMatches(_ name: String, query: String) -> Bool {
        let q = normalize(query)
        guard !q.isEmpty else { return false }
        if normalize(name).contains(q) { return true }

        // Sound match, e.g. "سي فو" finds "Sifu".
        guard query.unicodeScalars.contains(where: { (0x0600...0x06FF).contains($0.value) }) else { return false }
        let sound = skeleton(query)
        guard sound.count >= 2 else { return false }
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let candidates = ([name] + words).map { skeleton($0) }
        // Two letters must match exactly, otherwise there are too many results.
        return candidates.contains { sound.count == 2 ? $0 == sound : $0.hasPrefix(sound) }
    }

    static func otherMatches(_ app: RepoApp, query: String) -> Bool {
        let q = normalize(query)
        guard !q.isEmpty else { return false }
        return [app.developerName, app.category, app.localizedDescription]
            .compactMap { $0 }
            .contains { normalize($0).contains(q) }
    }

    private static let letterForms: [Character: Character] = [
        "أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا", "ة": "ه", "ى": "ي",
        "ئ": "ي", "ؤ": "و", "ی": "ي", "ک": "ك",
        "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
        "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9"
    ]

    private static func normalize(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.lowercased().unicodeScalars {
            switch scalar.value {
            case 0x0640, 0x064B...0x0652, 0x0670: continue // tatweel and harakat
            default: scalars.append(scalar)
            }
        }
        return String(String(scalars).compactMap { character -> Character? in
            character.isWhitespace ? nil : (letterForms[character] ?? character)
        })
    }

    /// Consonant sounds shared by both alphabets; vowels are dropped.
    private static let sounds: [Character: String] = [
        "ب": "b", "پ": "b", "ت": "t", "ث": "t", "ط": "t", "ج": "j", "چ": "j",
        "غ": "j", "گ": "j", "ح": "h", "ه": "h", "خ": "k", "ك": "k", "ق": "k",
        "د": "d", "ذ": "d", "ض": "d", "ر": "r", "ز": "z", "ظ": "z", "س": "s",
        "ش": "s", "ص": "s", "ف": "f", "ڤ": "f", "ل": "l", "م": "m", "ن": "n",
        "b": "b", "p": "b", "t": "t", "j": "j", "g": "j", "h": "h", "k": "k",
        "c": "k", "q": "k", "x": "ks", "d": "d", "r": "r", "z": "z", "s": "s",
        "f": "f", "v": "f", "l": "l", "m": "m", "n": "n"
    ]

    private static func skeleton(_ text: String) -> String {
        var value = normalize(text)
        for (pair, sound) in [("sh", "s"), ("ph", "f"), ("th", "t"), ("ck", "k")] {
            value = value.replacingOccurrences(of: pair, with: sound)
        }
        var result = ""
        for character in value {
            if character.isNumber {
                result.append(character)
                continue
            }
            for sound in sounds[character] ?? "" where result.last != sound {
                result.append(sound)
            }
        }
        return result
    }
}

/// Menu row whose icon stays white / black instead of taking the accent colour.
struct NeutralMenuLabel: View {
    let title: String
    let icon: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Label {
            Text(title)
        } icon: {
            if let image = UIImage(systemName: icon)?
                .withTintColor(scheme == .dark ? .white : .black, renderingMode: .alwaysOriginal) {
                Image(uiImage: image)
            }
        }
    }
}

// MARK: - Customize App sheet (long-press menu)

/// Bottom sheet opened from the long-press menu: edit the name and Bundle ID of
/// the copy, then "تثبيت التخصيص" starts the download and install.
struct AppCustomizeSheet: View {
    let app: RepoApp
    let onSave: (_ name: String, _ bundleID: String?, _ iconURL: URL?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var name = ""
    @State private var bundleID = ""
    @State private var pickedItem: PhotosPickerItem?
    @State private var pickedImage: UIImage?

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }
    /// Neutral fill for the sheet's buttons (no colours).
    private var accent: Color { T.isDark ? Color(white: 0.30) : Color(white: 0.25) }

    private var sheetFill: Color {
        T.isDark ? Color(red: 0.075, green: 0.075, blue: 0.085) : Color(red: 0.95, green: 0.95, blue: 0.97)
    }
    private var cardStroke: Color {
        T.isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)
    }
    private var fieldFill: Color {
        T.isDark ? Color(white: 0.13) : Color(white: 0.92)
    }

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.gray.opacity(0.55))
                .frame(width: 36, height: 5)
                .padding(.top, 58)
            header
            card
                .padding(.horizontal, 16)
                .padding(.top, 13)
            Button(action: save) {
                Text(isArabic ? "تثبيت التخصيص" : "Install Customization")
                    .font(T.sans(16.5, .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 28)
                    .frame(height: 38)
                    .background(Capsule().fill(accent))
                    .contentShape(Capsule())
            }
            .buttonStyle(GlassTactileButtonStyle())
            .padding(.top, 16)
            Spacer(minLength: 0)
        }
        .background(sheetFill.ignoresSafeArea())
        .presentationDetents([.height(365)])
        .presentationCornerRadius(34)
        .presentationDragIndicator(.hidden)
        .onAppear {
            if name.isEmpty { name = app.name }
            if bundleID.isEmpty { bundleID = app.bundleIdentifier }
        }
        .onChange(of: pickedItem) { _ in
            Task {
                if let data = try? await pickedItem?.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    pickedImage = image
                }
            }
        }
    }

    private var header: some View {
        let close = Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(T.isDark ? .white.opacity(0.85) : .black.opacity(0.7))
                .frame(width: 21, height: 21)
                .background(Circle().fill(T.isDark ? Color(white: 0.28) : Color(white: 0.85)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)

        let title = Text(isArabic ? "تخصيص التطبيق" : "Customize App")
            .font(T.sans(17, .bold))
            .foregroundColor(T.ink)

        return HStack {
            if isArabic {
                close
                Spacer(minLength: 8)
                title
            } else {
                title
                Spacer(minLength: 8)
                close
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 17)
        .padding(.top, 16)
    }

    private var card: some View {
        let fields = VStack(alignment: isArabic ? .trailing : .leading, spacing: 4) {
            Text(isArabic ? "تعديل الاسم" : "Edit name")
                .font(T.sans(11.5, .medium))
                .foregroundColor(T.ink3)
            fieldBox(icon: "pencil", iconColor: T.ink3) {
                TextField(app.name, text: $name)
                    .autocorrectionDisabled()
            }
            Text(isArabic ? "تعديل البندل" : "Edit bundle ID")
                .font(T.sans(11.5, .medium))
                .foregroundColor(T.ink3)
                .padding(.top, 3)
            fieldBox(icon: "number", iconColor: T.ink3) {
                TextField(app.bundleIdentifier.isEmpty ? "com.example.app" : app.bundleIdentifier,
                          text: $bundleID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }

        return HStack(alignment: .center, spacing: 14) {
            if isArabic {
                fields
                iconPicker
            } else {
                iconPicker
                fields
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(13.5)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(cardStroke, lineWidth: 1)
        )
    }

    private func fieldBox<Content: View>(icon: String, iconColor: Color,
                                         @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            content()
                .font(T.sans(13.5, .bold))
                .foregroundColor(T.ink)
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(iconColor)
        }
        .padding(.horizontal, 10.5)
        .frame(height: 31)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fieldFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(cardStroke, lineWidth: 1))
    }

    private var iconPicker: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let pickedImage {
                    Image(uiImage: pickedImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                } else {
                    CachedAppIcon(url: app.iconURL, size: 64, cornerRadius: 15)
                }
            }
            PhotosPicker(selection: $pickedItem, matching: .images) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(accent.opacity(0.9)))
                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1))
            }
            .offset(x: -3, y: 3)
        }
        .frame(width: 64, height: 64)
    }

    private func save() {
        let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let typedBundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        // Keeping the original Bundle ID would overwrite the original app, so in
        // that case a unique copy identifier is generated automatically.
        let customBundle = (typedBundle.isEmpty || typedBundle == app.bundleIdentifier) ? nil : typedBundle
        dismiss()
        onSave(finalName.isEmpty ? app.name : finalName, customBundle, savePickedIcon())
    }

    /// Writes the photo picked from the library to a PNG that the signer can use
    /// as the app icon. Returns nil when no photo was picked.
    private func savePickedIcon() -> URL? {
        guard let pickedImage, let data = pickedImage.pngData() else { return nil }
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("custom-icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("custom-icon-\(UUID().uuidString.prefix(8)).png")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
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
    /// Native-like behaviour: the bar shows while the list moves and fades out shortly after it stops.
    @State private var isActive = false
    @State private var hideTask: Task<Void, Never>?

    private let topInset: CGFloat = 105      // just below the bell / filter capsules
    private let bottomInset: CGFloat = 90    // just above the floating tab bar
    private let thumbHeight: CGFloat = 96
    private let grabWidth: CGFloat = 16      // touch area; stays left of the install buttons
    private let grabMargin: CGFloat = 24     // extra touch room above / below the thumb
    private let dragSpeed: CGFloat = 0.5     // 1 = list follows the finger 1:1, 0.5 = half as fast

    /// Shows the bar and (re)starts the short idle timer after which it fades out.
    private func wake() {
        isActive = true
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled else { return }
            isActive = false
        }
    }

    var body: some View {
        GeometryReader { geo in
            let trackHeight = max(geo.size.height - topInset - bottomInset, thumbHeight + 1)
            let travel = trackHeight - thumbHeight
            let thumbY = topInset + scroll.progress * travel
            let isDragging = dragStartProgress != nil
            let showBar = isDragging || (isActive && scroll.scrolledDistance > 1)

            ZStack(alignment: .topLeading) {
                if itemCount >= 8 {
                    // Same look as the native iOS scroll bar (Settings > Appearance / app details):
                    // thin rounded thumb, soft system gray, fades in/out. Size is unchanged.
                    Capsule()
                        .fill((T.isDark ? Color.white : Color.black).opacity(isDragging ? 0.55 : 0.38))
                        .frame(width: isDragging ? 6 : 3, height: thumbHeight)
                        .offset(x: 3, y: thumbY)
                        .opacity(showBar ? 1 : 0)
                        .animation(.easeOut(duration: showBar ? 0.15 : 0.35), value: showBar)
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
                                        if scroll.scrolledDistance > 24 && grab >= -grabMargin && grab <= thumbHeight + grabMargin {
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
        .onChange(of: scroll.scrolledDistance) { _ in wake() }
        .ignoresSafeArea()
        // The bar stays on the physical left in every language.
        .environment(\.layoutDirection, .leftToRight)
    }
}
