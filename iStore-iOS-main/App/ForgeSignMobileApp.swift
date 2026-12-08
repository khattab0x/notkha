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
    @AppStorage("app.accentHex") private var accentHex = "FF3B30"

    /// The Favorites tab only exists while at least one app is favorited.
    private var hasFavorites: Bool { !Favorites.ids(favoritesRaw).isEmpty }

    private var overlayShown: Bool { libraryRouter.isPresented || libraryRouter.isSettingsPresented }

    private var theme: ForgeTheme { colorScheme == .dark ? .dark : .light }

    /// While the Library is open, the tab pages are hidden (not removed) so
    /// nothing shows through around the tab bar; only the bar stays visible.
    private var tabs: some View {
        TabView(selection: Binding(
            get: { tab },
            set: { newValue in
                withAnimation(.spring(response: 0.32, dampingFraction: 0.68)) {
                    tab = newValue
                }
            }
        )) {
            TodayView()
                .opacity(overlayShown ? 0 : 1)
                .allowsHitTesting(!overlayShown)
                .tabItem {
                    Label {
                        Text(AppLanguage.pick(languageCode, en: "Today", ar: "اليوم", ku: "ئەمڕۆ"))
                    } icon: {
                        Image(systemName: "text.rectangle.page.fill")
                    }
                }
                .tag(6)

            AppsView()
                .opacity(overlayShown ? 0 : 1)
                .allowsHitTesting(!overlayShown)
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
                .tabItem {
                    Label {
                        Text("Sources")
                    } icon: {
                        Image(systemName: "cart.fill")
                    }
                }
                .tag(5)

            AppsView(isGames: true)
                .opacity(overlayShown ? 0 : 1)
                .allowsHitTesting(!overlayShown)
                .tabItem {
                    Label {
                        Text(AppLanguage.pick(languageCode, en: "Games", ar: "الألعاب", ku: "یاریەکان"))
                    } icon: {
                        // Same joystick glyph as the App Store's Arcade tab (iOS 17+).
                        if #available(iOS 17.0, *) {
                            Image(systemName: "arcade.stick")
                        } else {
                            Image(systemName: "gamecontroller.fill")
                        }
                    }
                }
                .tag(7)

            if hasFavorites {
                FavoritesView(isRootTab: true)
                    .opacity(overlayShown ? 0 : 1)
                    .allowsHitTesting(!overlayShown)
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
        .onChange(of: tab) { _ in
            // Switching tabs closes the Library / Settings that sit above them.
            libraryRouter.isPresented = false
            libraryRouter.isSettingsPresented = false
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

    var body: some View {
        ZStack {
            tabs
            // Invisible host: keeps the GET / signing engine alive and presents
            // the Library when the top "grid" button is tapped.
            ContentView()
            // Settings behaves like the Library: it fills the screen but
            // leaves room for the tab bar, which stays visible and tappable.
            if libraryRouter.isSettingsPresented {
                SettingsView(showsCloseButton: true, onClose: {
                    libraryRouter.isSettingsPresented = false
                })
                .padding(.bottom, 56)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: libraryRouter.isSettingsPresented)
        .environmentObject(libraryRouter)
        .tint(Color(hex: accentHex))
        .forgeTheme(theme)
        .forgeScaledType()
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
