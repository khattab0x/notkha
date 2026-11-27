import SwiftUI

extension Notification.Name {
    /// Posted after imported apps are wiped so the Library clears its in-memory list.
    static let istoreImportedAppsReset = Notification.Name("istore.importedApps.reset")
}

// MARK: - Reset screen

struct ResetSettingsView: View {
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var certStore: CertificateStore
    @EnvironmentObject private var profileStore: ProfileStore
    @EnvironmentObject private var repoStore: RepositoryStore
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("favorites.ids") private var favoritesRaw = ""

    private enum Action: String, Identifiable {
        case workCache, networkCache
        case sources, signedApps, importedApps, certificates
        case settings, everything
        var id: String { rawValue }
    }

    @State private var pending: Action?
    @State private var statusMessage: String?

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private let blue = Color(red: 0.25, green: 0.56, blue: 1.0)
    private let red = Color(red: 0.95, green: 0.30, blue: 0.27)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForgeBackHeader(title: tr("Reset", "إعادة تعيين", "ڕێکخستنەوە")) { dismiss() }
                        .padding(.horizontal, T.pad)

                    // Caches (no confirmation, nothing user-made is lost)
                    card {
                        row(.workCache, symbol: "xmark.square", color: blue,
                            title: tr("Reset Work Cache", "إعادة تعيين ذاكرة التخزين المؤقت للعمل", "ڕێکخستنەوەی کاشی کار"))
                        divider
                        row(.networkCache, symbol: "xmark.square", color: blue,
                            title: tr("Reset Network Cache", "إعادة تعيين ذاكرة التخزين المؤقت للشبكة", "ڕێکخستنەوەی کاشی تۆڕ"))
                    }
                    .padding(.top, 14)

                    // Data
                    card {
                        row(.sources, symbol: "xmark.circle", color: blue,
                            title: tr("Reset Sources", "إعادة تعيين المصادر", "ڕێکخستنەوەی سەرچاوەکان"))
                        divider
                        row(.signedApps, symbol: "xmark.circle", color: blue,
                            title: tr("Reset Signed Apps", "إعادة تعيين التطبيقات الموقعة", "ڕێکخستنەوەی ئەپە واژووکراوەکان"))
                        divider
                        row(.importedApps, symbol: "xmark.circle", color: blue,
                            title: tr("Reset Imported Apps", "إعادة تعيين التطبيقات المستوردة", "ڕێکخستنەوەی ئەپە هاوردەکراوەکان"))
                        divider
                        row(.certificates, symbol: "xmark.circle", color: blue,
                            title: tr("Reset Certificates", "إعادة تعيين الشهادات", "ڕێکخستنەوەی بڕوانامەکان"))
                    }
                    .padding(.top, 32)

                    // Danger zone
                    card {
                        row(.settings, symbol: "xmark.octagon", color: red,
                            title: tr("Reset Settings", "إعادة تعيين الإعدادات", "ڕێکخستنەوەی ڕێکخستنەکان"))
                        divider
                        row(.everything, symbol: "xmark.octagon", color: red,
                            title: tr("Reset Everything", "إعادة تعيين الكل", "ڕێکخستنەوەی هەمووی"))
                    }
                    .padding(.top, 32)

                    if let statusMessage {
                        Text(statusMessage)
                            .font(T.sans(15, .semibold))
                            .foregroundColor(T.good)
                            .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
                            .environment(\.layoutDirection, .leftToRight)
                            .padding(.horizontal, 28)
                            .padding(.top, 14)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .alert(
                tr("Are you sure?", "هل أنت متأكد؟", "دڵنیایت؟"),
                isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
            ) {
                Button(tr("Reset", "إعادة تعيين", "ڕێکخستنەوە"), role: .destructive) {
                    if let action = pending { perform(action) }
                    pending = nil
                }
                Button(tr("Cancel", "إلغاء", "پاشگەزبوونەوە"), role: .cancel) { pending = nil }
            } message: {
                Text(confirmMessage)
            }
        }
    }

    // MARK: Building blocks

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(
                Color(light: "FFFFFF", dark: "1C1C1E"),
                in: RoundedRectangle(cornerRadius: 26, style: .continuous)
            )
            .padding(.horizontal, T.pad)
    }

    private var divider: some View {
        Rectangle()
            .fill(T.rule2)
            .frame(height: AppStroke.hairline)
            // Starts 18pt from the card edge on the text side and stops
            // 54pt from the edge on the icon side (before the icon column).
            .padding(.leading, isArabic ? 18 : 54)
            .padding(.trailing, isArabic ? 54 : 18)
            .environment(\.layoutDirection, .leftToRight)
    }

    private func row(_ action: Action, symbol: String, color: Color, title: String) -> some View {
        let icon = Image(systemName: symbol)
            .font(.system(size: 22, weight: .regular))
            .foregroundColor(color)
            .frame(width: 22)
        let label = Text(title)
            .font(T.sans(17, .medium))
            .foregroundColor(color)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

        return Button {
            switch action {
            case .workCache, .networkCache: perform(action)
            default: pending = action
            }
        } label: {
            // Physical layout (independent of environment direction):
            // Arabic → icon on the right, text beside it; English → mirrored.
            HStack(spacing: 15) {
                if isArabic {
                    Spacer(minLength: 0)
                    label
                    icon
                } else {
                    icon
                    label
                    Spacer(minLength: 0)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 18)
            .frame(height: 48)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var confirmMessage: String {
        switch pending {
        case .sources:
            return tr("All app sources will be removed.", "سيتم حذف جميع مصادر التطبيقات.", "هەموو سەرچاوەکان دەسڕدرێنەوە.")
        case .signedApps:
            return tr("All signed apps will be deleted.", "سيتم حذف جميع التطبيقات الموقعة.", "هەموو ئەپە واژووکراوەکان دەسڕدرێنەوە.")
        case .importedApps:
            return tr("All imported IPA files will be deleted.", "سيتم حذف جميع ملفات IPA المستوردة.", "هەموو فایلە IPA هاوردەکراوەکان دەسڕدرێنەوە.")
        case .certificates:
            return tr("Certificates and provisioning profiles will be deleted.", "سيتم حذف الشهادات وملفات الحماية.", "بڕوانامەکان و پرۆفایلەکان دەسڕدرێنەوە.")
        case .settings:
            return tr("Language, appearance and other preferences return to defaults.", "ستعود اللغة والمظهر وباقي الإعدادات إلى الافتراضي.", "زمان و ڕووکار و ڕێکخستنەکان دەگەڕێنەوە بۆ بنەڕەت.")
        case .everything:
            return tr("This deletes everything and cannot be undone.", "سيتم حذف كل شيء ولا يمكن التراجع عن ذلك.", "هەموو شتێک دەسڕدرێتەوە و ناگەڕێتەوە.")
        default:
            return ""
        }
    }

    // MARK: Actions

    private func perform(_ action: Action) {
        switch action {
        case .workCache:     clearWorkCache()
        case .networkCache:  clearNetworkCache()
        case .sources:       resetSources()
        case .signedApps:    history.deleteAllSignedApps()
        case .importedApps:  resetImportedApps()
        case .certificates:  resetCertificates()
        case .settings:      resetSettings()
        case .everything:
            clearWorkCache()
            clearNetworkCache()
            resetSources()
            history.deleteAllSignedApps()
            resetImportedApps()
            resetCertificates()
            favoritesRaw = Favorites.cleared()
            resetSettings()
        }
        statusMessage = tr("Done.", "تمت إعادة التعيين.", "ڕێکخستنەوە تەواو بوو.")
    }

    private var stagingDir: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("iStore", isDirectory: true)
    }

    private func clearWorkCache() {
        CleanupManager.shared.cleanNow {}
        let tmp = stagingDir.appendingPathComponent("tmp", isDirectory: true)
        if let items = try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) {
            for item in items { try? FileManager.default.removeItem(at: item) }
        }
    }

    private func clearNetworkCache() {
        URLCache.shared.removeAllCachedResponses()
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.removeItem(at: support.appendingPathComponent("repository-catalog-cache.json"))
        repoStore.catalog = [:]
        repoStore.fetchError = [:]
    }

    private func resetSources() {
        for repo in repoStore.repositories { repoStore.remove(repo) }
    }

    private func resetImportedApps() {
        if let items = try? FileManager.default.contentsOfDirectory(at: stagingDir, includingPropertiesForKeys: nil) {
            for item in items where item.pathExtension.lowercased() == "ipa" {
                try? FileManager.default.removeItem(at: item)
            }
        }
        NotificationCenter.default.post(name: .istoreImportedAppsReset, object: nil)
    }

    private func resetCertificates() {
        for cert in certStore.certificates { certStore.delete(cert) }
        for profile in profileStore.profiles { profileStore.delete(profile) }
    }

    private func resetSettings() {
        let keys = [
            "app.language", "app.language.userSelected", "app.appearance", "app.accentHex",
            "settings.allowCellular", "settings.autoRefreshSources",
            "settings.notifications", "settings.notifications.scope"
        ]
        keys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
    }
}
