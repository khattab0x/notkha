import SwiftUI
import UIKit

struct AboutView: View {
    @Environment(\.forgeTheme) private var T
    @Environment(\.openURL) private var openURL

    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    // Follows the app language: English name in English, Arabic name in Arabic/Kurdish.
    private var developerName: String {
        AppLanguage.usesArabicScript(languageCode) ? "خطاب إبراهيم" : "Khattab Ibrahim"
    }
    private let telegramURL = "https://t.me/NotKhattab"
    private let tiktokURL = "https://www.tiktok.com/@notkhattab"

    var body: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    VStack(spacing: 16) {
                        aboutInfoCard
                        contactCard
                    }
                    .padding(.top, 32)
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .background { ForgeBackdrop() }
                .toolbar(.hidden, for: .navigationBar)
            }
        }
    }

    private var aboutInfoCard: some View {
        VStack(spacing: 0) {
            Image("iStoreIcon")
                .resizable()
                .scaledToFit()
                .frame(width: 78, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
                .padding(.bottom, 14)

            Text(verbatim: "Ksign")
                .font(T.display(28))
                .foregroundColor(T.ink)
                .multilineTextAlignment(.center)

            VStack(spacing: 5) {
                Text("Developer")
                    .font(T.sans(15, .medium))
                    .foregroundColor(T.ink2)

                Text(verbatim: developerName)
                    .font(T.sans(19, .semibold))
                    .foregroundColor(T.ink)
            }
            .padding(.top, 18)

            shortDivider
                .padding(.top, 20)

            Text("A specialized tool for signing and installing IPA apps directly on your device")
                .font(T.sans(14, .medium))
                .foregroundColor(T.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)
                .padding(.horizontal, 6)
        }
        .cardSurface
    }

    private var contactCard: some View {
        VStack(spacing: 0) {
            Text("Contact Developer")
                .font(T.sans(17, .semibold))
                .foregroundColor(T.ink)

            HStack(spacing: 12) {
                socialButton(title: "Telegram", icon: "paperplane.fill", brandAsset: nil, url: telegramURL)
                socialButton(title: "TikTok", icon: nil, brandAsset: "TikTokLogo", url: tiktokURL)
            }
            .padding(.top, 16)
        }
        .cardSurface
    }

    private var shortDivider: some View {
        Rectangle()
            .fill(T.rule)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22)
    }

    private func socialButton(title: String, icon: String?, brandAsset: String?, url: String) -> some View {
        Button {
            let haptic = UIImpactFeedbackGenerator(style: .light)
            haptic.prepare()
            haptic.impactOccurred()
            guard let destination = URL(string: url) else { return }
            openURL(destination)
        } label: {
            HStack(spacing: 8) {
                if let brandAsset {
                    Image(brandAsset)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 20, height: 20)
                } else if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: .semibold))
                }
                Text(verbatim: title)
                    .font(T.sans(16, .bold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    // Fixed blue so the buttons stay blue in every theme.
                    .fill(Color(red: 0.25, green: 0.56, blue: 0.97))
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(GlassTactileButtonStyle())
    }
}

private extension View {
    var cardSurface: some View {
        self
            .padding(.horizontal, 18)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
            .glassSurface(.card, cornerRadius: 28)
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color.primary.opacity(0.10), lineWidth: AppStroke.hairline)
            }
            .padding(.horizontal, 16)
    }
}
