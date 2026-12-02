import SwiftUI

/// Today tab — shows only the recently updated apps, with their count.
/// Sizes and spacing follow the reference screenshot (393 pt wide screen).
struct TodayView: View {
    @EnvironmentObject private var repositories: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("settings.autoRefreshSources") private var autoRefresh = true

    @State private var selectedApp: RepoApp?
    @EnvironmentObject private var router: LibraryRouter
    @State private var recentApps: [RepoApp] = []
    @State private var didInitialRefresh = false

    // MARK: Tuning

    /// An app counts as "recently updated" when its current version is at most
    /// this many days old.
    private let recentWindowDays = 30
    /// If no app falls inside the window (sources without fresh dates), the
    /// newest N dated apps are shown instead so the page is never empty.
    private let fallbackCount = 30

    // Layout (pt), measured from the reference screenshot.
    private let sideMargin: CGFloat = 18
    private let iconSize: CGFloat = 50
    private let iconToText: CGFloat = 16
    private let rowHeight: CGFloat = 86

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var allApps: [RepoApp] {
        repositories.repositories.flatMap { repo in
            repositories.catalog[repo.id]?.apps ?? []
        }
    }

    private var panelFill: Color {
        T.isDark ? Color(white: 0.11) : Color(white: 0.93)
    }

    private let actionBlue = Color(red: 0.23, green: 0.51, blue: 0.96)

    // MARK: Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    header

                    if recentApps.isEmpty {
                        if didInitialRefresh { emptyState }
                    } else {
                        ForEach(recentApps.indices, id: \.self) { index in
                            appRow(recentApps[index])
                                .transaction { $0.animation = nil }
                        }
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [T.bg.opacity(0.98), T.bg.opacity(0.72), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 92)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
            }
            .task {
                guard !didInitialRefresh else { return }
                while !repositories.catalogCacheLoaded {
                    try? await Task.sleep(nanoseconds: 20_000_000)
                }
                await rebuildRecent()
                didInitialRefresh = true
                if autoRefresh {
                    await refreshAll()
                    await rebuildRecent()
                }
            }
            .onAppear {
                // Sources may have been added / removed on another tab.
                if didInitialRefresh {
                    Task { await rebuildRecent() }
                }
            }
            .refreshable {
                await refreshAll()
                await rebuildRecent()
            }
            .sheet(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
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

    // MARK: Data

    private func rebuildRecent() async {
        let apps = allApps
        let days = recentWindowDays
        let fallback = fallbackCount
        let result = await Task.detached(priority: .userInitiated) {
            HomeRecentApps.build(from: apps, days: days, fallback: fallback)
        }.value
        recentApps = result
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

    // MARK: Header

    private var header: some View {
        VStack(spacing: 0) {
            // Top bar: round app icon on the left (opens Settings),
            // translucent glass title "Ksign" on the right.
            HStack(spacing: 0) {
                profileButton
                Spacer(minLength: 8)
                titlePill
            }
            .padding(.horizontal, sideMargin)
            .padding(.top, 8)
            .padding(.bottom, 14)
            // Same physical placement in every language.
            .environment(\.layoutDirection, .leftToRight)

            HStack(spacing: 0) {
                if isArabic {
                    countBadge
                    Spacer(minLength: 8)
                    sectionTitle
                } else {
                    sectionTitle
                    Spacer(minLength: 8)
                    countBadge
                }
            }
            .padding(.horizontal, sideMargin)
            .padding(.top, 10)
            .padding(.bottom, 2)
        }
        // Keep the physical placement stable in every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var titlePill: some View {
        Text(verbatim: "Ksign")
            .font(T.sans(34, .bold))
            .foregroundColor(T.ink)
            .padding(.horizontal, 22)
            .frame(height: 54)
            .fLiquidGlassPill(in: Capsule())
    }

    private var profileButton: some View {
        Button {
            ForgeInteractionFeedback.playLightHaptic()
            router.isPresented = false
            router.isSettingsPresented = true
        } label: {
            Image("iStoreIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(Circle())
                .padding(5)
                .frame(width: 54, height: 54)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(tr("Settings", "الإعدادات", "ڕێکخستنەکان"))
    }

    private var sectionTitle: some View {
        Text(tr("Recently Updated", "محدث مؤخراً", "بەم دواییانە نوێکراونەتەوە"))
            .font(T.sans(30, .bold))
            .foregroundColor(T.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var countBadge: some View {
        Text(verbatim: "\(recentApps.count)")
            .font(T.sans(16, .semibold))
            .foregroundColor(T.ink3)
            .padding(.horizontal, 8)
            .frame(minWidth: 28)
            .frame(height: 22)
            .background(Capsule().fill(panelFill))
    }

    // MARK: Rows

    private func appRow(_ app: RepoApp) -> some View {
        let category = (app.category ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let align: HorizontalAlignment = isArabic ? .trailing : .leading
        let frameAlign: Alignment = isArabic ? .trailing : .leading

        let textColumn = VStack(alignment: align, spacing: 1.5) {
            Text(verbatim: app.name)
                .font(T.sans(17, .semibold))
                .foregroundColor(T.ink)
                .lineLimit(1)
            Text(verbatim: subtitle(for: app))
                .font(T.sans(15, .regular))
                .foregroundColor(T.ink3)
                .lineLimit(1)
            // Third line always reserves its height so rows keep one size.
            Text(verbatim: category.isEmpty ? " " : category)
                .font(T.sans(13, .regular))
                .foregroundColor(T.ink3)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: frameAlign)

        let icon = CachedAppIcon(url: app.iconURL, size: iconSize, cornerRadius: 11.5)

        let info = Button {
            selectedApp = app
        } label: {
            HStack(spacing: iconToText) {
                if isArabic {
                    textColumn
                    icon
                } else {
                    icon
                    textColumn
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        return HStack(spacing: 12) {
            if isArabic {
                getButton(app)
                info
            } else {
                info
                getButton(app)
            }
        }
        .padding(.horizontal, sideMargin)
        .frame(height: rowHeight)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            // Hairline from the screen margin to the text column (not under the icon).
            Rectangle()
                .fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
                .frame(height: 1)
                .padding(.leading, isArabic ? sideMargin : sideMargin + iconSize + iconToText)
                .padding(.trailing, isArabic ? sideMargin + iconSize + iconToText : sideMargin)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func subtitle(for app: RepoApp) -> String {
        let version = (app.version ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let description = (app.localizedDescription ?? "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first(where: { !$0.isEmpty }) ?? ""

        switch (version.isEmpty, description.isEmpty) {
        case (false, false): return "\(version) • \(description)"
        case (false, true): return version
        case (true, false): return description
        case (true, true): return " "
        }
    }

    private func getButton(_ app: RepoApp) -> some View {
        let isLoading = repositories.activeInstallID == app.id
        let isDisabled = app.downloadURL == nil ||
            (repositories.activeInstallID != nil && repositories.activeInstallID != app.id)
        return Button {
            guard !isDisabled else { return }
            ForgeInteractionFeedback.playLightHaptic()
            if repositories.activeInstallID == app.id {
                repositories.cancelInstallAttempt(app.id)
            } else {
                ForgeInteractionFeedback.playPressSound()
                repositories.clearInstalled(app.id)
                Task { await repositories.download(app) }
            }
        } label: {
            Group {
                if isLoading {
                    InstallLoadingAnimation(color: actionBlue)
                } else {
                    Text(tr("GET", "تنزيل", "داگرتن"))
                        .font(T.sans(isArabic ? 19 : 15, .bold))
                        .foregroundColor(actionBlue)
                }
            }
            .frame(width: 77, height: 30)
            .background(panelFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.52 : 1)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 22))
                .foregroundColor(T.ink3)
            Text(tr("No recent updates yet", "لا توجد تحديثات حديثة بعد", "هێشتا نوێکردنەوەی تازە نییە"))
                .font(T.sans(15, .medium))
                .foregroundColor(T.ink)
            Text(tr("Add a source from the Sources tab to see updated apps here.",
                    "أضف مصدراً من تبويب المصادر لتظهر التطبيقات المحدثة هنا.",
                    "سەرچاوەیەک زیاد بکە لە تابی سەرچاوەکان."))
                .font(T.sans(13, .regular))
                .foregroundColor(T.ink3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, sideMargin)
    }
}

/// Builds the "recently updated" list off the main thread (date parsing is
/// slow for large catalogs).
private enum HomeRecentApps {
    nonisolated static func build(from apps: [RepoApp], days: Int, fallback: Int) -> [RepoApp] {
        // One entry per app (same app in several sources → keep the newest).
        var newest: [String: (date: Date, app: RepoApp)] = [:]
        for app in apps {
            guard let date = app.updatedDate else { continue }
            let key = app.favoriteKey
            if let existing = newest[key], existing.date >= date { continue }
            newest[key] = (date, app)
        }

        let sorted = newest.values.sorted { $0.date > $1.date }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        let recent = sorted.filter { $0.date >= cutoff }
        let chosen = recent.isEmpty ? Array(sorted.prefix(fallback)) : recent
        return chosen.map { $0.app }
    }
}
