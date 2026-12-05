import SwiftUI
import UIKit

/// App Store style "Today" card: full-bleed banner, big title, and a
/// translucent bottom bar with the app icon, name and the install button.
struct TodayCardView: View {
    let card: TodayCard
    let onOpen: () -> Void

    @EnvironmentObject private var repositories: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.arabic.rawValue

    private let radius: CGFloat = 34
    /// Every card is the same near-square size (width : height ≈ 1.02 : 1),
    /// whatever `height` says in apps.json.
    private static let cardAspect: CGFloat = 1098.0 / 1076.0

    var body: some View {
        Color.clear
            .aspectRatio(Self.cardAspect, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay { cardContent }
            .overlay(alignment: .topLeading) { badge }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onTapGesture {
            ForgeInteractionFeedback.playLightHaptic()
            onOpen()
        }
    }

    private var cardContent: some View {
        ZStack(alignment: .bottom) {
            banner

            LinearGradient(
                colors: [.clear, .black.opacity(0.55)],
                startPoint: .center,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                titleBlock
                infoBar
            }
        }
    }

    // MARK: Banner

    private var bannerColors: [Color] {
        let hexes = card.gradient.count >= 2 ? card.gradient : ["2B2F36", "0E1014"]
        return hexes.map { Color(hex: $0) }
    }

    private var banner: some View {
        LinearGradient(colors: bannerColors, startPoint: .top, endPoint: .bottom)
            .overlay {
                if let name = card.bannerAsset, let ui = UIImage(named: name) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                } else if let url = card.bannerURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Color.clear
                        }
                    }
                }
            }
            .clipped()
    }

    /// Small translucent tab attached to the card's top corner.
    @ViewBuilder
    private var badge: some View {
        if let text = card.badge, !text.isEmpty {
            Text(text)
                .font(T.sans(15, .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 0,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 18,
                        topTrailingRadius: 0,
                        style: .continuous
                    )
                    .fill(.ultraThinMaterial)
                    .overlay(Color.black.opacity(0.22))
                    .clipShape(UnevenRoundedRectangle(
                        topLeadingRadius: 0,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 18,
                        topTrailingRadius: 0,
                        style: .continuous
                    ))
                }
                .environment(\.colorScheme, .dark)
        }
    }

    // MARK: Title + info bar

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(card.title)
                .font(T.sans(26, .bold))
                .foregroundColor(.white)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .minimumScaleFactor(0.8)

            if let subtitle = card.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(T.sans(16, .medium))
                    .foregroundColor(.white.opacity(0.82))
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    private var metaLine: String {
        [card.app.category, card.app.version]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " • ")
    }

    private var infoBar: some View {
        HStack(spacing: 12) {
            CachedAppIcon(url: card.app.iconURL, size: 40, cornerRadius: 10)

            VStack(alignment: .leading, spacing: 2) {
                Text(card.app.name)
                    .font(T.sans(17, .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if !metaLine.isEmpty {
                    Text(metaLine)
                        .font(T.sans(13, .medium))
                        .foregroundColor(.white.opacity(0.72))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            getButton
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background {
            Rectangle().fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.18))
        }
        .environment(\.colorScheme, .dark)
    }

    // MARK: Install button (same flow as the Apps tab)

    private var getButton: some View {
        let app = card.app
        let isLoading = repositories.activeInstallID == app.id
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        let isDisabled = app.downloadURL == nil ||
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
                    InstallLoadingAnimation(color: .white)
                } else {
                    Text(isArabic ? "تثبيت" : "GET")
                        .font(T.sans(isArabic ? 17 : 15, .bold))
                }
            }
            .foregroundColor(.white)
            .frame(width: 72, height: 28)
            .background(Color.white.opacity(0.22), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.52 : 1)
    }
}
