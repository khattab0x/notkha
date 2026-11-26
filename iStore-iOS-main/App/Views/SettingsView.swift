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
    /// UserDefaults key holding `[favoriteKey: timeIntervalSince1970]` so the
    /// Favorites screen can sort by the date each app was added.
    static let addedAtKey = "favorites.addedAt"

    static func ids(_ raw: String) -> Set<String> {
        Set(raw.split(separator: "\n").map(String.init))
    }

    static func addedDates() -> [String: Double] {
        guard let data = UserDefaults.standard.data(forKey: addedAtKey),
              let dict = try? JSONDecoder().decode([String: Double].self, from: data)
        else { return [:] }
        return dict
    }

    private static func saveAddedDates(_ dict: [String: Double]) {
        if let data = try? JSONEncoder().encode(dict) {
            UserDefaults.standard.set(data, forKey: addedAtKey)
        }
    }

    static func toggled(_ id: String, in raw: String) -> String {
        var set = ids(raw)
        var dates = addedDates()
        if set.contains(id) {
            set.remove(id)
            dates[id] = nil
        } else {
            set.insert(id)
            dates[id] = Date().timeIntervalSince1970
        }
        saveAddedDates(dates)
        return set.sorted().joined(separator: "\n")
    }

    /// Removes several favorites at once (Edit mode → trash).
    static func removed(_ keys: Set<String>, from raw: String) -> String {
        let set = ids(raw).subtracting(keys)
        var dates = addedDates()
        keys.forEach { dates[$0] = nil }
        saveAddedDates(dates)
        return set.sorted().joined(separator: "\n")
    }

    /// "Delete all favorites".
    static func cleared() -> String {
        saveAddedDates([:])
        return ""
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
    /// true when presented as a sheet from the Apps tab (shows a close button).
    var showsCloseButton: Bool = false

    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var history: HistoryStore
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
            .overlay {
                if showsCloseButton {
                    ZStack(alignment: .topTrailing) {
                        Color.clear
                        GlassBackButton(
                            action: { dismiss() },
                            symbolName: "xmark",
                            mirrorsInRTL: false
                        )
                        .padding(.top, 12)
                        .padding(.trailing, 12)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
            }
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
    var showsBackButton: Bool = true
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss

    @ViewBuilder
    var body: some View {
        let screen = NavigationStack {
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
        if showsBackButton {
            screen.floatingGlassBackButton(action: { dismiss() })
        } else {
            screen
        }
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
    /// true when shown as its own bottom tab (hides the back button).
    var isRootTab: Bool = false

    private enum SortField: String {
        case added, updated
    }

    @EnvironmentObject private var repositories: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("favorites.ids") private var favoritesRaw = ""
    @AppStorage("favorites.sortField") private var sortFieldRaw = SortField.added.rawValue
    @AppStorage("favorites.sortAscending") private var sortAscending = true

    @State private var selectedApp: RepoApp?
    @State private var isEditing = false
    @State private var selection = Set<String>()
    @State private var confirmDeleteAll = false
    @State private var confirmDeleteSelected = false

    /// Soft purple used for the download button (matches the tab tint).
    private let tint = Color(red: 0.72, green: 0.62, blue: 0.91)

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private var direction: LayoutDirection {
        (AppLanguage(rawValue: languageCode) ?? .english).layoutDirection
    }

    private var cardFill: Color {
        T.isDark ? Color(red: 0.11, green: 0.11, blue: 0.118) : Color(white: 0.94)
    }

    private var buttonFill: Color {
        T.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)
    }

    private var rowHighlight: Color {
        T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08)
    }

    // MARK: Data

    /// One entry per favorited app, even when several sources list the same app.
    private var favoriteApps: [RepoApp] {
        let keys = Favorites.ids(favoritesRaw)
        var seen = Set<String>()
        return repositories.repositories
            .flatMap { repositories.catalog[$0.id]?.apps ?? [] }
            .filter { keys.contains($0.favoriteKey) && seen.insert($0.favoriteKey).inserted }
    }

    private var sortedApps: [RepoApp] {
        let field = SortField(rawValue: sortFieldRaw) ?? .added
        let added = Favorites.addedDates()
        func value(_ app: RepoApp) -> Double {
            switch field {
            case .added: return added[app.favoriteKey] ?? 0
            case .updated: return app.updatedDate?.timeIntervalSince1970 ?? 0
            }
        }
        return favoriteApps.sorted { a, b in
            let va = value(a), vb = value(b)
            if va != vb { return sortAscending ? va < vb : va > vb }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    // MARK: Body

    var body: some View {
        let apps = sortedApps
        return NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    header(hasItems: !apps.isEmpty)
                    if apps.isEmpty {
                        emptyState
                    } else {
                        listCard(apps)
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
            }
            .confirmationDialog(
                tr("Delete all favorites?", "حذف كل المفضلة؟", "هەموو دڵخوازەکان بسڕدرێنەوە؟"),
                isPresented: $confirmDeleteAll,
                titleVisibility: .visible
            ) {
                Button(tr("Delete All", "حذف الكل", "سڕینەوەی هەموو"), role: .destructive) {
                    favoritesRaw = Favorites.cleared()
                    exitEditing()
                }
                Button(tr("Cancel", "إلغاء", "هەڵوەشاندنەوە"), role: .cancel) {}
            }
            .confirmationDialog(
                tr("Remove selected apps from Favorites?",
                   "إزالة التطبيقات المحددة من المفضلة؟",
                   "بەرنامە دیاریکراوەکان لە دڵخواز لابدرێن؟"),
                isPresented: $confirmDeleteSelected,
                titleVisibility: .visible
            ) {
                Button(tr("Remove", "إزالة", "لابردن"), role: .destructive) {
                    favoritesRaw = Favorites.removed(selection, from: favoritesRaw)
                    exitEditing()
                }
                Button(tr("Cancel", "إلغاء", "هەڵوەشاندنەوە"), role: .cancel) {}
            }
        }
        .environment(\.layoutDirection, direction)
    }

    private func exitEditing() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isEditing = false
            selection.removeAll()
        }
    }

    // MARK: Header

    private func header(hasItems: Bool) -> some View {
        VStack(spacing: 0) {
            HStack {
                if !isRootTab {
                    GlassBackButton(action: { dismiss() })
                }
                Spacer(minLength: 0)
                if hasItems {
                    if isEditing { editControls } else { moreMenu }
                }
            }
            .padding(.horizontal, T.pad)
            .padding(.top, 12)
            .frame(minHeight: 56)

            Text(tr("Favorites", "المفضلة", "دڵخوازەکان"))
                .font(T.sans(40, .bold))
                .foregroundColor(T.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, T.pad)
                .padding(.top, 24)
                .padding(.bottom, 16)
        }
    }

    /// "…" button: sort field, direction, Edit, delete all.
    private var moreMenu: some View {
        Menu {
            Menu {
                Picker(selection: $sortFieldRaw) {
                    Text(tr("Date Added", "تاريخ الإضافة", "بەرواری زیادکردن"))
                        .tag(SortField.added.rawValue)
                    Text(tr("Date Updated", "تاريخ التحديث", "بەرواری نوێکردنەوە"))
                        .tag(SortField.updated.rawValue)
                } label: { EmptyView() }
            } label: {
                Label(tr("Sort By", "الفرز حسب", "ڕیزکردن بەپێی"), systemImage: "arrow.up.arrow.down")
            }

            Menu {
                Picker(selection: $sortAscending) {
                    Text(tr("Ascending", "تصاعدي", "بەرەوژوور")).tag(true)
                    Text(tr("Descending", "تنازلي", "بەرەوخوار")).tag(false)
                } label: { EmptyView() }
            } label: {
                Label(tr("Direction", "الاتجاه", "ئاراستە"),
                      systemImage: sortAscending ? "arrow.up" : "arrow.down")
            }

            Divider()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    selection.removeAll()
                    isEditing = true
                }
            } label: {
                Text(tr("Edit", "تعديل", "دەستکاری"))
            }

            Button(role: .destructive) {
                confirmDeleteAll = true
            } label: {
                Label(tr("Delete All Favorites", "حذف كل المفضلة", "سڕینەوەی هەموو دڵخوازەکان"),
                      systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 44, height: 44)
                .fNavigationGlass(in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(tr("More", "المزيد", "زیاتر"))
    }

    /// Edit mode: "Done" + trash (removes the selected apps).
    private var editControls: some View {
        HStack(spacing: 18) {
            Button {
                exitEditing()
            } label: {
                Text(tr("Done", "تم", "تەواو"))
                    .font(T.sans(17, .semibold))
                    .foregroundColor(T.isDark ? .white : .black)
            }
            Button {
                guard !selection.isEmpty else { return }
                confirmDeleteSelected = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(T.isDark ? .white : .black)
                    .opacity(selection.isEmpty ? 0.35 : 1)
            }
            .disabled(selection.isEmpty)
        }
        .padding(.horizontal, 20)
        .frame(height: 44)
        .fNavigationGlass(in: Capsule())
    }

    // MARK: Content

    private var emptyState: some View {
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
        .padding(.horizontal, T.pad)
    }

    /// All favorites live in one rounded card, separated by hairlines.
    private func listCard(_ apps: [RepoApp]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(apps.enumerated()), id: \.element.favoriteKey) { index, app in
                favoriteRow(app, showsDivider: index < apps.count - 1)
            }
        }
        .background(cardFill, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, T.pad)
    }

    private func subtitle(for app: RepoApp) -> String {
        var parts: [String] = []
        if let v = app.version, !v.isEmpty { parts.append(v) }
        if let d = app.localizedDescription?
            .trimmingCharacters(in: .whitespacesAndNewlines), !d.isEmpty {
            parts.append(d.replacingOccurrences(of: "\n", with: " "))
        }
        return parts.joined(separator: " • ")
    }

    private func detailLine(for app: RepoApp) -> String? {
        let text = (app.category ?? app.developerName)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (text?.isEmpty == false) ? text : nil
    }

    private func favoriteRow(_ app: RepoApp, showsDivider: Bool) -> some View {
        let isSelected = selection.contains(app.favoriteKey)
        return HStack(spacing: 12) {
            if isEditing {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundColor(isSelected ? tint : T.ink3)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }

            CachedAppIcon(url: app.iconURL, size: 54, cornerRadius: 13)

            VStack(alignment: .leading, spacing: 3) {
                Text(app.name)
                    .font(T.sans(20, .bold))
                    .foregroundColor(T.ink)
                    .lineLimit(1)
                let sub = subtitle(for: app)
                if !sub.isEmpty {
                    Text(sub)
                        .font(T.sans(15, .medium))
                        .foregroundColor(T.ink3)
                        .lineLimit(1)
                }
                if let line = detailLine(for: app) {
                    Text(line)
                        .font(T.sans(13, .medium))
                        .foregroundColor(T.ink3)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            installButton(app)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(isEditing && isSelected ? rowHighlight : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            if isEditing {
                ForgeInteractionFeedback.playLightHaptic()
                if isSelected { selection.remove(app.favoriteKey) } else { selection.insert(app.favoriteKey) }
            } else {
                selectedApp = app
            }
        }
        .contextMenu {
            if !isEditing {
                Button(role: .destructive) {
                    favoritesRaw = Favorites.toggled(app.favoriteKey, in: favoritesRaw)
                    TopBannerCenter.shared.show(tr("Removed from Favorites", "تمت الإزالة من المفضلة"))
                } label: {
                    Label(tr("Remove from Favorites", "إزالة من المفضلة", "لابردن لە دڵخواز"),
                          systemImage: "heart.slash")
                }
            }
        }
        .overlay(alignment: .bottom) {
            if showsDivider {
                Rectangle()
                    .fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
                    .frame(height: 1)
                    .padding(.horizontal, 16)
            }
        }
    }

    private func installButton(_ app: RepoApp) -> some View {
        let isLoading = repositories.activeInstallID == app.id
        let isDisabled = isEditing || app.downloadURL == nil ||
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
                    InstallLoadingAnimation(color: tint)
                } else {
                    Text(tr("Download", "تنزيل", "داگرتن"))
                        .font(T.sans(isArabic ? 18 : 16, .bold))
                        .foregroundColor(tint)
                }
            }
            .frame(width: 84, height: 34)
            .background(buttonFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(app.downloadURL == nil ? 0.52 : 1)
    }
}
