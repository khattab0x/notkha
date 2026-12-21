import SwiftUI
import UIKit

// MARK: - Favorites helper

extension RepoApp {
    /// Unique per catalog entry. `id` is the bundle identifier, which tweaked
    /// variants (YouTube++, YouTube Pro, …) and copies of the same app in several
    /// sources all share, so favoriting by `id` favorited every one of them.
    var favoriteKey: String {
        "\(bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
    }
}

enum Favorites {
    /// UserDefaults key holding `[favoriteKey: timeIntervalSince1970]` so the
    /// Favorites screen can sort by the date each app was added.
    static let addedAtKey = "favorites.addedAt"

    static func ids(_ raw: String) -> Set<String> {
        Set(raw.split(separator: "\n").map(String.init))
    }

    static func addedDates() -> [String: Double] {
        guard let data = UserDefaults.standard.data(forKey: addedAtKey),
              let dict = try? JSONDecoder().decode([String: Double].self, from: data)
        else { return [:] }
        return dict
    }

    private static func saveAddedDates(_ dict: [String: Double]) {
        if let data = try? JSONEncoder().encode(dict) {
            UserDefaults.standard.set(data, forKey: addedAtKey)
        }
    }

    static func toggled(_ id: String, in raw: String) -> String {
        var set = ids(raw)
        var dates = addedDates()
        if set.contains(id) {
            set.remove(id)
            dates[id] = nil
        } else {
            set.insert(id)
            dates[id] = Date().timeIntervalSince1970
        }
        saveAddedDates(dates)
        return set.sorted().joined(separator: "\n")
    }

    /// Removes several favorites at once (Edit mode → trash).
    static func removed(_ keys: Set<String>, from raw: String) -> String {
        let set = ids(raw).subtracting(keys)
        var dates = addedDates()
        keys.forEach { dates[$0] = nil }
        saveAddedDates(dates)
        return set.sorted().joined(separator: "\n")
    }

    /// "Delete all favorites".
    static func cleared() -> String {
        saveAddedDates([:])
        return ""
    }
}

// MARK: - Flat (non-glass) row styling for the Settings list

private struct FlatRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private extension View {
    /// Plain solid card, like a native grouped list row: no glass, no gradient, no rim.
    func flatRowSurface(radius: CGFloat = 22) -> some View {
        background(
            Color(light: "FFFFFF", dark: "1C1C1E"),
            in: RoundedRectangle(cornerRadius: radius, style: .continuous)
        )
    }
}

// MARK: - Settings tab

struct SettingsView: View {
    /// true when presented as a sheet from the Apps tab (shows a close button).
    var showsCloseButton: Bool = false
    /// Used when Settings is hosted as an overlay (no sheet to dismiss).
    var onClose: (() -> Void)? = nil

    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var certStore: CertificateStore
    @EnvironmentObject private var profileStore: ProfileStore
    @EnvironmentObject private var repoStore: RepositoryStore
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("app.appearance") private var appearance = "dark"
    @AppStorage("favorites.ids") private var favoritesRaw = ""

    @State private var statusMessage: String?

    /// "server" or "device".
    @AppStorage("app.installMethod") private var installMethod = "server"

    @AppStorage("app.accentHex") private var accentHex = "F7D54A"
    /// Row icons follow the color chosen in Appearance → "لون المظهر".
    private var rowBlue: Color { Color(hex: accentHex) }

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var languageName: String {
        switch AppLanguage(rawValue: languageCode) ?? .english {
        case .english: return "English"
        case .arabic: return "العربية"
        case .kurdish: return "کوردی"
        }
    }

    private var appearanceName: String {
        AppearanceSettingsView.title(for: appearance, languageCode: languageCode)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    if showsCloseButton { header } else { titleView }

                    // Main list (one card)
                    VStack(spacing: 0) {
                        NavigationLink {
                            CertificatesSheet().toolbar(.hidden, for: .navigationBar)
                        } label: {
                            menuRow(symbol: "checkmark.seal", title: tr("Certificates", "الشهادات", "بڕوانامەکان"))
                        }
                        rowDivider
                        NavigationLink {
                            UpdatesSheet().toolbar(.hidden, for: .navigationBar)
                        } label: {
                            menuRow(symbol: "arrow.triangle.2.circlepath", title: tr("Updates", "التحديثات", "نوێکارییەکان"))
                        }
                        rowDivider
                        NavigationLink {
                            NotificationsSettingsView().toolbar(.hidden, for: .navigationBar)
                        } label: {
                            menuRow(symbol: "bell", title: tr("Notifications", "الإشعارات", "ئاگادارکردنەوەکان"))
                        }
                        rowDivider
                        NavigationLink {
                            AppearanceSettingsView().toolbar(.hidden, for: .navigationBar)
                        } label: {
                            menuRow(title: tr("Appearance", "المظهر", "ڕووکار")) {
                                PaintBrushGlyph(color: rowBlue)
                                    .frame(width: 27, height: 27)
                            }
                        }
                        rowDivider
                        NavigationLink {
                            LanguageSettingsView().toolbar(.hidden, for: .navigationBar)
                        } label: {
                            menuRow(symbol: "globe", title: tr("Translation", "الترجمة", "وەرگێڕان"))
                        }
                        rowDivider
                        NavigationLink {
                            FavoritesView().toolbar(.hidden, for: .navigationBar)
                        } label: {
                            menuRow(symbol: "heart.fill", title: tr("Favorites", "المفضلة", "دڵخوازەکان"))
                        }
                        rowDivider
                        NavigationLink {
                            supportScreen.toolbar(.hidden, for: .navigationBar)
                        } label: {
                            menuRow(symbol: "headphones.circle.fill", title: tr("Support", "الدعم", "پشتگیری"))
                        }
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface(radius: 32)
                    .padding(.horizontal, 20)

                    // Install method
                    installMethodRow
                        .flatRowSurface(radius: 32)
                        .padding(.horizontal, 20)
                        .padding(.top, 35)

                    // Reset
                    NavigationLink {
                        ResetSettingsView().toolbar(.hidden, for: .navigationBar)
                    } label: {
                        menuRow(symbol: "trash", title: tr("Reset", "إعادة تعيين", "ڕێکخستنەوە"))
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface(radius: 32)
                    .padding(.horizontal, 20)
                    .padding(.top, 35)
                    footnote(tr(
                        "Resets app sources, certificates, signed apps and favorites.",
                        "إعادة تعيين مصادر التطبيقات، والشهادات، والتطبيقات الموقّعة، والمفضلة."
                    ))

                    if let statusMessage {
                        Text(statusMessage)
                            .font(T.sans(15, .semibold))
                            .foregroundColor(T.good)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 24)
                            .padding(.top, 10)
                    }
                }
                .padding(.top, showsCloseButton ? 0 : 30)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: Install method

    /// Menu and selected value stay neutral: they don't take the Appearance color.
    private var installMethodRow: some View {
        Menu {
            Picker(selection: $installMethod) {
                Label(tr("Install from Server", "تثبيت من السيرفر", "دامەزراندن لە سێرڤەرەوە"),
                      systemImage: "desktopcomputer")
                    .tag("server")
                Label(tr("Download from Device", "تنزيل من الجهاز", "داگرتن لە ئامێرەوە"),
                      systemImage: "iphone")
                    .tag("device")
            } label: {
                EmptyView()
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(rowBlue)
                    .frame(width: 26)
                Text(tr("Install Type", "نوع التثبيت", "جۆری دامەزراندن"))
                    .font(T.sans(16, .semibold))
                    .foregroundColor(T.ink)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Image(systemName: installMethod == "device" ? "iphone" : "desktopcomputer")
                        .font(.system(size: 20, weight: .medium))
                    Text(installMethod == "device"
                         ? tr("From Device", "تنزيل من الجهاز", "لە ئامێرەوە")
                         : tr("From Server", "تثبيت من السيرفر", "لە سێرڤەرەوە"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .bold))
                }
                .font(T.sans(16.5, .medium))
                .foregroundColor(T.ink3)
            }
            .padding(.horizontal, 20)
            .frame(height: 53.6)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .tint(.primary)
    }

    // MARK: Support

    private var supportScreen: some View {
        SupportScreen(title: tr("Support", "الدعم", "پشتگیری")) {
            VStack(spacing: 0) {
                socialRow(tr("Telegram", "تيليجرام", "تێلێگرام"), SocialIcon.telegram, 16.5, ksignTelegramURL)
                rowDivider
                socialRow(tr("YouTube", "يوتيوب", "یوتیوب"), SocialIcon.youtube, 20, ksignYouTubeURL)
                rowDivider
                socialRow(tr("Instagram", "انستغرام", "ئینستاگرام"), SocialIcon.instagram, 20, ksignInstagramURL)
                rowDivider
                socialRow(tr("TikTok", "تيك توك", "تیکتۆک"), SocialIcon.tiktok, 17, ksignTikTokURL)
            }
            .buttonStyle(FlatRowButtonStyle())
            .flatRowSurface(radius: 32)
            .padding(.horizontal, 20)
        }
    }

    private func socialRow(_ title: String, _ icon: String, _ size: CGFloat, _ url: String) -> some View {
        Button {
            openKsignLink(url)
        } label: {
            menuRow(title: title) {
                SocialIcon(data: icon, color: rowBlue, size: size)
            }
        }
    }

    // MARK: Social links

    private let ksignInstagramURL = "https://www.instagram.com/k304?bqrl=Z2tidGxmbnVpdDFm&utm_source=qr"
    private let ksignTelegramURL = "https://t.me/ksign3"
    private let ksignYouTubeURL = "https://youtube.com/@lxe1k?si=BgoVbkumJVh9R_lh"
    private let ksignTikTokURL = "https://www.tiktok.com/@notkhattab"

    private func openKsignLink(_ urlString: String) {
        let haptic = UIImpactFeedbackGenerator(style: .light)
        haptic.prepare()
        haptic.impactOccurred()
        guard let url = URL(string: urlString) else { return }
        openURL(url)
    }

    // MARK: Header

    /// Compact centered title with the round glass button on the right in
    /// Arabic / Kurdish (left in English), like the other pushed screens.
    private var header: some View {
        ZStack {
            Text(tr("Settings", "الإعدادات", "ڕێکخستنەکان"))
                .font(T.sans(16.5, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
            DirectionalGlassBackButton(action: {
                if let onClose { onClose() } else { dismiss() }
            })
        }
        .frame(height: 44)
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 20)
        .padding(.bottom, 45)
    }

    private var topRow: some View {
        let close = GlassBackButton(action: {
            if let onClose { onClose() } else { dismiss() }
        })

        return HStack {
            if isArabic {
                Spacer(minLength: 8)
                close
            } else {
                close
                Spacer(minLength: 8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var titleView: some View {
        Text(tr("Settings", "الإعدادات", "ڕێکخستنەکان"))
            .font(T.sans(34, .bold))
            .foregroundColor(T.ink)
            .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 7)
            .environment(\.layoutDirection, .leftToRight)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(T.sans(22, .bold))
            .foregroundColor(T.ink)
            .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 40)
            .padding(.top, 30)
            .padding(.bottom, 8)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(T.sans(13, .medium))
            .lineSpacing(4.5)
            .foregroundColor(T.ink3)
            .multilineTextAlignment(isArabic ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 40)
            .padding(.top, 10)
    }

    // MARK: Rows

    private var rowDivider: some View {
        Rectangle()
            .fill(T.rule2)
            .frame(height: AppStroke.hairline)
            .padding(.leading, 60)
            .padding(.trailing, 20)
    }

    private func menuRow(symbol: String, title: String, value: String? = nil, weight: Font.Weight = .medium) -> some View {
        menuRow(title: title, value: value) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: weight))
                .foregroundColor(rowBlue)
        }
    }

    private func menuRow<Icon: View>(title: String, value: String? = nil, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 14) {
            icon()
                .frame(width: 26)
            Text(title)
                .font(T.sans(16, .semibold))
                .foregroundColor(T.ink)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(T.sans(14, .medium))
                    .foregroundColor(T.ink3)
            }
            Image(systemName: "chevron.forward")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(T.ink3)
        }
        .padding(.horizontal, 20)
        .frame(height: 53.6)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// "Support" page: centered title, round back button and the social accounts card.
private struct SupportScreen<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ZStack {
                    Text(title)
                        .font(T.sans(16.5, .bold))
                        .foregroundColor(T.ink)
                    DirectionalGlassBackButton(action: { dismiss() })
                }
                .frame(height: 44)
                .environment(\.layoutDirection, .leftToRight)
                .padding(.horizontal, 20)
                .padding(.bottom, 45)

                content()
            }
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .scrollContentBackground(.hidden)
        .background { ForgeBackdrop() }
    }
}

/// Social row icons stored as code (no asset files), tinted with the theme color.
private struct SocialIcon: View {
    let data: String
    let color: Color
    let size: CGFloat

    var body: some View {
        if let raw = Data(base64Encoded: data), let image = UIImage(data: raw) {
            Image(uiImage: image)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundColor(color)
                .frame(width: size, height: size)
        }
    }

    static let youtube = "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"
    static let instagram = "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"
    static let tiktok = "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"
    static let telegram = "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"
}

/// Wide flat paint brush (outlined, handle with a dot) for the Appearance row.
private struct PaintBrushShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Bristles
        p.move(to: CGPoint(x: -5, y: -1))
        p.addLine(to: CGPoint(x: -5.5, y: -10))
        p.addQuadCurve(to: CGPoint(x: -4, y: -11.5), control: CGPoint(x: -5.5, y: -11.5))
        p.addLine(to: CGPoint(x: 4, y: -11.5))
        p.addQuadCurve(to: CGPoint(x: 5.5, y: -10), control: CGPoint(x: 5.5, y: -11.5))
        p.addLine(to: CGPoint(x: 5.5, y: -1))
        p.move(to: CGPoint(x: 5.2, y: -9))
        p.addCurve(to: CGPoint(x: 3.5, y: -2.5),
                   control1: CGPoint(x: 3, y: -8), control2: CGPoint(x: 2.2, y: -5.5))
        // Ferrule
        p.addRoundedRect(in: CGRect(x: -5.5, y: -1, width: 11, height: 4.5),
                         cornerSize: CGSize(width: 1.2, height: 1.2))
        // Handle
        p.move(to: CGPoint(x: -2.5, y: 3.5))
        p.addLine(to: CGPoint(x: -2.5, y: 8.5))
        p.addCurve(to: CGPoint(x: 2.5, y: 8.5),
                   control1: CGPoint(x: -2.5, y: 11.3), control2: CGPoint(x: 2.5, y: 11.3))
        p.addLine(to: CGPoint(x: 2.5, y: 3.5))
        // Dot
        p.addEllipse(in: CGRect(x: -0.3, y: 8.0, width: 0.6, height: 0.6))

        let k = min(rect.width, rect.height) / 24
        let t = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: k, y: k)
            .rotated(by: .pi / 4)
        return p.applying(t)
    }
}

private struct PaintBrushGlyph: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let k = min(geo.size.width, geo.size.height) / 24
            PaintBrushShape()
                .stroke(color, style: StrokeStyle(lineWidth: 1.7 * k, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Pushed screen shell: centered title + floating round back button
/// (same look as Sources / Library / Updates).
struct ForgeScreen<Content: View>: View {
    let title: String
    var showsBackButton: Bool = true
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T

    @ViewBuilder
    var body: some View {
        if showsBackButton {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 0) {
                        ForgeBackHeader(title: title, action: { dismiss() })
                            .padding(.horizontal, T.pad)
                        content()
                            .padding(.top, 20)
                    }
                    .padding(.top, 12)
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .background { ForgeBackdrop() }
                .toolbar(.hidden, for: .navigationBar)
            }
        } else {
            NavigationStack {
                ScrollView {
                    content()
                        .padding(.top, 20)
                        .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .background { ForgeBackdrop() }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}

// MARK: - Language (Translation)

/// "Translation" screen: compact centered title, round glass back button,
/// a gray "Choose language" label and one rounded card with one row per
/// language (name on the right, accent checkmark on the left in Arabic).
/// Only the languages that exist in the project are listed.
struct LanguageSettingsView: View {
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    /// Only the project's own languages.
    private let options: [AppLanguage] = [.arabic, .english, .kurdish]

    private let rowHeight: CGFloat = 50
    private let cardRadius: CGFloat = 30

    private var isRTL: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    /// Language name written in the current app language.
    private func name(for language: AppLanguage) -> String {
        switch language {
        case .arabic:  return tr("Arabic", "العربية", "عەرەبی")
        case .english: return tr("English", "الإنجليزية", "ئینگلیزی")
        case .kurdish: return tr("Kurdish", "الكردية", "کوردی")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, T.pad)
                    sectionLabel
                    card
                        .padding(.horizontal, T.pad)
                }
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: Header

    private var header: some View {
        ZStack {
            Text(tr("Translation", "الترجمة", "وەرگێڕان"))
                .font(T.sans(24, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
            // Back button on the right in Arabic / Kurdish, left in English.
            DirectionalGlassBackButton(action: { dismiss() })
        }
        .frame(height: 44)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var sectionLabel: some View {
        Text(tr("Choose language", "اختر اللغة", "زمان هەڵبژێرە"))
            .font(T.sans(20, .semibold))
            .foregroundColor(T.ink2)
            .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, T.pad + 6)
            .padding(.top, 26)
            .padding(.bottom, 12)
    }

    // MARK: Card

    private var card: some View {
        VStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                languageRow(options[index])
                if index < options.count - 1 {
                    Rectangle()
                        .fill(T.rule)
                        .frame(height: AppStroke.hairline)
                        .padding(.horizontal, 18)
                }
            }
        }
        .flatRowSurface(radius: cardRadius)
    }

    private func languageRow(_ language: AppLanguage) -> some View {
        let selected = languageCode == language.rawValue

        let label = Text(verbatim: name(for: language))
            .font(T.sans(20, .semibold))
            .foregroundColor(T.ink)
            .lineLimit(1)

        let tick = Image(systemName: "checkmark")
            .font(.system(size: 20, weight: .bold))
            .foregroundColor(T.accent2)
            .opacity(selected ? 1 : 0)

        return Button {
            ForgeInteractionFeedback.playLightHaptic()
            languageCode = language.rawValue
            UserDefaults.standard.set(true, forKey: "app.language.userSelected")
        } label: {
            // Fixed physical layout: Arabic / Kurdish -> name on the right,
            // checkmark on the left; English -> mirrored.
            HStack(spacing: 0) {
                if isRTL {
                    tick
                    Spacer(minLength: 8)
                    label
                } else {
                    label
                    Spacer(minLength: 8)
                    tick
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 20)
            .frame(height: rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(FlatRowButtonStyle())
    }
}

// MARK: - Appearance

struct AppearanceSettingsView: View {
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("app.appearance") private var appearance = "dark"
    @AppStorage("app.accentHex") private var accentHex = "F7D54A"
    /// "standard" or "largeDescription" - how an app row looks in the source lists.
    @AppStorage("app.sourceRowStyle") private var sourceRowStyle = "standard"

    static let options = ["system", "light", "dark"]

    static func title(for value: String, languageCode: String) -> String {
        switch value {
        case "system": return AppLanguage.pick(languageCode, en: "Default", ar: "افتراضي", ku: "بنەڕەت")
        case "light": return AppLanguage.pick(languageCode, en: "Light", ar: "فاتح", ku: "ڕووناک")
        default: return AppLanguage.pick(languageCode, en: "Dark", ar: "داكن", ku: "تاریک")
        }
    }

    private var isRTL: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutDirection) private var baseDirection

    /// Screen positions used to tell whether the page has scrolled under the header.
    @State private var headerBottom: CGFloat = 0
    @State private var contentTop: CGFloat = 0

    private var isScrolled: Bool { contentTop < headerBottom - 2 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    sectionTitle(tr("Sources", "المصادر", "سەرچاوەکان"), topPadding: 0)

                    sourcesCard
                        .flatRowSurface(radius: 32)
                        .padding(.horizontal, T.pad)

                    sectionTitle(tr("App Color", "لون التطبيق", "ڕەنگی بەرنامە"), topPadding: 26)

                    colorCard
                        .flatRowSurface(radius: 32)
                        .padding(.horizontal, T.pad)
                }
                .padding(.top, 10)
                .padding(.bottom, 40)
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(key: AppearanceContentTopKey.self,
                                               value: geo.frame(in: .global).minY)
                    }
                }
                .environment(\.layoutDirection, baseDirection)
            }
            // Native iOS scroll bar, on the left in Arabic / Kurdish.
            .scrollIndicators(.visible)
            .onPreferenceChange(AppearanceContentTopKey.self) { contentTop = $0 }
            .environment(\.layoutDirection, isRTL ? .rightToLeft : baseDirection)
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .top, spacing: 0) { pinnedHeader }
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    /// Stays at the top while the page scrolls under it.
    private var pinnedHeader: some View {
        ZStack {
            Text(tr("Appearance", "المظهر", "ڕووکار"))
                .font(T.sans(16.5, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
            DirectionalGlassBackButton(action: { dismiss() })
        }
        .frame(height: 44)
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { headerBottom = geo.frame(in: .global).maxY }
                    .onChange(of: geo.frame(in: .global).maxY) { headerBottom = $0 }
            }
        }
        // Soft glass, shown only while the page is scrolled.
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color(uiColor: .systemBackground).opacity(0.55))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(T.rule2).frame(height: AppStroke.hairline)
                }
                .ignoresSafeArea(edges: .top)
                .opacity(isScrolled ? 1 : 0)
                .animation(.easeInOut(duration: 0.2), value: isScrolled)
        }
        .environment(\.layoutDirection, baseDirection)
    }

    // MARK: Sources preview card (Standard / Large description)

    private var appVersionText: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
    }

    private var previewTagline: String {
        tr("Great app", "تطبيق رائع", "بەرنامەیەکی نایاب")
    }

    private func sectionTitle(_ text: String, topPadding: CGFloat) -> some View {
        Text(text)
            .font(T.sans(28, .bold))
            .foregroundColor(T.ink)
            .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, T.pad + 6)
            .padding(.top, topPadding)
            .padding(.bottom, 10)
    }

    /// Live preview of an app row (Ksign icon + name + "version - tagline"),
    /// followed by the two style options.
    private var sourcesCard: some View {
        let large = sourceRowStyle == "largeDescription"
        // Standard: the hairline stops before the icon. Large: full width.
        let iconInset: CGFloat = 77
        let sideInset: CGFloat = 18
        let firstDivider = Rectangle()
            .fill(T.rule)
            .frame(height: AppStroke.hairline)
            .padding(.leading, isRTL ? sideInset : (large ? sideInset : iconInset))
            .padding(.trailing, isRTL ? (large ? sideInset : iconInset) : sideInset)
        let divider = Rectangle()
            .fill(T.rule)
            .frame(height: AppStroke.hairline)
            .padding(.horizontal, sideInset)

        return VStack(spacing: 0) {
            previewRow(large: large)
            firstDivider
            styleOption(tr("Standard", "قياسي", "ستاندارد"), value: "standard")
            divider
            styleOption(tr("Large Description", "وصف كبير", "وەسفی گەورە"), value: "largeDescription")
        }
        .animation(.easeInOut(duration: 0.2), value: sourceRowStyle)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func previewRow(large: Bool) -> some View {
        let icon = Image("KsignLogo")
            .resizable()
            .scaledToFill()
            .frame(width: 50, height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

        let texts = VStack(alignment: isRTL ? .trailing : .leading, spacing: 3) {
            Text(verbatim: "Ksign")
                .font(T.sans(20, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
            Text(verbatim: "\(appVersionText) \u{2022} \(previewTagline)")
                .font(T.sans(16, .medium))
                .foregroundColor(T.ink3)
                .lineLimit(1)
                .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
        }

        return VStack(spacing: 7) {
            HStack(spacing: 9) {
                if isRTL {
                    Spacer(minLength: 0)
                    texts
                    icon
                } else {
                    icon
                    texts
                    Spacer(minLength: 0)
                }
            }
            if large {
                Text(previewTagline)
                    .font(T.sans(18, .medium))
                    .foregroundColor(T.ink3)
                    .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
                    .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private func styleOption(_ title: String, value: String) -> some View {
        let label = Text(title)
            .font(T.sans(18, .medium))
            .foregroundColor(T.ink)
        let tick = Image(systemName: "checkmark")
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(T.accent2)
            .opacity(sourceRowStyle == value ? 1 : 0)
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { sourceRowStyle = value }
        } label: {
            HStack {
                if isRTL {
                    tick
                    Spacer()
                    label
                } else {
                    label
                    Spacer()
                    tick
                }
            }
            .padding(.horizontal, 18)
            .frame(height: 49)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: App color (tap a color to apply it - no color picker)

    private struct AccentOption: Identifiable {
        let hex: String
        let en: String
        let ar: String
        let ku: String
        var id: String { hex }
    }

    /// The only selectable colors. The first one is the app default.
    private static let accentOptions: [AccentOption] = [
        AccentOption(hex: "3B8BF5", en: "Blue (Default)", ar: "أزرق (الافتراضي)", ku: "شین (بنەڕەت)"),
        AccentOption(hex: "5E8DF0", en: "Sky Blue", ar: "أزرق سماوي", ku: "شینی ئاسمانی"),
        AccentOption(hex: "F08A91", en: "Cherry", ar: "كرزي", ku: "گیلاسی"),
        AccentOption(hex: "EB4F4A", en: "Red", ar: "أحمر", ku: "سور"),
        AccentOption(hex: "F29A45", en: "Orange", ar: "برتقالي", ku: "پرتەقاڵی"),
        AccentOption(hex: "F7D54A", en: "Yellow", ar: "أصفر", ku: "زەرد"),
        AccentOption(hex: "5FCB63", en: "Green", ar: "أخضر", ku: "سەوز"),
        AccentOption(hex: "C943EA", en: "Purple", ar: "بنفسجي", ku: "مۆر"),
        AccentOption(hex: "E94560", en: "Pink", ar: "وردي", ku: "پەمەیی"),
        AccentOption(hex: "6B77F5", en: "Indigo", ar: "نيلي", ku: "نیلی"),
        AccentOption(hex: "4EC5B8", en: "Mint", ar: "نعناعي", ku: "نعناعی"),
        AccentOption(hex: "56A9E0", en: "Light Blue", ar: "سماوي", ku: "ئاسمانی"),
        AccentOption(hex: "4FD1D9", en: "Teal", ar: "تيل", ku: "تیل")
    ]

    private var colorCard: some View {
        let sideInset: CGFloat = 18
        // Hairline between color rows stops before the color dot (18pt dot + gap).
        let dotInset: CGFloat = sideInset + 18 + 6
        // Hairline under the preview stops before the big circle.
        let circleInset: CGFloat = 77
        let previewDivider = Rectangle()
            .fill(T.rule)
            .frame(height: AppStroke.hairline)
            .padding(.leading, isRTL ? sideInset : circleInset)
            .padding(.trailing, isRTL ? circleInset : sideInset)
        let rowDivider = Rectangle()
            .fill(T.rule)
            .frame(height: AppStroke.hairline)
            .padding(.leading, isRTL ? sideInset : dotInset)
            .padding(.trailing, isRTL ? dotInset : sideInset)

        return VStack(spacing: 0) {
            colorPreviewRow
            previewDivider
            ForEach(Array(Self.accentOptions.enumerated()), id: \.element.id) { index, option in
                colorOptionRow(option)
                if index < Self.accentOptions.count - 1 { rowDivider }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private var colorPreviewRow: some View {
        let circle = Circle()
            .fill(Color(hex: accentHex))
            .frame(width: 51, height: 51)
        let texts = VStack(alignment: isRTL ? .trailing : .leading, spacing: 3) {
            Text(tr("App Color", "لون التطبيق", "ڕەنگی بەرنامە"))
                .font(T.sans(20, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
            Text(tr("This is the current main color",
                    "هذا هو اللون الأساسي الحالي",
                    "ئەمە ڕەنگی سەرەکی ئێستایە"))
                .font(T.sans(16, .medium))
                .foregroundColor(T.ink3)
                .lineLimit(1)
        }
        return HStack(spacing: 9) {
            if isRTL {
                Spacer(minLength: 0)
                texts
                circle
            } else {
                circle
                texts
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
    }

    private func colorOptionRow(_ option: AccentOption) -> some View {
        let selected = accentHex.caseInsensitiveCompare(option.hex) == .orderedSame
        let dot = Circle()
            .fill(Color(hex: option.hex))
            .frame(width: 18, height: 18)
        let label = Text(tr(option.en, option.ar, option.ku))
            .font(T.sans(18, .medium))
            .foregroundColor(T.ink)
            .lineLimit(1)
        let tick = Image(systemName: "checkmark")
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(Color(hex: accentHex))
            .opacity(selected ? 1 : 0)
        return Button {
            ForgeInteractionFeedback.playLightHaptic()
            withAnimation(.easeInOut(duration: 0.2)) { accentHex = option.hex }
        } label: {
            HStack(spacing: 8) {
                if isRTL {
                    tick
                    Spacer(minLength: 8)
                    label
                    dot
                } else {
                    dot
                    label
                    Spacer(minLength: 8)
                    tick
                }
            }
            .padding(.horizontal, 18)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Notifications

/// Notifications screen: system-permission card (status + master switch) and
/// a card with one switch per notification type.
struct NotificationsSettingsView: View {
    @Environment(\.forgeTheme) private var T
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("settings.notifications") private var notifications = true
    @AppStorage(LocalNotifier.appAddedKey) private var notifyAppAdded = true
    @AppStorage(LocalNotifier.appUpdatedKey) private var notifyAppUpdated = true
    @AppStorage(LocalNotifier.newsKey) private var notifyNews = true

    /// Whether iOS itself currently allows notifications for the app.
    @State private var systemAllowed = true

    private var isRTL: Bool { AppLanguage.usesArabicScript(languageCode) }
    private var isActive: Bool { notifications && systemAllowed }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    var body: some View {
        ForgeScreen(title: tr("Notifications", "الإشعارات", "ئاگادارکردنەوەکان")) {
            VStack(spacing: 0) {
                sectionLabel(tr("System Permission", "إذن النظام", "ڕێگەپێدانی سیستەم"))
                VStack(spacing: 0) {
                    statusRow
                    divider
                    switchRow(
                        symbol: "bell.fill",
                        color: .blue,
                        title: tr("Enable Notifications", "تفعيل الإشعارات", "چالاککردنی ئاگادارکردنەوەکان"),
                        isOn: $notifications
                    )
                    .onChange(of: notifications) { enabled in
                        if enabled {
                            LocalNotifier.requestPermission { refreshSystemStatus() }
                        }
                    }
                }
                .flatRowSurface(radius: 32)
                .padding(.horizontal, T.pad)

                sectionLabel(tr("Notification Types", "أنواع الإشعارات", "جۆرەکانی ئاگادارکردنەوە"))
                VStack(spacing: 0) {
                    switchRow(
                        symbol: "square.and.arrow.down.fill",
                        color: .blue,
                        title: tr("Notify when an app is added", "اشعار عند اضافة تطبيق", "ئاگادارکردنەوە کاتێک بەرنامە زیاد دەکرێت"),
                        isOn: $notifyAppAdded,
                        dimmed: !isActive
                    )
                    divider
                    switchRow(
                        symbol: "arrow.triangle.2.circlepath.circle.fill",
                        color: .green,
                        title: tr("Notify when an app is updated", "اشعار عند تحديث تطبيق", "ئاگادارکردنەوە کاتێک بەرنامە نوێ دەکرێتەوە"),
                        isOn: $notifyAppUpdated,
                        dimmed: !isActive
                    )
                    divider
                    switchRow(
                        symbol: "newspaper.fill",
                        color: Color(red: 0.91, green: 0.25, blue: 0.96),
                        title: tr("Notify when news is added", "اشعار عند اضافة خبر جديد", "ئاگادارکردنەوە کاتێک هەواڵ زیاد دەکرێت"),
                        isOn: $notifyNews,
                        dimmed: !isActive
                    )
                }
                .flatRowSurface(radius: 32)
                .padding(.horizontal, T.pad)

                footnote(tr("You can customize which notifications you receive from Ksign.",
                            "يمكنك تخصيص أنواع الإشعارات التي تريد استقبالها من Ksign.",
                            "دەتوانیت جۆرەکانی ئاگادارکردنەوە کە دەتەوێت لە Ksign وەربگریت ڕێکبخەیت."))
            }
        }
        .onAppear { refreshSystemStatus() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { refreshSystemStatus() }
        }
    }

    private func refreshSystemStatus() {
        LocalNotifier.fetchSystemAllowed { systemAllowed = $0 }
    }

    // MARK: Pieces

    private var statusRow: some View {
        let title: String
        let subtitle: String
        if isActive {
            title = tr("Notifications Enabled", "الإشعارات مفعلة", "ئاگادارکردنەوەکان چالاکن")
            subtitle = tr("You'll receive Ksign notifications instantly.",
                          "ستستقبل إشعارات Ksign فورياً",
                          "ئاگادارکردنەوەکانی Ksign دەستبەجێ وەردەگریت.")
        } else if notifications && !systemAllowed {
            title = tr("Notifications Disabled", "الإشعارات معطلة", "ئاگادارکردنەوەکان ڕاگیراون")
            subtitle = tr("Allow notifications for Ksign in iOS Settings.",
                          "اسمح بالإشعارات لتطبيق Ksign من إعدادات النظام",
                          "ڕێگە بە ئاگادارکردنەوەکانی Ksign بدە لە ڕێکخستنەکانی سیستەم.")
        } else {
            title = tr("Notifications Disabled", "الإشعارات معطلة", "ئاگادارکردنەوەکان ڕاگیراون")
            subtitle = tr("Turn on notifications to get the latest apps.",
                          "قم بتفعيل الإشعارات لتصلك أحدث التطبيقات",
                          "ئاگادارکردنەوەکان چالاک بکە بۆ وەرگرتنی نوێترین بەرنامەکان.")
        }
        let tile = iconTile(symbol: isActive ? "bell.badge.fill" : "bell.slash.fill",
                            color: isActive ? .green : .gray,
                            size: 39)
        let texts = VStack(alignment: isRTL ? .trailing : .leading, spacing: 3) {
            Text(title)
                .font(T.sans(20, .bold))
                .foregroundColor(T.ink)
            Text(subtitle)
                .font(T.sans(14, .medium))
                .foregroundColor(T.ink3)
                .multilineTextAlignment(isRTL ? .trailing : .leading)
        }
        return Button {
            // Only when iOS itself blocks notifications is there something to open.
            if notifications && !systemAllowed,
               let url = URL(string: UIApplication.openSettingsURLString) {
                openURL(url)
            }
        } label: {
            HStack(spacing: 14) {
                if isRTL {
                    Spacer(minLength: 0)
                    texts
                    tile
                } else {
                    tile
                    texts
                    Spacer(minLength: 0)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 14)
            .frame(height: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func switchRow(symbol: String, color: Color, title: String,
                           isOn: Binding<Bool>, dimmed: Bool = false) -> some View {
        let label = Text(title)
            .font(T.sans(18, .bold))
            .foregroundColor(T.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        let toggle = Toggle("", isOn: isOn)
            .labelsHidden()
            .tint(.green)
        return HStack(spacing: 14) {
            if isRTL {
                toggle
                Spacer(minLength: 8)
                label
                iconTile(symbol: symbol, color: color, size: 32)
            } else {
                iconTile(symbol: symbol, color: color, size: 32)
                label
                Spacer(minLength: 8)
                toggle
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 14)
        .frame(height: 54)
        .opacity(dimmed ? 0.45 : 1)
        .disabled(dimmed)
    }

    private func iconTile(symbol: String, color: Color, size: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.48, weight: .bold))
            .foregroundColor(color)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(color.opacity(0.18))
            )
    }

    private var divider: some View {
        Rectangle()
            .fill(T.rule)
            .frame(height: AppStroke.hairline)
            .padding(.horizontal, 14)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(T.sans(20, .semibold))
            .foregroundColor(T.ink2)
            .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, T.pad + 6)
            .padding(.top, 20)
            .padding(.bottom, 8)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(T.sans(15, .medium))
            .foregroundColor(T.ink3)
            .multilineTextAlignment(isRTL ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, T.pad + 6)
            .padding(.top, 10)
    }
}

// MARK: - App settings

struct AppSettingsView: View {
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("settings.autoRefreshSources") private var autoRefresh = true
    @AppStorage("settings.notifications") private var notifications = true
    @AppStorage("settings.allowCellular") private var allowCellular = true

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    var body: some View {
        ForgeScreen(title: tr("App Settings", "إعدادات التطبيق", "ڕێکخستنەکانی بەرنامە")) {
            VStack(spacing: 0) {
                toggleRow(tr("Auto Update", "تحديث تلقائي", "نوێکردنەوەی خۆکار"), isOn: $autoRefresh)
                divider
                toggleRow(tr("Notifications", "الإشعارات", "ئاگادارکردنەوەکان"), isOn: $notifications)
                    .onChange(of: notifications) { enabled in
                        if enabled { LocalNotifier.requestPermission() }
                    }
                divider
                toggleRow(tr("Cellular", "خلوي", "داتای مۆبایل"), isOn: $allowCellular)
            }
            .flatRowSurface()
            .padding(.horizontal, T.pad)
        }
    }

    private var divider: some View {
        Rectangle().fill(T.rule).frame(height: AppStroke.hairline).padding(.leading, 16)
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(T.sans(17, .semibold))
                .foregroundColor(T.ink)
        }
        .tint(.green)
        .padding(.horizontal, 16)
        .frame(height: 50)
    }
}

// MARK: - Favorites

struct FavoritesView: View {
    /// true when shown as its own bottom tab (hides the back button).
    var isRootTab: Bool = false

    private enum SortField: String {
        case added, updated
    }

    @EnvironmentObject private var repositories: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("favorites.ids") private var favoritesRaw = ""
    @AppStorage("favorites.sortField") private var sortFieldRaw = SortField.added.rawValue
    @AppStorage("favorites.sortAscending") private var sortAscending = true

    @State private var selectedApp: RepoApp?
    @State private var isEditing = false
    @State private var selection = Set<String>()
    @State private var confirmDeleteAll = false
    @State private var confirmDeleteSelected = false
    @State private var isRefreshing = false

    /// Soft purple used for the download button (matches the tab tint).
    private let tint = Color(red: 0.72, green: 0.62, blue: 0.91)

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private var direction: LayoutDirection {
        (AppLanguage(rawValue: languageCode) ?? .english).layoutDirection
    }

    private var cardFill: Color {
        T.isDark ? Color(red: 0.11, green: 0.11, blue: 0.118) : Color(white: 0.94)
    }

    private var buttonFill: Color {
        T.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)
    }

    private var rowHighlight: Color {
        T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08)
    }

    // MARK: Data

    /// One entry per favorited app, even when several sources list the same app.
    private var favoriteApps: [RepoApp] {
        let keys = Favorites.ids(favoritesRaw)
        var seen = Set<String>()
        return repositories.repositories
            .flatMap { repositories.catalog[$0.id]?.apps ?? [] }
            .filter { keys.contains($0.favoriteKey) && seen.insert($0.favoriteKey).inserted }
    }

    private var sortedApps: [RepoApp] {
        let field = SortField(rawValue: sortFieldRaw) ?? .added
        let added = Favorites.addedDates()
        func value(_ app: RepoApp) -> Double {
            switch field {
            case .added: return added[app.favoriteKey] ?? 0
            case .updated: return app.updatedDate?.timeIntervalSince1970 ?? 0
            }
        }
        return favoriteApps.sorted { a, b in
            let va = value(a), vb = value(b)
            if va != vb { return sortAscending ? va < vb : va > vb }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    // MARK: Body

    var body: some View {
        let apps = sortedApps
        return NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    header(hasItems: !apps.isEmpty)
                    if apps.isEmpty {
                        emptyState
                    } else {
                        listCard(apps)
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await refreshSources() }
            .sheet(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
            }
            .confirmationDialog(
                tr("Delete all favorites?", "حذف كل المفضلة؟", "هەموو دڵخوازەکان بسڕدرێنەوە؟"),
                isPresented: $confirmDeleteAll,
                titleVisibility: .visible
            ) {
                Button(tr("Delete All", "حذف الكل", "سڕینەوەی هەموو"), role: .destructive) {
                    favoritesRaw = Favorites.cleared()
                    exitEditing()
                }
                Button(tr("Cancel", "إلغاء", "هەڵوەشاندنەوە"), role: .cancel) {}
            }
            .confirmationDialog(
                tr("Remove selected apps from Favorites?",
                   "إزالة التطبيقات المحددة من المفضلة؟",
                   "بەرنامە دیاریکراوەکان لە دڵخواز لابدرێن؟"),
                isPresented: $confirmDeleteSelected,
                titleVisibility: .visible
            ) {
                Button(tr("Remove", "إزالة", "لابردن"), role: .destructive) {
                    favoritesRaw = Favorites.removed(selection, from: favoritesRaw)
                    exitEditing()
                }
                Button(tr("Cancel", "إلغاء", "هەڵوەشاندنەوە"), role: .cancel) {}
            }
        }
        .environment(\.layoutDirection, direction)
    }

    private func exitEditing() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isEditing = false
            selection.removeAll()
        }
    }

    /// Pull-to-refresh: re-downloads every source so favorites are current.
    private func refreshSources() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let repos = repositories.repositories
        await withTaskGroup(of: Void.self) { group in
            for repo in repos {
                group.addTask {
                    await repositories.refresh(repo)
                }
            }
        }
    }

    // MARK: Header

    private func header(hasItems: Bool) -> some View {
        ZStack {
            Text(tr("Favorites", "المفضلة", "دڵخوازەکان"))
                .font(T.sans(16.5, .bold))
                .foregroundColor(T.ink)
            DirectionalGlassBackButton(action: { dismiss() })
            // The "…" menu sits opposite the back button.
            if hasItems {
                HStack {
                    if !isArabic { Spacer(minLength: 0) }
                    Group {
                        if isEditing { editControls } else { moreMenu }
                    }
                    .environment(\.layoutDirection, direction)
                    if isArabic { Spacer(minLength: 0) }
                }
                .padding(.horizontal, 20)
            }
        }
        .frame(minHeight: 44)
        .environment(\.layoutDirection, .leftToRight)
        .padding(.top, 12)
        .padding(.bottom, 24)
    }

    /// "…" button: sort field, direction, Edit, delete all.
    private var moreMenu: some View {
        Menu {
            Menu {
                Picker(selection: $sortFieldRaw) {
                    Text(tr("Date Added", "تاريخ الإضافة", "بەرواری زیادکردن"))
                        .tag(SortField.added.rawValue)
                    Text(tr("Date Updated", "تاريخ التحديث", "بەرواری نوێکردنەوە"))
                        .tag(SortField.updated.rawValue)
                } label: { EmptyView() }
            } label: {
                Label(tr("Sort By", "الفرز حسب", "ڕیزکردن بەپێی"), systemImage: "arrow.up.arrow.down")
            }

            Menu {
                Picker(selection: $sortAscending) {
                    Text(tr("Ascending", "تصاعدي", "بەرەوژوور")).tag(true)
                    Text(tr("Descending", "تنازلي", "بەرەوخوار")).tag(false)
                } label: { EmptyView() }
            } label: {
                Label(tr("Direction", "الاتجاه", "ئاراستە"),
                      systemImage: sortAscending ? "arrow.up" : "arrow.down")
            }

            Divider()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    selection.removeAll()
                    isEditing = true
                }
            } label: {
                Text(tr("Edit", "تعديل", "دەستکاری"))
            }

            Button(role: .destructive) {
                confirmDeleteAll = true
            } label: {
                Label(tr("Delete All Favorites", "حذف كل المفضلة", "سڕینەوەی هەموو دڵخوازەکان"),
                      systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 44, height: 44)
                .fNavigationGlass(in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(tr("More", "المزيد", "زیاتر"))
    }

    /// Edit mode: "Done" + trash (removes the selected apps).
    private var editControls: some View {
        HStack(spacing: 18) {
            Button {
                exitEditing()
            } label: {
                Text(tr("Done", "تم", "تەواو"))
                    .font(T.sans(17, .semibold))
                    .foregroundColor(T.isDark ? .white : .black)
            }
            Button {
                guard !selection.isEmpty else { return }
                confirmDeleteSelected = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(T.isDark ? .white : .black)
                    .opacity(selection.isEmpty ? 0.35 : 1)
            }
            .disabled(selection.isEmpty)
        }
        .padding(.horizontal, 20)
        .frame(height: 44)
        .fNavigationGlass(in: Capsule())
    }

    // MARK: Content

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "heart")
                .font(.system(size: 30, weight: .semibold))
                .foregroundColor(T.ink3)
            Text(tr("No favorite apps yet", "ماكو تطبيقات بالمفضلة بعد", "هیچ بەرنامەیەکی دڵخواز نییە"))
                .font(T.sans(18, .bold))
                .foregroundColor(T.ink)
            Text(tr("Open an app and tap the heart to save it here.",
                    "افتح التطبيق واضغط القلب حتى تحفظه هنا.",
                    "بەرنامەکە بکەرەوە و دڵ دابگرە بۆ پاشەکەوتکردنی لێرە."))
                .font(T.sans(14, .medium))
                .foregroundColor(T.ink3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 20)
        .glassSurface(.card, cornerRadius: 26)
        .padding(.horizontal, T.pad)
    }

    /// All favorites live in one rounded card, separated by hairlines.
    private func listCard(_ apps: [RepoApp]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(apps.enumerated()), id: \.element.favoriteKey) { index, app in
                favoriteRow(app, showsDivider: index < apps.count - 1)
            }
        }
        .background(cardFill, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, T.pad)
    }

    private func subtitle(for app: RepoApp) -> String {
        var parts: [String] = []
        if let v = app.version, !v.isEmpty { parts.append(v) }
        if let d = app.localizedDescription?
            .trimmingCharacters(in: .whitespacesAndNewlines), !d.isEmpty {
            parts.append(d.replacingOccurrences(of: "\n", with: " "))
        }
        return parts.joined(separator: " • ")
    }

    private func detailLine(for app: RepoApp) -> String? {
        let text = (app.category ?? app.developerName)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (text?.isEmpty == false) ? text : nil
    }

    private func favoriteRow(_ app: RepoApp, showsDivider: Bool) -> some View {
        let isSelected = selection.contains(app.favoriteKey)
        return HStack(spacing: 12) {
            if isEditing {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundColor(isSelected ? tint : T.ink3)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }

            CachedAppIcon(url: app.iconURL, size: 54, cornerRadius: 13)

            VStack(alignment: .leading, spacing: 3) {
                Text(app.name)
                    .font(T.sans(20, .bold))
                    .foregroundColor(T.ink)
                    .lineLimit(1)
                let sub = subtitle(for: app)
                if !sub.isEmpty {
                    Text(sub)
                        .font(T.sans(15, .medium))
                        .foregroundColor(T.ink3)
                        .lineLimit(1)
                }
                if let line = detailLine(for: app) {
                    Text(line)
                        .font(T.sans(13, .medium))
                        .foregroundColor(T.ink3)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            installButton(app)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(isEditing && isSelected ? rowHighlight : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            if isEditing {
                ForgeInteractionFeedback.playLightHaptic()
                if isSelected { selection.remove(app.favoriteKey) } else { selection.insert(app.favoriteKey) }
            } else {
                selectedApp = app
            }
        }
        .contextMenu {
            if !isEditing {
                Button(role: .destructive) {
                    favoritesRaw = Favorites.toggled(app.favoriteKey, in: favoritesRaw)
                    TopBannerCenter.shared.show(tr("Removed from Favorites", "تمت الإزالة من المفضلة"))
                } label: {
                    Label(tr("Remove from Favorites", "إزالة من المفضلة", "لابردن لە دڵخواز"),
                          systemImage: "heart.slash")
                }
            }
        }
        .overlay(alignment: .bottom) {
            if showsDivider {
                Rectangle()
                    .fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
                    .frame(height: 1)
                    .padding(.horizontal, 16)
            }
        }
    }

    private func installButton(_ app: RepoApp) -> some View {
        let isLoading = repositories.activeInstallID == app.id
        let isDisabled = isEditing || app.downloadURL == nil ||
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
                    InstallLoadingAnimation(color: tint)
                } else {
                    Text(tr("Download", "تنزيل", "داگرتن"))
                        .font(T.sans(isArabic ? 18 : 16, .bold))
                        .foregroundColor(tint)
                }
            }
            .frame(width: 84, height: 34)
            .background(buttonFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(app.downloadURL == nil ? 0.52 : 1)
    }
}

private struct AppearanceContentTopKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}
