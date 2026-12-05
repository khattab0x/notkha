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

    @AppStorage("app.accentHex") private var accentHex = "3B8BF5"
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
                                    .frame(width: 22, height: 22)
                            }
                        }
                        rowDivider
                        NavigationLink {
                            LanguageSettingsView().toolbar(.hidden, for: .navigationBar)
                        } label: {
                            menuRow(symbol: "globe", title: tr("Translation", "الترجمة", "وەرگێڕان"))
                        }
                        rowDivider
                        socialRow(symbol: "play.rectangle.fill", title: tr("YouTube", "يوتيوب", "یوتیوب"), url: ksignYouTubeURL)
                        rowDivider
                        Button {
                            openKsignLink(ksignInstagramURL)
                        } label: {
                            menuRow(title: tr("Instagram", "انستغرام", "ئینستاگرام")) {
                                InstagramOutlineGlyph(color: rowBlue)
                                    .frame(width: 22, height: 22)
                            }
                        }
                        rowDivider
                        Button {
                            openKsignLink(ksignTikTokURL)
                        } label: {
                            menuRow(title: tr("TikTok", "تيك توك", "تیکتۆک")) {
                                TikTokNoteGlyph(color: rowBlue)
                                    .frame(width: 22, height: 22)
                            }
                        }
                        rowDivider
                        Button {
                            openKsignLink(ksignTelegramURL)
                        } label: {
                            menuRow(title: tr("Telegram", "تيليجرام", "تێلێگرام")) {
                                TelegramCircleGlyph(color: rowBlue)
                                    .frame(width: 22, height: 22)
                            }
                        }
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface(radius: 28)
                    .padding(.horizontal, 20)

                    // Reset
                    NavigationLink {
                        ResetSettingsView().toolbar(.hidden, for: .navigationBar)
                    } label: {
                        menuRow(symbol: "trash", title: tr("Reset", "إعادة تعيين", "ڕێکخستنەوە"))
                    }
                    .buttonStyle(FlatRowButtonStyle())
                    .flatRowSurface(radius: 28)
                    .padding(.horizontal, 20)
                    .padding(.top, 34)
                    footnote(tr(
                        "Resets app sources, certificates, signed apps and favorites.",
                        "إعادة تعيين مصادر التطبيقات، والشهادات، والتطبيقات الموقّعة، والمفضلة."
                    ))

                    ksignSocialFooter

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

    // MARK: Ksign social footer

    private let ksignInstagramURL = "https://www.instagram.com/k304?bqrl=Z2tidGxmbnVpdDFm&utm_source=qr"
    private let ksignTelegramURL = "https://t.me/ksign3"
    private let ksignYouTubeURL = "https://youtube.com/@lxe1k?si=BgoVbkumJVh9R_lh"
    private let ksignTikTokURL = "https://www.tiktok.com/@notkhattab"

    private func socialRow(symbol: String, title: String, url: String, weight: Font.Weight = .medium) -> some View {
        Button {
            openKsignLink(url)
        } label: {
            menuRow(symbol: symbol, title: title, weight: weight)
        }
    }

    private var ksignSocialFooter: some View {
        VStack(spacing: 11) {
            Text(verbatim: "Ksign")
                .font(T.sans(20, .bold))
                .foregroundColor(T.ink)

            HStack(spacing: 21) {
                Button {
                    openKsignLink(ksignTelegramURL)
                } label: {
                    ZStack {
                        Circle().fill(T.ink)
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(Color(uiColor: .systemBackground))
                            .offset(x: -0.5, y: 0.5)
                    }
                    .frame(width: 21, height: 21)
                    .contentShape(Circle())
                }
                .buttonStyle(GlassTactileButtonStyle())
                .accessibilityLabel("Telegram")

                Button {
                    openKsignLink(ksignInstagramURL)
                } label: {
                    KsignInstagramGlyph(color: T.ink, cutout: Color(uiColor: .systemBackground))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(GlassTactileButtonStyle())
                .accessibilityLabel("Instagram")
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
        .padding(.bottom, 8)
    }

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
                .font(T.sans(22, .bold))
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
            .font(T.sans(15, .medium))
            .foregroundColor(T.ink3)
            .multilineTextAlignment(isArabic ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 40)
            .padding(.top, 6)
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
                .font(T.sans(18, .semibold))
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
        .frame(height: 54)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Outlined Instagram glyph (rounded square + lens + dot) for the Settings list.
private struct InstagramOutlineGlyph: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width, geo.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.3, style: .continuous)
                    .stroke(color, lineWidth: w * 0.1)
                Circle()
                    .stroke(color, lineWidth: w * 0.1)
                    .frame(width: w * 0.46, height: w * 0.46)
                Circle()
                    .fill(color)
                    .frame(width: w * 0.11, height: w * 0.11)
                    .offset(x: w * 0.26, y: -w * 0.26)
            }
            .frame(width: w, height: w)
        }
    }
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

/// TikTok note drawn as a thick stroke (ring + stem + flag).
private struct TikTokNoteShape: Shape {
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width / 118, rect.height / 150)
        let ox = rect.midX - 59 * k
        let oy = rect.midY - 75 * k
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * k, y: oy + y * k) }
        var p = Path()
        p.move(to: pt(77, 0))
        p.addLine(to: pt(77, 106))
        p.addEllipse(in: CGRect(x: ox + 11 * k, y: oy + 73 * k, width: 66 * k, height: 66 * k))
        p.move(to: pt(77, 8))
        p.addCurve(to: pt(118, 46), control1: pt(79, 30), control2: pt(98, 46))
        return p
    }
}

private struct TikTokNoteGlyph: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let k = min(geo.size.width / 118, geo.size.height / 150)
            TikTokNoteShape()
                .stroke(color, style: StrokeStyle(lineWidth: 22 * k, lineCap: .butt, lineJoin: .miter))
        }
    }
}

/// Filled circle with the Telegram paper plane cut out of it.
private struct TelegramPlaneShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: c.x + x * r, y: c.y + y * r) }
        var p = Path()
        p.move(to: pt(-0.59, 0.05))
        p.addLine(to: pt(0.48, -0.39))
        p.addLine(to: pt(0.14, 0.49))
        p.addLine(to: pt(-0.16, 0.24))
        p.closeSubpath()
        return p
    }
}

private struct TelegramCircleGlyph: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(color)
                TelegramPlaneShape()
                    .fill(Color.black)
                    .blendMode(.destinationOut)
                TelegramPlaneShape()
                    .stroke(Color.black, style: StrokeStyle(lineWidth: d * 0.04, lineJoin: .round))
                    .blendMode(.destinationOut)
            }
            .frame(width: d, height: d)
            .compositingGroup()
        }
    }
}

/// Instagram-style camera glyph drawn with shapes (no image asset needed).
private struct KsignInstagramGlyph: View {
    let color: Color
    let cutout: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.28, style: .continuous)
                    .fill(color)
                RoundedRectangle(cornerRadius: w * 0.2, style: .continuous)
                    .fill(cutout)
                    .padding(w * 0.075)
                Circle()
                    .stroke(color, lineWidth: w * 0.085)
                    .frame(width: w * 0.46, height: w * 0.46)
                RoundedRectangle(cornerRadius: w * 0.04, style: .continuous)
                    .fill(color)
                    .frame(width: w * 0.14, height: w * 0.14)
                    .offset(x: w * 0.29, y: -w * 0.29)
            }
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
    @AppStorage("app.accentHex") private var accentHex = "3B8BF5"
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

    var body: some View {
        ForgeScreen(title: tr("Appearance", "المظهر", "ڕووکار")) {
            VStack(spacing: 0) {
                sectionTitle(tr("Sources", "المصادر", "سەرچاوەکان"), topPadding: 0)

                sourcesCard
                    .flatRowSurface(radius: 28)
                    .padding(.horizontal, T.pad)

                sectionTitle(tr("App Color", "لون التطبيق", "ڕەنگی بەرنامە"), topPadding: 26)

                colorCard
                    .flatRowSurface(radius: 28)
                    .padding(.horizontal, T.pad)
            }
        }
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
                .flatRowSurface(radius: 28)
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
                .flatRowSurface(radius: 28)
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
        VStack(spacing: 0) {
            HStack {
                if !isRootTab {
                    GlassBackButton(action: { dismiss() })
                }
                Spacer(minLength: 0)
                if hasItems {
                    if isEditing { editControls } else { moreMenu }
                }
            }
            .padding(.horizontal, T.pad)
            .padding(.top, 12)
            .frame(minHeight: 56)

            Text(tr("Favorites", "المفضلة", "دڵخوازەکان"))
                .font(T.sans(40, .bold))
                .foregroundColor(T.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, T.pad)
                .padding(.top, 24)
                .padding(.bottom, 16)
        }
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
