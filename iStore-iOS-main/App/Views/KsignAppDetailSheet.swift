import SwiftUI

// MARK: - Ksign app detection

extension RepositoryStore {
    /// Developer name shown on the detail page of Ksign's own apps.
    static let ksignDeveloperName = "Ksign"

    /// True for the developer's own apps: apps from the built-in Ksign sources
    /// (iQ / Jailbreak files) or apps whose developer is "Ksign".
    /// Apps imported from other sources keep the standard detail page.
    func isKsignApp(_ app: RepoApp) -> Bool {
        if let developer = app.developerName?.lowercased(), developer.contains("ksign") {
            return true
        }
        for repo in repositories where Self.hiddenSourceURLs.contains(repo.url.absoluteString) {
            let apps = catalog[repo.id]?.apps ?? []
            if apps.contains(where: { $0.id == app.id && $0.name == app.name }) {
                return true
            }
        }
        return false
    }

    /// Name of the source (repository) that lists this app, if known.
    func sourceName(for app: RepoApp) -> String? {
        for repo in repositories {
            guard let source = catalog[repo.id],
                  source.apps.contains(where: { $0.id == app.id && $0.name == app.name })
            else { continue }
            if Self.hiddenSourceURLs.contains(repo.url.absoluteString) { return Self.ksignDeveloperName }
            if let name = source.name, !name.isEmpty { return name }
            return repo.name
        }
        return nil
    }
}

// MARK: - Detail page (App Store style) for Ksign apps

struct KsignAppDetailSheet: View {
    let app: RepoApp

    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @Environment(\.layoutDirection) private var baseDirection
    @AppStorage("favorites.ids") private var favoritesRaw = ""
    @AppStorage("app.accentHex") private var accentHex = "FF3B30"

    @State private var isDownloading = false
    @State private var showCustomizeSheet = false
    @State private var showCompactBar = false
    /// True once the page has scrolled under the top bar (drives the glass + line).
    @State private var isScrolled = false
    @State private var viewerItem: DeviceShotViewerItem?
    @State private var showIPad = false
    // Description translation (nil = original text).
    @State private var translatedLang: String?
    @State private var translations: [String: String] = [:]
    @State private var isTranslating = false

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }
    /// Color of the Install button. Follows Settings > Appearance.
    /// To force the blue from the reference, return Color(red: 0.04, green: 0.52, blue: 1.0).
    private var installColor: Color { Color(red: 0.04, green: 0.52, blue: 1.0) }
    private let sidePad: CGFloat = 16
    private let bannerHeight: CGFloat = 208
    /// Empty space above the header when the app has no banner image
    /// (keeps the header just below the floating back/share buttons).
    private var noBannerTopSpace: CGFloat {
        // device top inset + back/share bar (12 + 39) + gap
        return safeTop + 84
    }

    /// Device top safe-area inset (status bar / Dynamic Island).
    private var safeTop: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.top ?? 47
    }

    /// Fixed height of the buttons row inside the top bar.
    private let topBarRowHeight: CGFloat = 44
    /// Space under the buttons row, before the bar's bottom edge.
    private let topBarBottomPad: CGFloat = 10
    /// Screen Y of the bar's bottom edge: the boundary content stops at.
    private var barBottom: CGFloat { safeTop + topBarRowHeight + topBarBottomPad }
    /// true  = content is cut off at the bar's bottom edge once scrolled (hard boundary).
    /// false = content shows blurred through the bar (like a native nav bar).
    private let clipContentUnderBar = true

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                sheetColor.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 0) {
                        banner
                        header
                        divider.padding(.top, 15)
                        statsRow
                        if !app.screenshotURLs.isEmpty || !app.ipadScreenshotURLs.isEmpty {
                            divider
                            previewSection
                        }
                        if let text = app.localizedDescription, !text.isEmpty {
                            divider
                            descriptionSection(text)
                        }
                        divider
                        infoSection
                    }
                    .padding(.bottom, 70)
                    .background {
                        GeometryReader { geo in
                            Color.clear.preference(key: KsignScrollTopKey.self,
                                                   value: geo.frame(in: .named("ksignScroll")).minY)
                        }
                    }
                    .environment(\.layoutDirection, baseDirection)
                }
                .coordinateSpace(name: "ksignScroll")
                .onPreferenceChange(KsignScrollTopKey.self) { top in
                    let scrolled = top < -10
                    if scrolled != isScrolled { isScrolled = scrolled }
                }
                // Native iOS scroll bar (same as Settings > Appearance),
                // on the left in Arabic / Kurdish.
                .scrollIndicators(.visible)
                .environment(\.layoutDirection, isArabic ? .rightToLeft : baseDirection)
                .ignoresSafeArea(edges: .top)
                .mask {
                    // Hard boundary: once scrolled, nothing is drawn above the bar's bottom edge.
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(Color.black)
                            .opacity(clipContentUnderBar && isScrolled ? 0 : 1)
                            .frame(height: barBottom)
                        Rectangle().fill(Color.black)
                    }
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.2), value: isScrolled)
                }

                topBar
            }
        }
        .presentationBackground { sheetColor }
        .sheet(isPresented: $showCustomizeSheet) {
            AppCustomizeSheet(app: app) { name, bundleID, iconURL in
                startCopies(1, customName: name, customBundleID: bundleID, customIconURL: iconURL)
            }
        }
    }

    // MARK: Colors

    private var sheetColor: Color {
        T.isDark ? Color.black : Color(red: 0.95, green: 0.95, blue: 0.97)
    }
    private var primaryText: Color { T.isDark ? .white : .black }
    private var secondaryText: Color { T.isDark ? .white.opacity(0.55) : .black.opacity(0.5) }
    private var chipFill: Color { T.isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.07) }

    private var divider: some View {
        Rectangle()
            .fill(T.isDark ? Color.white.opacity(0.13) : Color.black.opacity(0.10))
            .frame(height: 0.5)
            .padding(.horizontal, sidePad)
    }

    // MARK: Localization helpers

    private func localized(_ english: String, _ arabic: String) -> String {
        isArabic ? arabic : english
    }

    /// Digits are always shown in English (0-9), even when the UI language is Arabic.
    private func localizedDigits(_ value: String) -> String {
        value
    }

    // MARK: Data

    private var developerText: String {
        if store.isKsignApp(app) { return RepositoryStore.ksignDeveloperName }
        if let name = app.developerName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return "—"
    }

    private var sourceText: String {
        store.sourceName(for: app) ?? developerText
    }

    private var categoryText: String {
        if let category = app.category, !category.isEmpty { return category }
        return localized("Apps", "تطبيقات")
    }

    private var sizeParts: (value: String, unit: String)? {
        guard let size = app.size, size > 0 else { return nil }
        let gigabytes = Double(size) / 1_000_000_000
        if gigabytes >= 1 {
            let v = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), gigabytes)
            return (localizedDigits(v), localized("GB", "غ.ب."))
        }
        let megabytes = Double(size) / 1_000_000
        let v = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), megabytes)
        return (localizedDigits(v), localized("MB", "م.ب."))
    }

    /// Stats-row size: value like "7MB" (always English letters) + caption like "ميجابايت".
    private var sizeStat: (value: String, caption: String)? {
        guard let size = app.size, size > 0 else { return nil }
        let gigabytes = Double(size) / 1_000_000_000
        if gigabytes >= 1 {
            return (trimmed(gigabytes) + "GB", localized("Gigabytes", "غيغابايت"))
        }
        let megabytes = Double(size) / 1_000_000
        return (trimmed(megabytes) + "MB", localized("Megabytes", "ميجابايت"))
    }

    private var updatedText: String? {
        guard let date = app.updatedDate else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return localizedDigits(formatter.string(from: date))
    }

    // MARK: Banner

    private var banner: some View {
        Group {
            if let url = app.bannerURL {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        // Full width, height follows the banner's own ratio.
                        image.resizable().scaledToFit().frame(maxWidth: .infinity)
                    default:
                        blurredIconBackdrop.frame(height: bannerHeight)
                    }
                }
            } else {
                // No banner: plain background, no blurred backdrop.
                Color.clear.frame(height: noBannerTopSpace)
            }
        }
        .frame(maxWidth: .infinity)
        .clipped()
        .allowsHitTesting(false)
    }

    private var blurredIconBackdrop: some View {
        ZStack(alignment: .top) {
            AsyncImage(url: app.iconURL ?? app.screenshotURLs.first) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    Color.gray.opacity(0.25)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: bannerHeight)
            .blur(radius: 40)
            .scaleEffect(1.5)
            .clipped()

            LinearGradient(
                colors: [sheetColor.opacity(0.85), sheetColor.opacity(0.0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 90)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        VStack(spacing: 0) {
            if showCompactBar {
                compactBar.transition(.opacity)
            } else {
                floatingBar.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: topBarRowHeight)
        .padding(.bottom, topBarBottomPad)
        .background { headerGlass }
        .animation(.easeInOut(duration: 0.18), value: showCompactBar)
    }

    /// Same soft glass + hairline as the pinned header in Settings > Appearance.
    /// Shown only while the page is scrolled.
    private var headerGlass: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .overlay(Color(uiColor: .systemBackground).opacity(0.55))
            .overlay(alignment: .bottom) {
                Rectangle().fill(T.rule2).frame(height: AppStroke.hairline)
            }
            .ignoresSafeArea(edges: .top)
            .opacity(isScrolled || showCompactBar ? 1 : 0)
            .animation(.easeInOut(duration: 0.2), value: isScrolled)
    }

    /// Share and back, floating over the banner.
    private var floatingBar: some View {
        let actionsPill = ShareLink(item: app.downloadURL?.absoluteString ?? app.name) {
            // Round glass share button, same size and glass as the back button.
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(primaryText)
                .offset(y: -1)
                .frame(width: 44, height: 44)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(localized("Share", "مشاركة"))

        return HStack {
            if isArabic {
                actionsPill
                Spacer(minLength: 0)
                GlassBackButton(action: { dismiss() })
            } else {
                GlassBackButton(action: { dismiss() })
                Spacer(minLength: 0)
                actionsPill
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 20)
        .padding(.top, 0)
    }

    /// Appears after the header scrolls away: Install + small icon + back.
    private var compactBar: some View {
        let icon = AsyncImage(url: app.iconURL) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                AppIconGridPlaceholder()
            }
        }
        .frame(width: 36, height: 36)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

        return HStack {
            if isArabic {
                compactInstallButton
                Spacer(minLength: 0)
                icon
                Spacer(minLength: 0)
                GlassBackButton(action: { dismiss() })
            } else {
                GlassBackButton(action: { dismiss() })
                Spacer(minLength: 0)
                icon
                Spacer(minLength: 0)
                compactInstallButton
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 20)
        .padding(.top, 0)
        .frame(maxWidth: .infinity)
    }

    private var compactInstallButton: some View {
        installButton(height: 36, showsStatus: false)
            .padding(.horizontal, 3)
            .padding(.vertical, 4)
            .fLiquidGlassPill(in: Capsule())
    }

    // MARK: Header (icon + name + category + Install)

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            appIcon

            VStack(alignment: .leading, spacing: 0) {
                Text(app.name.isEmpty ? "Untitled" : app.name)
                    .font(T.sans(24, .bold))
                    .foregroundColor(primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(categoryText)
                    .font(T.sans(15, .medium))
                    .foregroundColor(secondaryText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    installButton(height: 36)
                        .background {
                            // Watches the button: once it scrolls under the top bar,
                            // the compact bar (Install + icon) takes over.
                            GeometryReader { proxy in
                                let hidden = proxy.frame(in: .named("ksignScroll")).minY < barBottom
                                Color.clear
                                    .onChange(of: hidden) { newValue in
                                        showCompactBar = newValue
                                    }
                            }
                        }
                    moreButton
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 114)
        }
        .padding(.horizontal, sidePad)
        .padding(.top, app.bannerURL == nil ? 0 : 34)
    }

    private var appIcon: some View {
        AsyncImage(url: app.iconURL) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                AppIconGridPlaceholder()
            }
        }
        .frame(width: 114, height: 114)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
        }
    }

    // MARK: More button (Repeat / Customize / Favorite)

    private var isFavorite: Bool {
        Favorites.ids(favoritesRaw).contains(app.favoriteKey)
    }

    /// Round button beside Install. A red heart marks a favorited app.
    private var moreButton: some View {
        Menu {
            installMenu
            Button {
                toggleFavorite()
            } label: {
                NeutralMenuLabel(title: isFavorite ? localized("Remove from Favorites", "إزالة من المفضلة")
                                                   : localized("Favorite", "المفضلة"),
                                 icon: isFavorite ? "heart.slash" : "heart")
            }
        } label: {
            Image(systemName: "square.on.square")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(primaryText)
                .frame(width: 36, height: 36)
                .background(Circle().fill(chipFill))
                .contentShape(Circle())
        }
        .menuOrder(.fixed)
        .overlay(alignment: baseDirection == .rightToLeft ? .topTrailing : .topLeading) {
            if isFavorite {
                Image(systemName: "heart.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.red)
                    .padding(-3)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(localized("More options", "خيارات إضافية"))
    }

    private func toggleFavorite() {
        ForgeInteractionFeedback.playLightHaptic()
        let wasFavorite = isFavorite
        favoritesRaw = Favorites.toggled(app.favoriteKey, in: favoritesRaw)
        TopBannerCenter.shared.show(wasFavorite
            ? localized("Removed from Favorites", "تمت الإزالة من المفضلة")
            : localized("Added to Favorites", "تمت الإضافة إلى المفضلة"))
    }

    // MARK: Install + Repeat

    @AppStorage("app.installMethod") private var installMethod = "server"
    private func installButton(height: CGFloat, showsStatus: Bool = true) -> some View {
        let isInstalling = isDownloading || store.activeInstallID == app.id
        let isDisabled = app.downloadURL == nil ||
            (store.activeInstallID != nil && store.activeInstallID != app.id)
        return Button {
            guard !isDisabled else { return }
            ForgeInteractionFeedback.playLightHaptic()
            if store.activeInstallID == app.id {
                store.cancelInstallAttempt(app.id)
                isDownloading = false
            } else {
                ForgeInteractionFeedback.playPressSound()
                store.clearInstalled(app.id)
                startDownload()
            }
        } label: {
            Group {
                if isInstalling {
                    HStack(spacing: 10) {
                        InstallStopRing(progress: store.ringProgress,
                                        color: Color(hex: accentHex), size: 31)
                        if showsStatus {
                            Text(installStatusText)
                                .font(T.sans(isArabic ? 14 : 13, .bold))
                                .foregroundColor(secondaryText)
                                .lineLimit(1)
                        }
                    }
                } else {
                    Text(installMethod == "device" ? localized("Download", "تنزيل") : localized("Install", "تثبيت"))
                        .font(T.sans(17, .bold))
                        .lineLimit(1)
                }
            }
            .foregroundColor(.white)
            .padding(.horizontal, isInstalling ? 0 : 16)
            .frame(minWidth: isInstalling ? nil : 90)
            .frame(height: height)
            .background(Capsule().fill(isInstalling ? Color.clear : installColor))
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.52 : 1)
        // Long press on Install: Repeat App / Customize App (same as the Apps list).
        .contextMenu { installMenu }
    }

    /// Text beside the ring. Device mode: download time only. Server mode:
    /// "Installing…", then the time left until the iOS install prompt.
    private var installStatusText: String {
        // Ring is full: the app has been handed to iOS.
        if store.activeInstallID == app.id && store.ringProgress >= 1 && installMethod != "device" {
            return localized("Installed", "تم التثبيت")
        }
        if installMethod == "device" {
            return store.activeDownloadID == app.id ? downloadStatus : ""
        }
        // The countdown holds at 1 while waiting for iOS: show the text instead.
        if store.activeDownloadID != app.id && (store.remainingSeconds ?? 0) <= 1 {
            return localized("Installing…", "جاري التثبيت...")
        }
        return downloadStatus
    }

    /// Time left while downloading.
    private var downloadStatus: String {
        guard let seconds = store.remainingSeconds else {
            return installMethod == "device" || store.activeDownloadID == app.id
                ? localized("Downloading…", "جاري التنزيل...")
                : localized("Installing…", "جاري التثبيت...")
        }
        if seconds <= 0 { return "" }
        if seconds < 60 { return localized("\(seconds) sec", "\(seconds) ثانية") }
        let minutes = seconds / 60
        let rest = seconds % 60
        return localized("\(minutes) min \(rest) sec", "\(minutes) دقائق و\(rest) ثانية")
    }

    @ViewBuilder
    private var installMenu: some View {
        let isBusy = isDownloading || store.activeInstallID != nil
        // Shown in both install modes on the details page (the Apps list keeps
        // its own rule).
        if app.downloadURL != nil && !isBusy {
            Menu {
                ForEach(1...5, id: \.self) { count in
                    Button {
                        ForgeInteractionFeedback.playLightHaptic()
                        startCopies(count)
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
                showCustomizeSheet = true
            } label: {
                NeutralMenuLabel(title: isArabic ? "تخصيص التطبيق" : "Customize App",
                      icon: "slider.horizontal.3")
            }
        }
    }

    private func startDownload() {
        isDownloading = true
        Task {
            await AppDownloadsService.recordInstall(for: app)
            await store.download(app, asAdditionalCopy: false)
            await MainActor.run { isDownloading = false }
        }
    }

    /// Creates `count` separately signed copies one after another.
    private func startCopies(_ count: Int, customName: String? = nil, customBundleID: String? = nil, customIconURL: URL? = nil) {
        guard app.downloadURL != nil, store.activeInstallID == nil else { return }
        isDownloading = true
        Task {
            await MainActor.run { store.installError = nil }
            for _ in 0..<max(count, 1) {
                await store.download(
                    app,
                    asAdditionalCopy: true,
                    customName: customName,
                    customBundleID: customBundleID,
                    customIconURL: customIconURL
                )
                let started = await MainActor.run {
                    store.activeInstallID != nil && store.downloadError == nil && store.installError == nil
                }
                if !started { break }
                while await MainActor.run(body: { store.activeInstallID != nil }) {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    if Task.isCancelled { break }
                }
                let failed = await MainActor.run { store.installError != nil || store.downloadError != nil }
                if failed { break }
            }
            await MainActor.run { isDownloading = false }
        }
    }

    // MARK: Stats row (version | age | developer | size | category)

    private let statsSidePad: CGFloat = 26

    /// Width of one stat column. Five columns are wider than the screen, so the row scrolls sideways.
    private let statCellWidth: CGFloat = 86

    /// Category name for the stats row. Empty when the app has no category.
    private var categoryStatText: String {
        app.category?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    // Five columns (version, age, developer, size, category) in a sideways-scrolling row.
    private var statsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 0) {
            statItem(
                title: localized("Version", "الإصدار"),
                value: localizedDigits(app.version ?? "—"),
                symbol: nil,
                caption: nil,
                showStars: true
            )
            statDivider
            statItem(
                title: localized("Age", "العمر"),
                value: "12+",
                symbol: nil,
                caption: localized("Years", "سنة"),
                showStars: false
            )
            statDivider
            statItem(
                title: localized("Developer", "المطور"),
                value: nil,
                symbol: "person.crop.square",
                caption: developerText,
                showStars: false
            )
            statDivider
            statItem(
                title: localized("Size", "الحجم"),
                value: sizeStat?.value ?? "0MB",
                symbol: nil,
                caption: sizeStat?.caption ?? localized("Megabytes", "ميجابايت"),
                showStars: false
            )
            statDivider
            statItem(
                title: localized("Category", "التصنيف"),
                value: nil,
                symbol: "square.grid.2x2",
                caption: categoryStatText,
                showStars: false
            )
        }
        .padding(.horizontal, statsSidePad)
        .padding(.vertical, 21)
        }
        // The page forces vertical indicators visible; keep this row's
        // sideways scroll bar hidden (swipe only).
        .scrollIndicators(.hidden, axes: .horizontal)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(T.isDark ? Color.white.opacity(0.13) : Color.black.opacity(0.10))
            .frame(width: 0.5, height: 39)
    }

    private func statItem(title: String, value: String?, symbol: String?, caption: String?, showStars: Bool) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(T.sans(10, .semibold))
                .foregroundColor(secondaryText)
                .lineLimit(1)
                .frame(height: 19)

            Group {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 19, weight: .regular))
                        .foregroundColor(secondaryText)
                } else {
                    Text(value ?? "—")
                        .font(T.sans(16, .bold))
                        .foregroundColor(secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .frame(height: 27)

            Group {
                if showStars {
                    HStack(spacing: 3.5) {
                        ForEach(0..<5, id: \.self) { _ in
                            Image(systemName: "star.fill")
                                .font(.system(size: 11))
                                .foregroundColor(secondaryText)
                        }
                    }
                } else {
                    Text(caption ?? " ")
                        .font(T.sans(10, .medium))
                        .foregroundColor(secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 2)
                }
            }
            .frame(height: 19)
        }
        .frame(width: statCellWidth)
    }

    private func trimmed(_ v: Double) -> String {
        let s = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), v)
        return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
    }

    // MARK: Preview (screenshots)

    private let phoneShotHeight: CGFloat = 399
    private let padShotHeight: CGFloat = 340

    private var previewSection: some View {
        let phone = app.screenshotURLs
        let pad = app.ipadScreenshotURLs
        let both = !phone.isEmpty && !pad.isEmpty

        return VStack(alignment: .leading, spacing: 14) {
            Text(localized("Preview", "معاينة"))
                .font(T.sans(22, .bold))
                .foregroundColor(primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, sidePad + 1)

            if !phone.isEmpty {
                screenshotStrip(phone, height: phoneShotHeight)
                if both {
                    // iPhone + iPad: collapsed shows both icons, expanded splits them.
                    deviceRow(
                        icons: showIPad ? ["iphone"] : ["iphone", "ipad"],
                        title: showIPad ? "iPhone" : localized("iPhone & iPad", "iPhone و iPad"),
                        chevron: showIPad ? "chevron.up" : "chevron.down"
                    ) {
                        ForgeInteractionFeedback.playLightHaptic()
                        withAnimation(.easeInOut(duration: 0.25)) { showIPad.toggle() }
                    }
                    if showIPad {
                        screenshotStrip(pad, height: padShotHeight)
                            .padding(.top, -2)
                            .transition(.opacity)
                        deviceRow(icons: ["ipad"], title: "iPad", chevron: nil, action: nil)
                            .transition(.opacity)
                    }
                } else {
                    deviceRow(icons: ["iphone"], title: "iPhone", chevron: nil, action: nil)
                }
            } else {
                // Only iPad screenshots in the source.
                screenshotStrip(pad, height: padShotHeight)
                deviceRow(icons: ["ipad"], title: "iPad", chevron: nil, action: nil)
            }
        }
        .padding(.top, 21)
        .padding(.bottom, 21)
        .fullScreenCover(item: $viewerItem) { item in
            ScreenshotViewer(urls: item.urls, startIndex: item.index)
        }
    }

    private func screenshotStrip(_ urls: [URL], height: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                    PreviewShotCard(url: url, height: height, maxWidth: previewCardMaxWidth) {
                        viewerItem = DeviceShotViewerItem(urls: urls, index: index)
                    }
                }
            }
            .padding(.horizontal, sidePad + 4)
        }
        // The page forces vertical indicators visible; keep the strip's
        // horizontal bar hidden.
        .scrollIndicators(.hidden, axes: .horizontal)
        // Matches the viewer: first screenshot on the left,
        // swipe from right to left to see the next one.
        .environment(\.layoutDirection, .leftToRight)
    }

    /// Single screenshot card width: the screen minus the side margins.
    private var previewCardMaxWidth: CGFloat {
        UIScreen.main.bounds.width - 37
    }

    /// Device line under a group of screenshots ("iPhone", "iPad" or both).
    /// With an `action` the whole row toggles and shows the chevron.
    @ViewBuilder
    private func deviceRow(icons: [String], title: String, chevron: String?, action: (() -> Void)?) -> some View {
        let content = HStack(spacing: 8) {
            ForEach(icons, id: \.self) { name in
                Image(systemName: name)
                    .font(.system(size: 15, weight: .regular))
            }
            Text(title)
                .font(T.sans(14, .semibold))
            Spacer(minLength: 0)
            if let chevron {
                Image(systemName: chevron)
                    .font(.system(size: 14, weight: .semibold))
            }
        }
        .foregroundColor(secondaryText)
        .frame(height: 20)
        .padding(.horizontal, sidePad + 4)
        .contentShape(Rectangle())

        if let action {
            Button(action: action) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }

    // MARK: Description

    private func descriptionSection(_ text: String) -> some View {
        let shown = translatedLang.flatMap { translations[$0] } ?? text
        let direction: LayoutDirection? = translatedLang.map { $0 == "en" ? .leftToRight : .rightToLeft }

        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(localized("Description", "الوصف"))
                    .font(T.sans(22, .bold))
                    .foregroundColor(primaryText)
                Spacer(minLength: 0)
                translateMenu(original: text)
            }

            if let direction {
                Text(shown)
                    .font(T.sans(16, .regular))
                    .foregroundColor(secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.layoutDirection, direction)
            } else {
                Text(shown)
                    .font(T.sans(16, .regular))
                    .foregroundColor(secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, sidePad + 1)
        .padding(.top, 19)
        .padding(.bottom, 24)
    }

    /// Globe button: translate the description to one of the app's languages.
    private func translateMenu(original: String) -> some View {
        Menu {
            ForEach(TranslationOption.all) { option in
                Button {
                    selectTranslation(option.id, original: original)
                } label: {
                    if translatedLang == option.id {
                        Label(option.title, systemImage: "checkmark")
                    } else {
                        Text(option.title)
                    }
                }
            }
        } label: {
            Group {
                if isTranslating {
                    ProgressView().tint(secondaryText)
                } else {
                    Image(systemName: "globe")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundColor(secondaryText)
                }
            }
            .frame(width: 36, height: 36)
            .contentShape(Rectangle())
            .offset(x: isArabic ? -9 : 9)
        }
        .disabled(isTranslating)
        .accessibilityLabel(localized("Translate", "ترجمة"))
    }

    private func selectTranslation(_ code: String, original: String) {
        ForgeInteractionFeedback.playLightHaptic()
        if translations[code] != nil {
            translatedLang = code
            return
        }
        isTranslating = true
        Task {
            do {
                let result = try await DescriptionTranslator.translate(original, to: code)
                await MainActor.run {
                    translations[code] = result
                    translatedLang = code
                    isTranslating = false
                }
            } catch {
                await MainActor.run {
                    isTranslating = false
                    TopBannerCenter.shared.show(localized("Translation failed", "تعذرت الترجمة"))
                }
            }
        }
    }

    // MARK: Information

    private var infoSection: some View {
        var rows: [(String, String)] = [
            (localized("Source", "المصدر"), sourceText),
            (localized("Developer", "المطور"), developerText)
        ]
        if let size = sizeParts {
            rows.append((localized("Size", "الحجم"), "\(size.value) \(size.unit)"))
        }
        rows.append((localized("Category", "التصنيف"), categoryText))
        if let version = app.version, !version.isEmpty {
            rows.append((localized("Version", "الإصدار"), localizedDigits(version)))
        }
        if let updated = updatedText {
            rows.append((localized("Updated", "محدث"), updated))
        }
        if !app.bundleIdentifier.isEmpty {
            rows.append((localized("Bundle ID", "المعرف"), app.bundleIdentifier))
        }

        return VStack(alignment: .leading, spacing: 0) {
            Text(localized("Information", "معلومات"))
                .font(T.sans(22, .bold))
                .foregroundColor(primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, -4)

            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .center, spacing: 12) {
                    Text(row.0)
                        .font(T.sans(17, .semibold))
                        .foregroundColor(primaryText)
                    Spacer(minLength: 12)
                    Text(row.1)
                        .font(T.sans(17, .regular))
                        .foregroundColor(secondaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .minimumScaleFactor(0.7)
                }
                .frame(height: 47)

                Rectangle()
                    .fill(T.isDark ? Color.white.opacity(0.13) : Color.black.opacity(0.10))
                    .frame(height: 0.5)
            }
        }
        .padding(.horizontal, sidePad + 1)
        .padding(.top, 15)
        .padding(.bottom, 10)
    }
}

/// Screenshot viewer target: which list of screenshots and which one was tapped.
struct DeviceShotViewerItem: Identifiable {
    let id = UUID()
    let urls: [URL]
    let index: Int
}

// MARK: - Translation

/// Languages offered by the globe button (the app's own languages).
struct TranslationOption: Identifiable {
    let id: String      // translation language code
    let title: String

    static let all: [TranslationOption] = [
        TranslationOption(id: "ar", title: "العربية"),
        TranslationOption(id: "en", title: "English"),
        TranslationOption(id: "ckb", title: "كوردى")
    ]
}

/// Translates a description with Google's public translate endpoint (needs internet).
enum DescriptionTranslator {
    static func translate(_ text: String, to code: String) async throws -> String {
        var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")
        components?.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: code),
            URLQueryItem(name: "dt", value: "t")
        ]
        guard let url = components?.url else { throw URLError(.badURL) }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let encoded = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        request.httpBody = "q=\(encoded)".data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [Any],
              let sentences = root.first as? [Any] else {
            throw URLError(.cannotParseResponse)
        }
        let result = sentences.compactMap { ($0 as? [Any])?.first as? String }.joined()
        guard !result.isEmpty else { throw URLError(.cannotParseResponse) }
        return result
    }
}

/// Screen position of the top of the page content, used to know when it has
/// scrolled under the top bar.
private struct KsignScrollTopKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// One screenshot card in the Preview strip. The card takes the exact shape of
/// the image (landscape shots are screen-wide, tall shots use the full height),
/// so there is never an empty black frame around it.
private struct PreviewShotCard: View {
    let url: URL
    let height: CGFloat
    let maxWidth: CGFloat
    let onTap: () -> Void

    @Environment(\.forgeTheme) private var T
    @State private var image: UIImage?
    @State private var failed = false

    private var cardSize: CGSize {
        guard let image, image.size.width > 0, image.size.height > 0 else {
            // Placeholder while loading / on failure.
            return CGSize(width: height * 9 / 16, height: height)
        }
        let aspect = image.size.width / image.size.height
        if aspect >= 1 {
            var w = maxWidth
            var h = w / aspect
            if h > height { h = height; w = h * aspect }
            return CGSize(width: w, height: h)
        }
        let h = height
        let w = min(h * aspect, maxWidth)
        return CGSize(width: w, height: w / aspect)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if failed {
                Color.gray.opacity(0.18)
                    .overlay { Image(systemName: "photo").foregroundColor(T.ink3) }
            } else {
                Color.gray.opacity(0.12)
                    .overlay { ProgressView().tint(T.ink3) }
            }
        }
        .frame(width: cardSize.width, height: cardSize.height)
        .clipShape(shape)
        .overlay { shape.stroke(T.rule, lineWidth: AppStroke.hairline) }
        .contentShape(shape)
        .onTapGesture(perform: onTap)
        .task(id: url) {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let loaded = UIImage(data: data) {
                    image = loaded
                } else {
                    failed = true
                }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}
