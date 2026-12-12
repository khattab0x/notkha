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

                    card {
                        row(.workCache, symbol: "xmark.square", color: blue)
                        divider
                        row(.networkCache, symbol: "xmark.square", color: blue)
                    }
                    .padding(.top, 12)

                    card {
                        row(.sources, symbol: "xmark.circle", color: blue)
                        divider
                        row(.signedApps, symbol: "xmark.circle", color: blue)
                        divider
                        row(.importedApps, symbol: "xmark.circle", color: blue)
                        divider
                        row(.certificates, symbol: "xmark.circle", color: blue)
                    }
                    .padding(.top, 36)

                    card {
                        row(.settings, symbol: "xmark.octagon", color: red)
                        divider
                        row(.everything, symbol: "xmark.octagon", color: red)
                    }
                    .padding(.top, 36)
                }
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .overlay {
                if let action = pending {
                    confirmDialog(action)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.18), value: pending)
        }
    }

    // MARK: Titles

    private func title(for action: Action) -> String {
        switch action {
        case .workCache:    return tr("Reset Work Cache", "إعادة تعيين ذاكرة التخزين المؤقت للعمل", "ڕێکخستنەوەی کاشی کار")
        case .networkCache: return tr("Reset Network Cache", "إعادة تعيين ذاكرة التخزين المؤقت للشبكة", "ڕێکخستنەوەی کاشی تۆڕ")
        case .sources:      return tr("Reset Sources", "إعادة تعيين المصادر", "ڕێکخستنەوەی سەرچاوەکان")
        case .signedApps:   return tr("Reset Signed Apps", "إعادة تعيين التطبيقات الموقعة", "ڕێکخستنەوەی ئەپە واژووکراوەکان")
        case .importedApps: return tr("Reset Imported Apps", "إعادة تعيين التطبيقات المستوردة", "ڕێکخستنەوەی ئەپە هاوردەکراوەکان")
        case .certificates: return tr("Reset Certificates", "إعادة تعيين الشهادات", "ڕێکخستنەوەی بڕوانامەکان")
        case .settings:     return tr("Reset Settings", "إعادة تعيين الإعدادات", "ڕێکخستنەوەی ڕێکخستنەکان")
        case .everything:   return tr("Reset Everything", "إعادة تعيين الكل", "ڕێکخستنەوەی هەمووی")
        }
    }

    /// Number of items that will be removed (shown under the dialog title).
    private func itemCount(for action: Action) -> Int? {
        switch action {
        case .sources:      return repoStore.repositories.count
        case .signedApps:   return history.records.count
        case .certificates: return certStore.certificates.count + profileStore.profiles.count
        case .importedApps:
            let items = (try? FileManager.default.contentsOfDirectory(at: stagingDir, includingPropertiesForKeys: nil)) ?? []
            return items.filter { $0.pathExtension.lowercased() == "ipa" }.count
        default:            return nil
        }
    }

    // MARK: Building blocks

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(
                Color(light: "FFFFFF", dark: "1C1C1E"),
                in: RoundedRectangle(cornerRadius: 28, style: .continuous)
            )
            .padding(.horizontal, 20)
    }

    private var divider: some View {
        Rectangle()
            .fill(T.rule2)
            .frame(height: AppStroke.hairline)
            // Starts 20pt from the card edge on the text side and stops
            // 60pt from the edge on the icon side (before the icon column).
            .padding(.leading, isArabic ? 20 : 60)
            .padding(.trailing, isArabic ? 60 : 20)
            .environment(\.layoutDirection, .leftToRight)
    }

    private func row(_ action: Action, symbol: String, color: Color) -> some View {
        let icon = Image(systemName: symbol)
            .font(.system(size: 22, weight: .regular))
            .foregroundColor(color)
            .frame(width: 24)
        let label = Text(title(for: action))
            .font(T.sans(17, .medium))
            .foregroundColor(color)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

        return Button {
            pending = action
        } label: {
            HStack(spacing: 16) {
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
            .padding(.horizontal, 20)
            .frame(height: 54)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Confirmation dialog

    private func confirmDialog(_ action: Action) -> some View {
        let align: HorizontalAlignment = isArabic ? .trailing : .leading
        let textAlign: TextAlignment = isArabic ? .trailing : .leading

        let cancel = dialogButton(tr("Cancel", "إلغاء", "پاشگەزبوونەوە"), color: .white) {
            pending = nil
        }
        let proceed = dialogButton(tr("Continue", "متابعة", "بەردەوامبوون"), color: Color(red: 0.96, green: 0.40, blue: 0.37)) {
            perform(action)
            pending = nil
        }

        return ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { pending = nil }

            VStack(alignment: align, spacing: 0) {
                Text(title(for: action))
                    .font(T.sans(20, .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(textAlign)
                    .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
                    .padding(.horizontal, 14)

                if let count = itemCount(for: action) {
                    Text(verbatim: "\(count)")
                        .font(T.sans(18, .medium))
                        .foregroundColor(Color(white: 0.56))
                        .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
                        .padding(.horizontal, 14)
                        .padding(.top, 7)
                }

                Text(tr("This action can't be undone. Do you want to continue?",
                        "لا يمكن التراجع عن هذا الإجراء. هل تريد المتابعة؟",
                        "ئەم کردارە ناگەڕێتەوە. دەتەوێت بەردەوام بیت؟"))
                    .font(T.sans(17, .medium))
                    .foregroundColor(Color(white: 0.56))
                    .multilineTextAlignment(textAlign)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
                    .padding(.horizontal, 14)
                    .padding(.top, itemCount(for: action) == nil ? 9 : 0)

                // Physical layout: Arabic → Cancel on the right, Continue on the left.
                HStack(spacing: 8) {
                    if isArabic { proceed; cancel } else { cancel; proceed }
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.top, 20)
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.top, 20)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .frame(maxWidth: 319)
            .background {
                RoundedRectangle(cornerRadius: 38, style: .continuous)
                    .fill(Color(red: 0.15, green: 0.155, blue: 0.165))
                    .overlay(
                        RoundedRectangle(cornerRadius: 38, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7)
                    )
            }
            .padding(.horizontal, 24)
        }
    }

    private func dialogButton(_ text: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(T.sans(20, .semibold))
                .foregroundColor(color)
                .frame(maxWidth: .infinity)
                .frame(height: 47)
                .background(Color(white: 0.25), in: Capsule())
        }
        .buttonStyle(.plain)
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
            "app.installMethod", "app.language", "app.language.userSelected", "app.appearance", "app.accentHex",
            "settings.allowCellular", "settings.autoRefreshSources",
            "settings.notifications", "settings.notifications.scope"
        ]
        keys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
    }
}
