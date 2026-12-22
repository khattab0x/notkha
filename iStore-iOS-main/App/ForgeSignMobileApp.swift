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
        // No Home Screen quick actions. iOS remembers shortcut items from earlier
        // versions, so they must be cleared explicitly (Telegram / TikTok removed).
        application.shortcutItems = []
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
                    Image("TabToday")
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
                    Image("TabSources")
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
                    Image("TabGames")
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
                    Image("TabSearch")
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
                        Image("TabToday")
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
                        Image("TabSources")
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
                        Image("TabGames")
                    }
                }
                .tag(7)
        }
    }

    var body: some View {
        ZStack {
            tabs
            // Invisible host: keeps the GET / signing engine alive and presents
            // the Library when the top "grid" button is tapped.
            ContentView()
                .environment(\.pageSlideEnabled, slidesPages)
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
