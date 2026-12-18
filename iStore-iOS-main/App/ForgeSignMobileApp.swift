import SwiftUI
import UIKit

final class ForgeApplicationDelegate: NSObject, UIApplicationDelegate {
    private var pendingShortcutURL: URL?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        if let shortcut = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
            pendingShortcutURL = socialURL(for: shortcut.type)
        }
        configureQuickActions(application)
        CleanupManager.shared.performLaunchCleanup()
        return true
    }

    private func configureQuickActions(_ application: UIApplication) {
        let telegram = UIApplicationShortcutItem(
            type: "com.hggdet.istore.telegram",
            localizedTitle: "Telegram",
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(templateImageName: "QuickActionTelegram"),
            userInfo: nil
        )
        let tiktok = UIApplicationShortcutItem(
            type: "com.hggdet.istore.tiktok",
            localizedTitle: "TikTok",
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(templateImageName: "QuickActionTikTok"),
            userInfo: nil
        )
        application.shortcutItems = [telegram, tiktok]
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        CleanupManager.shared.performResumeCleanup()
        CleanupManager.shared.checkPendingIPADeletionOnActivation()
        guard let url = pendingShortcutURL else { return }
        pendingShortcutURL = nil
        openSocialURL(url, using: application)
    }

    func application(_ application: UIApplication,
                     performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        guard let url = socialURL(for: shortcutItem.type) else {
            completionHandler(false)
            return
        }
        // Give SpringBoard time to finish dismissing the shortcut menu before
        // handing the URL to the external app/browser.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            application.open(url, options: [:]) { success in
                completionHandler(success)
            }
        }
    }

    private func openSocialURL(_ url: URL, using application: UIApplication) {
        // Opening too early during cold launch can be ignored by iOS and leave
        // the user on iStore. The short delay makes cold and warm launches
        // follow the same reliable path.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            application.open(url, options: [:])
        }
    }

    private func socialURL(for type: String) -> URL? {
        switch type {
        case "com.hggdet.istore.telegram":
            return URL(string: "https://t.me/LuoXueModX")
        case "com.hggdet.istore.tiktok":
            return URL(string: "https://www.tiktok.com/@notkhattab")
        default:
            return nil
        }
    }
}

@main
struct ForgeSignMobileApp: App {
    @UIApplicationDelegateAdaptor(ForgeApplicationDelegate.self) private var appDelegate
    @AppStorage("app.language") private var languageCode = AppLanguage.arabic.rawValue

    init() {
        let defaults = UserDefaults.standard
        // Existing builds used English as their implicit default. Migrate only
        // users who never explicitly selected a language; a deliberate choice
        // remains untouched on every later launch.
        if defaults.object(forKey: "app.language.userSelected") == nil {
            defaults.set(AppLanguage.arabic.rawValue, forKey: "app.language")
        }
    }

    @AppStorage("app.appearance") private var appearance = "dark"

    private var preferredScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "system": return nil
        default: return .dark
        }
    }

    @StateObject private var certificates = CertificateStore()
    @StateObject private var profiles = ProfileStore()
    @StateObject private var history = HistoryStore()
    @StateObject private var installer = InstallController()
    @StateObject private var repositories = RepositoryStore()

    var body: some Scene {
        let language = AppLanguage(rawValue: languageCode) ?? .english

        WindowGroup {
            ForgeRootView()
                .modifier(WelcomeGate())
                .preferredColorScheme(preferredScheme)
                .environment(\.appLanguage, language)
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.layoutDirection)
                .environmentObject(certificates)
                .environmentObject(profiles)
                .environmentObject(history)
                .environmentObject(installer)
                .environmentObject(repositories)
                .task { await PermissionsBootstrap.runOnce() }
        }
    }
}

/// Root: Today + Apps + Sources + Favorites tabs, theme injection + Dynamic Type cap.
/// Signing lives in the full-screen Library, hosted by `ContentView`.
/// The ambient glass backdrop is mounted inside each tab's NavigationStack.
private struct ForgeRootView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var installer: InstallController
    @EnvironmentObject private var repositories: RepositoryStore
    @StateObject private var libraryRouter = LibraryRouter()
    @State private var tab = 6
    @State private var showSplash = true
    @AppStorage("app.language") private var languageCode = AppLanguage.arabic.rawValue
    @AppStorage("favorites.ids") private var favoritesRaw = ""
    @AppStorage("app.installMethod") private var installMethod = "server"
    @AppStorage("app.accentHex") private var accentHex = "FF3B30"

    /// The Favorites tab only exists while at least one app is favorited.
    private var hasFavorites: Bool { !Favorites.ids(favoritesRaw).isEmpty }

    private var overlayShown: Bool { libraryRouter.isPresented || libraryRouter.isSettingsPresented }

    /// Library / Settings slide only when opened from Today, Apps or Games.
    /// Latched while the overlay is open, so it also slides OUT the same way
    /// even when you leave through a different tab.
    @State private var slidesPages = true
    /// True once the slide is done and the page underneath can be fully hidden.
    @State private var pagesHidden = false
    private func slidesFrom(_ tab: Int) -> Bool { tab == 6 || tab == 0 || tab == 7 }

    private var theme: ForgeTheme { colorScheme == .dark ? .dark : .light }

    /// While the Library is open, the tab pages are hidden (not removed) so
    /// nothing shows through around the tab bar; only the bar stays visible.
    private var tabSelection: Binding<Int> {
        Binding(
            get: { tab },
            set: { newValue in
                withAnimation(.spring(response: 0.32, dampingFraction: 0.68)) {
                    tab = newValue
                }
            }
        )
    }

    /// iOS 26+: tabs inside the glass capsule + a separate round Search button
    /// on the trailing edge (left side in Arabic). Older iOS keeps the classic bar.
    private var tabs: some View {
        Group {
            if #available(iOS 26.0, *) {
                modernTabs
            } else {
                legacyTabs
            }
        }
        .onChange(of: tab) { newTab in
            if !overlayShown { slidesPages = slidesFrom(newTab) }
            // Switching tabs closes the Library / Settings that sit above them.
            libraryRouter.isPresented = false
            libraryRouter.isSettingsPresented = false
        }
        .onChange(of: overlayShown) { shown in
            var noAnimation = Transaction(animation: nil)
            noAnimation.disablesAnimations = true
            if shown {
                // Hide the page underneath only once the slide has finished.
                DispatchQueue.main.asyncAfter(deadline: .now() + ForgePageSlide.duration) {
                    guard overlayShown else { return }
                    withTransaction(noAnimation) { pagesHidden = true }
                }
            } else {
                slidesPages = slidesFrom(tab)
                withTransaction(noAnimation) { pagesHidden = false }
            }
        }
        .onChange(of: favoritesRaw) { _ in
            // Last favorite removed while on the Favorites tab → go back to Apps.
            if !hasFavorites && tab == 2 {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.68)) {
                    tab = 0
                }
            }
        }
    }

    @available(iOS 26.0, *)
    private var modernTabs: some View {
        TabView(selection: tabSelection) {
            Tab(value: 6) {
                TodayView()
                    .modifier(TabPageHold(hidden: pagesHidden, blocked: overlayShown, cover: theme.bg))
                    // iOS 26 tabs push a filled symbol variant into their pages; keep icons outlined.
                    .symbolVariant(.none)
                    .modifier(SolidTabBarBackdrop(color: theme.bg))
                    .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
            } label: {
                Label {
                    Text(AppLanguage.pick(languageCode, en: "Today", ar: "اليوم", ku: "ئەمڕۆ"))
                } icon: {
                    Image(systemName: "text.rectangle.page.fill")
                }
            }

            Tab(value: 0) {
                AppsView()
                    .modifier(TabPageHold(hidden: pagesHidden, blocked: overlayShown, cover: theme.bg))
                    // iOS 26 tabs push a filled symbol variant into their pages; keep icons outlined.
                    .symbolVariant(.none)
                    .modifier(SolidTabBarBackdrop(color: theme.bg))
                    .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
            } label: {
                Label {
                    Text("Apps")
                } icon: {
                    Image("TabApps")
                }
            }

            Tab(value: 5) {
                SourcesView(onShowAllApps: {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.68)) {
                        tab = 0
                    }
                })
                .opacity(overlayShown ? 0 : 1)
                .allowsHitTesting(!overlayShown)
                // iOS 26 tabs push a filled symbol variant into their pages; keep icons outlined.
                .symbolVariant(.none)
                .modifier(SolidTabBarBackdrop(color: theme.bg))
                .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
            } label: {
                Label {
                    Text("Sources")
                } icon: {
                    Image(systemName: "cart.fill")
                }
            }

            Tab(value: 7) {
                AppsView(isGames: true)
                    .modifier(TabPageHold(hidden: pagesHidden, blocked: overlayShown, cover: theme.bg))
                    // iOS 26 tabs push a filled symbol variant into their pages; keep icons outlined.
                    .symbolVariant(.none)
                    .modifier(SolidTabBarBackdrop(color: theme.bg))
                    .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
            } label: {
                Label {
                    Text(AppLanguage.pick(languageCode, en: "Games", ar: "الألعاب", ku: "یاریەکان"))
                } icon: {
                    Image(uiImage: ArcadeTabIcon.image)
                }
            }

            if hasFavorites {
                Tab(value: 2) {
                    FavoritesView(isRootTab: true)
                        .opacity(overlayShown ? 0 : 1)
                        .allowsHitTesting(!overlayShown)
                        // iOS 26 tabs push a filled symbol variant into their pages; keep icons outlined.
                        .symbolVariant(.none)
                        .modifier(SolidTabBarBackdrop(color: theme.bg))
                        .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
                } label: {
                    Label {
                        Text(AppLanguage.pick(languageCode, en: "Favorites", ar: "مفضلتي", ku: "دڵخوازەکانم"))
                    } icon: {
                        Image(systemName: "heart.fill")
                    }
                }
            }

            // Separate round Search button (role: .search).
            Tab(value: 8, role: .search) {
                AppsView(isSearchTab: true)
                    .opacity(overlayShown ? 0 : 1)
                    .allowsHitTesting(!overlayShown)
                    // iOS 26 tabs push a filled symbol variant into their pages; keep icons outlined.
                    .symbolVariant(.none)
                    .modifier(SolidTabBarBackdrop(color: theme.bg))
                    .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
            } label: {
                Label {
                    Text(AppLanguage.pick(languageCode, en: "Search", ar: "بحث", ku: "گەڕان"))
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            }
        }
    }

    private var legacyTabs: some View {
        TabView(selection: tabSelection) {
            TodayView()
                .modifier(TabPageHold(hidden: pagesHidden, blocked: overlayShown, cover: theme.bg))
                .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
                .tabItem {
                    Label {
                        Text(AppLanguage.pick(languageCode, en: "Today", ar: "اليوم", ku: "ئەمڕۆ"))
                    } icon: {
                        Image(systemName: "text.rectangle.page.fill")
                    }
                }
                .tag(6)

            AppsView()
                .modifier(TabPageHold(hidden: pagesHidden, blocked: overlayShown, cover: theme.bg))
                .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
                .tabItem {
                    Label {
                        Text("Apps")
                    } icon: {
                        Image("TabApps")
                    }
                }
                .tag(0)

            SourcesView(onShowAllApps: {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.68)) {
                    tab = 0
                }
            })
                .opacity(overlayShown ? 0 : 1)
                .allowsHitTesting(!overlayShown)
                .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
                .tabItem {
                    Label {
                        Text("Sources")
                    } icon: {
                        Image(systemName: "cart.fill")
                    }
                }
                .tag(5)

            AppsView(isGames: true)
                .modifier(TabPageHold(hidden: pagesHidden, blocked: overlayShown, cover: theme.bg))
                .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
                .tabItem {
                    Label {
                        Text(AppLanguage.pick(languageCode, en: "Games", ar: "الألعاب", ku: "یاریەکان"))
                    } icon: {
                        Image(uiImage: ArcadeTabIcon.image)
                    }
                }
                .tag(7)

            if hasFavorites {
                FavoritesView(isRootTab: true)
                    .opacity(overlayShown ? 0 : 1)
                    .allowsHitTesting(!overlayShown)
                    .modifier(SettingsOverlayHost(slides: slidesPages, bg: theme.bg))
                    .tabItem {
                        Label {
                            Text(AppLanguage.pick(languageCode, en: "Favorites", ar: "مفضلتي", ku: "دڵخوازەکانم"))
                        } icon: {
                            Image(systemName: "heart.fill")
                        }
                    }
                    .tag(2)
            }
        }
    }

    @ViewBuilder
    private var libraryTabBar: some View {
        if #available(iOS 26.0, *) {
            LibraryTabBar(selection: tab,
                          hasFavorites: hasFavorites,
                          accent: Color(hex: accentHex),
                          languageCode: languageCode) { id in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                if tab == id {
                    // Same tab: just close the Library.
                    libraryRouter.isPresented = false
                } else {
                    // Changing tab already closes the Library (see `tabs`).
                    tabSelection.wrappedValue = id
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .transition(.identity)
        }
    }

    var body: some View {
        ZStack {
            tabs
            // Invisible host: keeps the GET / signing engine alive and presents
            // the Library when the top "grid" button is tapped.
            ContentView()
                .environment(\.pageSlideEnabled, slidesPages)
            // While the Library (Signing) is open it fills the screen, so the
            // tab bar is drawn above it and the list shows through the glass.
            if libraryRouter.isPresented {
                libraryTabBar
            }
        }
        .animation(slidesPages ? ForgePageSlide.animation : .easeInOut(duration: 0.2), value: overlayShown)
        .environmentObject(libraryRouter)
        .tint(Color(hex: accentHex))
        .forgeTheme(theme)
        .forgeScaledType()
        .overlay {
            if libraryRouter.isPresented || installMethod == "device" {
                InstallSheetOverlay()
            }
        }
        .overlay {
            if showSplash {
                HelixSplash {
                    withAnimation(.easeInOut(duration: 0.5)) { showSplash = false }
                }
                .ignoresSafeArea()
                .transition(.opacity)
            }
        }
    }
}

// MARK: - Page slide (Library / Settings push like the App Store)

/// Shared animation for the horizontal push used by Library and Settings.
enum ForgePageSlide {
    // Soft ease-out slide (0.5s). Raise duration to slow it down, lower to speed it up.
    static let duration: Double = 0.5
    static let animation = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: duration)
}

private struct PageSlideEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True when Library / Settings should slide in (Today, Apps, Games tabs).
    var pageSlideEnabled: Bool {
        get { self[PageSlideEnabledKey.self] }
        set { self[PageSlideEnabledKey.self] = newValue }
    }
}

/// Keeps the current tab page perfectly still while Library / Settings slide
/// in over it. Once the slide has finished (`hidden`), the page is replaced by
/// a solid page-coloured cover that lives INSIDE the page, so it fills the
/// whole screen under the tab bar (nothing leaks around the bar) while the tab
/// bar itself stays visible on top. `blocked` stops touches at once.
private struct TabPageHold: ViewModifier {
    let hidden: Bool
    let blocked: Bool
    let cover: Color

    func body(content: Content) -> some View {
        content
            .opacity(hidden ? 0 : 1)
            .overlay {
                if hidden {
                    cover
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
            }
            .allowsHitTesting(!blocked)
    }
}

/// Glass tab bar drawn over the Library (Signing) screen on iOS 26+. It looks
/// like the system one (tabs in a capsule + round Search button) but lives in
/// the same view tree as the Library, so the list scrolls under its glass.
@available(iOS 26.0, *)
private struct LibraryTabBar: View {
    let selection: Int
    let hasFavorites: Bool
    let accent: Color
    let languageCode: String
    let onSelect: (Int) -> Void

    private enum Glyph {
        case system(String)
        case asset(String)
        case image(UIImage)
    }

    private struct Entry: Identifiable {
        let id: Int
        let title: Text
        let glyph: Glyph
    }

    private var entries: [Entry] {
        var list = [
            Entry(id: 6,
                  title: Text(AppLanguage.pick(languageCode, en: "Today", ar: "اليوم", ku: "ئەمڕۆ")),
                  glyph: .system("text.rectangle.page.fill")),
            Entry(id: 0, title: Text("Apps"), glyph: .asset("TabApps")),
            Entry(id: 5, title: Text("Sources"), glyph: .system("cart.fill")),
            Entry(id: 7,
                  title: Text(AppLanguage.pick(languageCode, en: "Games", ar: "الألعاب", ku: "یاریەکان")),
                  glyph: .image(ArcadeTabIcon.image))
        ]
        if hasFavorites {
            list.append(Entry(id: 2,
                              title: Text(AppLanguage.pick(languageCode, en: "Favorites", ar: "مفضلتي", ku: "دڵخوازەکانم")),
                              glyph: .system("heart.fill")))
        }
        return list
    }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(entries) { entry in
                    tabButton(entry)
                }
            }
            .padding(4)
            .glassEffect(.regular, in: Capsule())

            searchButton
        }
        .padding(.horizontal, 28)
        .offset(y: 10)
    }

    private func tabButton(_ entry: Entry) -> some View {
        let selected = entry.id == selection
        return Button {
            onSelect(entry.id)
        } label: {
            VStack(spacing: 3) {
                glyphView(entry.glyph)
                    .frame(height: 24)
                entry.title
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(selected ? accent : Color.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 47)
            .background {
                if selected {
                    Capsule().fill(Color.primary.opacity(0.12))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.title)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    private var searchButton: some View {
        Button {
            onSelect(8)
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(selection == 8 ? accent : Color.primary)
                .frame(width: 55, height: 55)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(Text(AppLanguage.pick(languageCode, en: "Search", ar: "بحث", ku: "گەڕان")))
    }

    @ViewBuilder
    private func glyphView(_ glyph: Glyph) -> some View {
        switch glyph {
        case .system(let name):
            Image(systemName: name)
                .font(.system(size: 21, weight: .semibold))
        case .asset(let name):
            Image(name)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
        case .image(let image):
            Image(uiImage: image)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
        }
    }
}

/// Shows Settings (and its Appearance / Language / ... pages) INSIDE the tab
/// page, so the tab bar floats above it and the page scrolls underneath the
/// transparent glass bar, exactly like the other tabs.
private struct SettingsOverlayHost: ViewModifier {
    @EnvironmentObject private var libraryRouter: LibraryRouter
    let slides: Bool
    let bg: Color

    func body(content: Content) -> some View {
        content
            .overlay {
                if libraryRouter.isSettingsPresented {
                    SettingsView(showsCloseButton: true, onClose: {
                        libraryRouter.isSettingsPresented = false
                    })
                    .background { bg.ignoresSafeArea(edges: .top) }
                    .transition(slides ? .move(edge: .trailing) : .opacity)
                }
            }
    }
}

/// Kept as a pass-through so the tab bar stays transparent: page content now
/// scrolls underneath the glass tab bar and shows through behind its buttons.
private struct SolidTabBarBackdrop: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        content
    }
}

// MARK: - Arcade tab icon (drawn in code, no asset needed)

/// Joystick glyph used for the Games tab, same look as the App Store's Arcade tab.
/// It is drawn once into a template UIImage so the tab bar tints it like any symbol.
enum ArcadeTabIcon {
    /// Flat x,y pairs normalised to 0...1. Inner contours (holes) use the even-odd rule.
    private static let contours: [[CGFloat]] = [
        [0,0.6913, 0,0.7401, 0.0036,0.7527, 0.0235,0.7744, 0.0361,0.7834, 0.0993,0.8123, 0.1029,0.8159, 0.3231,0.9134, 0.3664,0.935, 0.4152,0.9513, 0.4729,0.9603, 0.5469,0.9585, 0.5903,0.9495, 0.6318,0.935, 0.6552,0.9224, 0.8394,0.8412, 0.8791,0.8213, 0.8953,0.8159, 0.9621,0.7834, 0.9856,0.7653, 0.9946,0.7527, 0.9982,0.7419, 0.9982,0.6913, 0.9928,0.6823, 0.9838,0.6805, 0.6173,0.8448, 0.574,0.8574, 0.5433,0.8628, 0.4675,0.8646, 0.4224,0.8574, 0.3755,0.843, 0.0217,0.6823, 0.009,0.6805, 0.0036,0.6841],
        [0,0.5686, 0.0018,0.5866, 0.009,0.5993, 0.0289,0.6173, 0.0722,0.6408, 0.3718,0.7762, 0.4242,0.7924, 0.4729,0.7996, 0.5217,0.7996, 0.5542,0.796, 0.5939,0.787, 0.63,0.7744, 0.9513,0.6282, 0.9765,0.6119, 0.9892,0.5993, 0.9982,0.5794, 0.9964,0.5632, 0.9874,0.5469, 0.9603,0.5253, 0.917,0.5036, 0.8412,0.4711, 0.6336,0.3755, 0.5884,0.361, 0.5469,0.3538, 0.5469,0.5957, 0.5325,0.6119, 0.5199,0.6173, 0.4856,0.6191, 0.4711,0.6155, 0.4549,0.6065, 0.4458,0.5921, 0.4458,0.352, 0.4043,0.361, 0.3773,0.37, 0.0578,0.5144, 0.0217,0.5361, 0.009,0.5487],
        [0.1191,0.5686, 0.1245,0.5578, 0.1408,0.5433, 0.1733,0.5325, 0.1931,0.5307, 0.2202,0.5343, 0.2473,0.5451, 0.2617,0.5596, 0.2653,0.5668, 0.2653,0.5812, 0.2563,0.5957, 0.2419,0.6065, 0.2058,0.6173, 0.1787,0.6173, 0.1516,0.6101, 0.1372,0.6029, 0.1209,0.5848],
        [0.4819,0.0379, 0.4567,0.0433, 0.4314,0.0542, 0.4061,0.0722, 0.3935,0.0848, 0.3773,0.1083, 0.3646,0.139, 0.361,0.157, 0.361,0.1931, 0.3664,0.2184, 0.3755,0.2401, 0.3971,0.2708, 0.4152,0.287, 0.435,0.2996, 0.4567,0.3087, 0.4838,0.3141, 0.5181,0.3141, 0.5415,0.3087, 0.5668,0.2978, 0.5921,0.2798, 0.6101,0.2599, 0.6209,0.2437, 0.6336,0.213, 0.6372,0.1949, 0.6372,0.1588, 0.6318,0.1336, 0.6173,0.1029, 0.6011,0.0812, 0.583,0.065, 0.5668,0.0542, 0.5415,0.0433, 0.5162,0.0379]
    ]

    static let image: UIImage = {
        let side: CGFloat = 30
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let img = renderer.image { _ in
            let path = UIBezierPath()
            path.usesEvenOddFillRule = true
            for flat in contours {
                guard flat.count >= 6 else { continue }
                path.move(to: CGPoint(x: flat[0] * side, y: flat[1] * side))
                var i = 2
                while i + 1 < flat.count {
                    path.addLine(to: CGPoint(x: flat[i] * side, y: flat[i + 1] * side))
                    i += 2
                }
                path.close()
            }
            UIColor.black.setFill()
            path.fill()
        }
        return img.withRenderingMode(.alwaysTemplate)
    }()
}
