import SwiftUI

// MARK: - Favorites helper

extension RepoApp {
    /// Unique per catalog entry. `id` is the bundle identifier, which tweaked
    /// variants (YouTube++, YouTube Pro, …) and copies of the same app in several
    /// sources all share, so favoriting by `id` favorited every one of them.
    var favoriteKey: String {
        "\(bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
    }
}

enum Favorites {
    static func ids(_ raw: String) -> Set<String> {
        Set(raw.split(separator: "\n").map(String.init))
    }

    static func toggled(_ id: String, in raw: String) -> String {
        var set = ids(raw)
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        return set.sorted().joined(separator: "\n")
    }
}

// MARK: - Flat (non-glass) row styling for the Settings list

private struct FlatRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private extension View {
    /// Plain solid card, like a native grouped list row: no glass, no gradient, no rim.
    func flatRowSurface() -> some View {
        background(
            Color(red: 0.110, green: 0.110, blue: 0.118),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
    }
}

// MARK: - Settings tab

struct SettingsView: View {
    @Environment(\.forgeTheme) private var T
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var install: InstallController
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var showCleanConfirmation = false
    @State private var isCleaning = false
    @State private var statusMessage: String?

    // Extra row at the end of the list. Change the title or link here.

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var languageName: String {
        switch AppLanguage(rawValue: languageCode) ?? .english {
        case .english: return "English"
        case .arabic: return "العربية"
        case .kurdish: return "کوردی"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    NavigationLink {
                        CertificatesSheet().toolbar(.hidden, for: .navigationBar)
                    } label: {
                        row(tr("Certificate", "الشهادة", "بڕوانامە"))
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface()

                    NavigationLink {
                        LanguageSettingsView().toolbar(.hidden, for: .navigationBar)
                    } label: {
                        row(tr("Language", "اللغة", "زمان"), value: languageName)
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface()

                    NavigationLink {
                        AppSettingsView().toolbar(.hidden, for: .navigationBar)
                    } label: {
                        row(tr("App Settings", "إعدادات التطبيق", "ڕێکخستنەکانی بەرنامە"))
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface()

                    NavigationLink {
                        FavoritesView().toolbar(.hidden, for: .navigationBar)
                    } label: {
                        row(tr("Favorites", "مفضلتي", "دڵخوازەکانم"))
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface()

                    VStack(spacing: 0) {
                        NavigationLink {
                            SourcesView().toolbar(.hidden, for: .navigationBar)
                        } label: {
                            row(tr("App Sources", "مصادر التطبيقات", "سەرچاوەکان"))
                        }
                        divider
                        NavigationLink {
                            UpdatesSheet().toolbar(.hidden, for: .navigationBar)
                        } label: {
                            row(tr("Updates", "التحديثات", "نوێکارییەکان"))
                        }
                        divider
                        NavigationLink {
                            LibraryView { record in
                                install.install(ipa: history.outputURL(for: record),
                                                bundleId: record.bundleId,
                                                version: record.version)
                            }
                            .toolbar(.hidden, for: .navigationBar)
                        } label: {
                            row(tr("App Library", "مكتبة التطبيقات", "کتێبخانە"))
                        }
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface()

                    Button {
                        guard !isCleaning else { return }
                        showCleanConfirmation = true
                    } label: {
                        row(isCleaning
                            ? tr("Cleaning…", "جارٍ التنظيف…", "پاکدەکرێتەوە…")
                            : tr("Clean Files", "تنظيف الملفات", "پاککردنەوەی فایلەکان"))
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface()
                    .disabled(isCleaning)

                    if let statusMessage {
                        Text(statusMessage)
                            .font(T.mono(10))
                            .foregroundColor(T.good)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, T.pad)
                .padding(.top, 30)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .alert(
                tr("Delete app library?", "حذف مكتبة التطبيقات؟", "کتێبخانەی بەرنامەکان بسڕدرێتەوە؟"),
                isPresented: $showCleanConfirmation
            ) {
                Button(tr("Delete", "حذف", "سڕینەوە"), role: .destructive) { cleanFiles() }
                Button(tr("Cancel", "إلغاء", "پاشگەزبوونەوە"), role: .cancel) {}
            } message: {
                Text(tr(
                    "This removes signed IPA files and their records only.",
                    "سيتم حذف ملفات IPA الموقعة وسجلاتها فقط.",
                    "تەنها فایلە واژووکراوەکان و تۆمارەکانیان دەسڕدرێنەوە."
                ))
            }
        }
    }

    private func cleanFiles() {
        isCleaning = true
        statusMessage = nil
        history.deleteAllSignedApps()
        CleanupManager.shared.cleanNow {
            isCleaning = false
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(T.rule)
            .frame(height: AppStroke.hairline)
            .padding(.leading, 16)
    }

    private func row(_ title: String, value: String? = nil, symbol: String? = nil) -> some View {
        HStack(spacing: 12) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(T.ink2)
            }
            Text(title)
                .font(T.sans(17, .semibold))
                .foregroundColor(T.ink)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(T.sans(15, .medium))
                    .foregroundColor(T.ink3)
            }
            Image(systemName: "chevron.forward")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(T.ink3)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Pushed screen shell: centered title + floating round back button
/// (same look as Sources / Library / Updates).
struct ForgeScreen<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                content()
                    .padding(.top, 20)
                    .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .floatingGlassBackButton(action: { dismiss() })
    }
}

// MARK: - Language

struct LanguageSettingsView: View {
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    private let options: [(AppLanguage, String)] = [
        (.english, "English"),
        (.arabic, "العربية"),
        (.kurdish, "کوردی")
    ]

    var body: some View {
        ForgeScreen(title: AppLanguage.pick(languageCode, en: "Language", ar: "اللغة", ku: "زمان")) {
            VStack(spacing: 0) {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index]
                    Button {
                        languageCode = option.0.rawValue
                        UserDefaults.standard.set(true, forKey: "app.language.userSelected")
                    } label: {
                        HStack {
                            Text(option.1)
                                .font(T.sans(17, .semibold))
                                .foregroundColor(T.ink)
                            Spacer()
                            if languageCode == option.0.rawValue {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(T.accent2)
                            }
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if index < options.count - 1 {
                        Rectangle().fill(T.rule).frame(height: AppStroke.hairline).padding(.leading, 16)
                    }
                }
            }
            .flatRowSurface()
            .padding(.horizontal, T.pad)
        }
    }
}

// MARK: - App settings

struct AppSettingsView: View {
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("settings.autoRefreshSources") private var autoRefresh = true
    @AppStorage("settings.notifications") private var notifications = true
    @AppStorage("settings.allowCellular") private var allowCellular = true

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    var body: some View {
        ForgeScreen(title: tr("App Settings", "إعدادات التطبيق", "ڕێکخستنەکانی بەرنامە")) {
            VStack(spacing: 0) {
                toggleRow(tr("Auto Update", "تحديث تلقائي", "نوێکردنەوەی خۆکار"), isOn: $autoRefresh)
                divider
                toggleRow(tr("Notifications", "الإشعارات", "ئاگادارکردنەوەکان"), isOn: $notifications)
                    .onChange(of: notifications) { enabled in
                        if enabled { LocalNotifier.requestPermission() }
                    }
                divider
                toggleRow(tr("Cellular", "خلوي", "داتای مۆبایل"), isOn: $allowCellular)
            }
            .flatRowSurface()
            .padding(.horizontal, T.pad)
        }
    }

    private var divider: some View {
        Rectangle().fill(T.rule).frame(height: AppStroke.hairline).padding(.leading, 16)
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(T.sans(17, .semibold))
                .foregroundColor(T.ink)
        }
        .tint(.green)
        .padding(.horizontal, 16)
        .frame(height: 50)
    }
}

// MARK: - Favorites

struct FavoritesView: View {
    @EnvironmentObject private var repositories: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("favorites.ids") private var favoritesRaw = ""
    @State private var selectedApp: RepoApp?

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    /// One entry per favorited app, even when several sources list the same app.
    private var favoriteApps: [RepoApp] {
        let keys = Favorites.ids(favoritesRaw)
        var seen = Set<String>()
        return repositories.repositories
            .flatMap { repositories.catalog[$0.id]?.apps ?? [] }
            .filter { keys.contains($0.favoriteKey) && seen.insert($0.favoriteKey).inserted }
    }

    private var cardFill: Color {
        T.isDark ? Color(red: 0.11, green: 0.11, blue: 0.118) : Color(white: 0.94)
    }

    private var cardStroke: Color {
        T.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
    }

    var body: some View {
        ForgeScreen(title: tr("Favorites", "مفضلتي", "دڵخوازەکانم")) {
            VStack(spacing: 9) {
                if favoriteApps.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "heart")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundColor(T.ink3)
                        Text(tr("No favorite apps yet", "ماكو تطبيقات بالمفضلة بعد", "هیچ بەرنامەیەکی دڵخواز نییە"))
                            .font(T.sans(18, .bold))
                            .foregroundColor(T.ink)
                        Text(tr("Open an app and tap the heart to save it here.",
                                "افتح التطبيق واضغط القلب حتى تحفظه هنا.",
                                "بەرنامەکە بکەرەوە و دڵ دابگرە بۆ پاشەکەوتکردنی لێرە."))
                            .font(T.sans(14, .medium))
                            .foregroundColor(T.ink3)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .padding(.horizontal, 20)
                    .glassSurface(.card, cornerRadius: 26)
                } else {
                    ForEach(favoriteApps, id: \.favoriteKey) { app in
                        favoriteRow(app)
                    }
                }
            }
            .padding(.horizontal, T.pad)
            .sheet(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
            }
        }
    }

    private func favoriteRow(_ app: RepoApp) -> some View {
        HStack(spacing: 12) {
            Button {
                selectedApp = app
            } label: {
                HStack(spacing: 12) {
                    CachedAppIcon(url: app.iconURL, size: 48, cornerRadius: 12)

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
                Button(role: .destructive) {
                    favoritesRaw = Favorites.toggled(app.favoriteKey, in: favoritesRaw)
                    TopBannerCenter.shared.show(tr("Removed from Favorites", "تمت الإزالة من المفضلة"))
                } label: {
                    Label(tr("Remove from Favorites", "إزالة من المفضلة", "لابردن لە دڵخواز"),
                          systemImage: "heart.slash")
                }
            }

            installButton(app)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(cardFill))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(cardStroke, lineWidth: 1))
    }

    private func installButton(_ app: RepoApp) -> some View {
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
