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

    @Environment(\.layoutDirection) private var layoutDirection
    @State private var bannerImage: UIImage?
    @State private var accent: Color?

    @MainActor private static let imageCache = NSCache<NSURL, UIImage>()

    private let radius: CGFloat = 34

    /// Card color: taken from the bottom of the banner, like the App Store.
    private var tint: Color {
        accent ?? Color(hex: card.gradient.last ?? "24262C")
    }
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
                .strokeBorder(tint, lineWidth: 3)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .task(id: card.bannerURL) { await loadBanner() }
        .onTapGesture {
            ForgeInteractionFeedback.playLightHaptic()
            onOpen()
        }
    }

    private var cardContent: some View {
        VStack(spacing: 0) {
            // Picture area: the title sits on a soft blur of the banner.
            Color.clear
                .overlay(alignment: .bottom) { titleBlock }
            infoBar
        }
        .background {
            ZStack {
                banner

                banner
                    .blur(radius: 28, opaque: true)
                    .mask(fade(from: 0.50, to: 0.70))

                LinearGradient(
                    stops: [
                        .init(color: tint.opacity(0), location: 0.50),
                        .init(color: tint.opacity(0.85), location: 0.82)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .allowsHitTesting(false)
        }
    }

    private func fade(from: CGFloat, to: CGFloat) -> LinearGradient {
        LinearGradient(
            stops: [.init(color: .clear, location: from), .init(color: .black, location: to)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: Banner

    private var bannerColors: [Color] {
        let hexes = card.gradient.count >= 2 ? card.gradient : ["2B2F36", "0E1014"]
        return hexes.map { Color(hex: $0) }
    }

    private var banner: some View {
        LinearGradient(colors: bannerColors, startPoint: .top, endPoint: .bottom)
            .overlay {
                if let ui = bannerImage {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
    }

    private func loadBanner() async {
        if let name = card.bannerAsset, let ui = UIImage(named: name) {
            show(ui)
            return
        }
        guard let url = card.bannerURL else { return }
        if let cached = Self.imageCache.object(forKey: url as NSURL) {
            show(cached)
            return
        }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let ui = UIImage(data: data) else { return }
        Self.imageCache.setObject(ui, forKey: url as NSURL)
        show(ui)
    }

    private func show(_ image: UIImage) {
        bannerImage = image
        accent = Self.bottomColor(of: image)
    }

    /// Average color of the lower third, darkened enough for white text.
    private static func bottomColor(of image: UIImage) -> Color? {
        guard let cg = image.cgImage,
              let part = cg.cropping(to: CGRect(
                x: 0, y: cg.height * 2 / 3,
                width: cg.width, height: cg.height / 3)) else { return nil }
        let side = 8
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side,
                bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(part, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        var sum: [CGFloat] = [0, 0, 0]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            for c in 0..<3 { sum[c] += CGFloat(pixels[i + c]) }
        }
        let total = CGFloat(side * side) * 255
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(red: sum[0] / total, green: sum[1] / total, blue: sum[2] / total, alpha: 1)
            .getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: Double(h), saturation: Double(s), brightness: Double(min(b, 0.52)))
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
                        bottomLeadingRadius: layoutDirection == .rightToLeft ? 18 : 0,
                        bottomTrailingRadius: layoutDirection == .rightToLeft ? 0 : 18,
                        topTrailingRadius: 0,
                        style: .continuous
                    )
                    .fill(tint)
                    .environment(\.layoutDirection, .leftToRight)
                }
        }
    }

    // MARK: Title + info bar

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(card.title)
                .font(T.sans(22, .bold))
                .foregroundColor(.white)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .minimumScaleFactor(0.85)

            if let subtitle = card.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(T.sans(14, .medium))
                    .foregroundColor(.white.opacity(0.82))
                    .multilineTextAlignment(.leading)
                    .lineLimit(1)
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
            tint.overlay(Color.white.opacity(0.08))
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
