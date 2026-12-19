import SwiftUI

/// Today tab — top bar only for now:
/// round Ksign logo on the left (opens Settings) and a small translucent
/// glass "Ksign" title on the right, like the App Store "Today" page.
///
/// A 44 pt round logo button and a 90 x 44 pt title capsule,
/// both with clear Liquid Glass applied from outside the button.
struct TodayView: View {
    @Environment(\.forgeTheme) private var T
    @EnvironmentObject private var router: LibraryRouter
    @EnvironmentObject private var repositories: RepositoryStore
    @StateObject private var store = TodayStore()
    @State private var selectedApp: RepoApp?
    @AppStorage("app.language") private var languageCode = AppLanguage.arabic.rawValue

    // Top bar metrics, measured from the reference screenshot.
    private let barHeight: CGFloat = 44
    private let logoCapsuleWidth: CGFloat = 44
    private let titleCapsuleWidth: CGFloat = 90

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // Room for the pinned bar (8 top + bar + 12 bottom).
                    Color.clear.frame(height: barHeight + 12)
                    cardsList
                }
                .padding(.bottom, 40)
            }
            // Pinned: the logo + title capsules stay in place while scrolling.
            .overlay(alignment: .top) { topBar }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { store.loadIfNeeded() }
            .refreshable { await store.refresh() }
            .fullScreenCover(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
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

    // MARK: Cards (from the local apps.json)

    private var cardsList: some View {
        LazyVStack(spacing: 24) {
            ForEach(store.cards) { (card: TodayCard) in
                TodayCardView(card: card, onOpen: { selectedApp = card.app })
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            logoButton
            Spacer(minLength: 8)
            titlePill
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, T.pad)
        .padding(.top, 0)
        .padding(.bottom, 12)
        // Same physical placement in every language: logo left, title right.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var titlePill: some View {
        Text(verbatim: "Ksign")
            .font(T.sans(28, .heavy))
            .foregroundColor(T.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: titleCapsuleWidth, height: barHeight)
            .contentShape(Capsule())
            .fLiquidGlassPill(in: Capsule())
    }

    private var logoButton: some View {
        Button {
            ForgeInteractionFeedback.playLightHaptic()
            router.isPresented = false
            router.isSettingsPresented = true
        } label: {
            Image("KsignLogo")
                .resizable()
                .scaledToFill()
                .frame(width: barHeight - 7, height: barHeight - 7)
                .clipShape(Circle())
                .frame(width: logoCapsuleWidth, height: barHeight)
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .fLiquidGlassPill(in: Circle())
        .accessibilityLabel("Settings")
    }
}
