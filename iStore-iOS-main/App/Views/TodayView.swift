import SwiftUI

/// Today tab — top bar only for now:
/// round Ksign logo on the left (opens Settings) and a small translucent
/// glass "Ksign" title on the right, like the App Store "Today" page.
struct TodayView: View {
    @Environment(\.forgeTheme) private var T
    @EnvironmentObject private var router: LibraryRouter

    private let sideMargin: CGFloat = 18
    private let barHeight: CGFloat = 42

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    topBar
                    // Content of the Today page goes here.
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 0) {
            logoButton
            Spacer(minLength: 8)
            titlePill
        }
        .padding(.horizontal, sideMargin)
        .padding(.top, 8)
        .padding(.bottom, 14)
        // Same physical placement in every language: logo left, title right.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var titlePill: some View {
        Text(verbatim: "Ksign")
            .font(T.sans(24, .bold))
            .foregroundColor(T.ink)
            .padding(.horizontal, 18)
            .frame(height: barHeight)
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
                .frame(width: barHeight - 8, height: barHeight - 8)
                .clipShape(Circle())
                .frame(width: barHeight, height: barHeight)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel("Settings")
    }
}
