import SwiftUI

/// Shows a short introduction once, on first launch.
struct WelcomeGate: ViewModifier {
    @AppStorage("app.welcome.seen") private var seen = false
    @AppStorage("app.language") private var languageCode = AppLanguage.arabic.rawValue

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: Binding(get: { !seen }, set: { seen = !$0 })) {
            WelcomeView(languageCode: languageCode) { seen = true }
                .environment(\.layoutDirection,
                             (AppLanguage(rawValue: languageCode) ?? .arabic).layoutDirection)
        }
    }
}

private struct WelcomeView: View {
    let languageCode: String
    let onStart: () -> Void

    private func text(_ en: String, _ ar: String, _ ku: String) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text(text("Welcome to iStore", "أهلاً بك في iStore", "بەخێربێیت بۆ iStore"))
                        .font(.largeTitle.bold())
                    row("signature",
                        text("Add your certificate", "أضف شهادتك", "بڕوانامەکەت زیاد بکە"),
                        text("Import your .p12 and .mobileprovision files.",
                             "استورد ملف ‎.p12 وملف ‎.mobileprovision.",
                             "فایلی ‎.p12 و ‎.mobileprovision هاوردە بکە."))
                    row("square.grid.2x2.fill",
                        text("Choose an app", "اختر تطبيقاً", "بەرنامەیەک هەڵبژێرە"),
                        text("Browse your sources or import an IPA.",
                             "تصفح مصادرك أو استورد ملف IPA.",
                             "سەرچاوەکانت ببینە یان IPA هاوردە بکە."))
                    row("arrow.down.app.fill",
                        text("Sign and install", "وقّع وثبّت", "واژۆ بکە و دایبمەزرێنە"),
                        text("Sign the app, then confirm the installation.",
                             "وقّع التطبيق ثم أكّد التثبيت.",
                             "بەرنامەکە واژۆ بکە و دامەزراندن پشتڕاست بکەرەوە."))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(28)
                .padding(.top, 32)
            }
            Button(action: onStart) {
                Text(text("Get started", "ابدأ", "دەستپێبکە"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding(28)
        }
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
