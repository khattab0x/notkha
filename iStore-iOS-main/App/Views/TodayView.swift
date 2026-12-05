import SwiftUI

/// Today tab — top bar only for now:
/// round Ksign logo on the left (opens Settings) and a small translucent
/// glass "Ksign" title on the right, like the App Store "Today" page.
///
/// Both capsules use the exact same size, shape and glass as the Apps tab
/// capsules (bell on the left, download/filter pill on the right):
/// 46 x 42 pt left capsule, 102 x 42 pt right capsule, clear Liquid Glass
/// applied from outside the button so there is no dark fill.
struct TodayView: View {
    @Environment(\.forgeTheme) private var T
    @EnvironmentObject private var router: LibraryRouter
    @EnvironmentObject private var repositories: RepositoryStore
    @StateObject private var store = TodayStore()
    @State private var selectedApp: RepoApp?
    @AppStorage("app.language") private var languageCode = AppLanguage.arabic.rawValue

    // Same metrics as AppsView.titleHeader.
    private let barHeight: CGFloat = 42
    private let logoCapsuleWidth: CGFloat = 46
    private let titleCapsuleWidth: CGFloat = 102

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    topBar
                    cardsList
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { store.loadIfNeeded() }
            .refreshable { await store.refresh() }
            .sheet(item: $selectedApp) { app in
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
        LazyVStack(spacing: 22) {
            ForEach(store.cards) { card in
                TodayCardView(card: card) { selectedApp = card.app }
            }
        }
        .padding(.horizontal, T.pad)
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            logoButton
            Spacer(minLength: 8)
            refreshButton
            titlePill
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, T.pad)
        .padding(.top, 8)
        .padding(.bottom, 12)
        // Same physical placement in every language: logo left, title right.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var titlePill: some View {
        Text(verbatim: "Ksign")
            .font(T.sans(22, .bold))
            .foregroundColor(T.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: titleCapsuleWidth, height: barHeight)
            .contentShape(Capsule())
            .fLiquidGlassPill(in: Capsule())
    }

    /// Round glass refresh button — same size and glass as the logo capsule.
    private var refreshButton: some View {
        Button {
            ForgeInteractionFeedback.playLightHaptic()
            Task { await store.refresh() }
        } label: {
            Group {
                if store.isRefreshing {
                    ProgressView()
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 20, weight: .semibold))
                }
            }
            .foregroundColor(T.ink)
            .frame(width: logoCapsuleWidth, height: barHeight)
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .fLiquidGlassPill(in: Capsule())
        .disabled(store.isRefreshing)
        .accessibilityLabel(AppLanguage.usesArabicScript(languageCode) ? "تحديث" : "Refresh")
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
                .frame(width: barHeight - 12, height: barHeight - 12)
                .clipShape(Circle())
                .frame(width: logoCapsuleWidth, height: barHeight)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .fLiquidGlassPill(in: Capsule())
        .accessibilityLabel("Settings")
    }
}
