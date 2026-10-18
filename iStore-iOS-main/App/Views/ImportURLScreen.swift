import SwiftUI

/// "Import from URL" screen pushed from the Sign tab.
struct ImportURLScreen: View {
    @Binding var urlText: String
    let onImport: () -> Void

    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var isValid: Bool {
        let raw = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(), url.host != nil else { return false }
        return scheme == "http" || scheme == "https"
    }

    var body: some View {
        ForgeScreen(title: tr("Import from URL", "استيراد من رابط", "هاوردە لە بەستەر")) {
            VStack(spacing: 16) {
                Text(tr("App URL", "رابط تطبيق", "بەستەری بەرنامە"))
                    .font(T.sans(18, .bold))
                    .foregroundColor(T.ink)
                    .padding(.top, 10)

                TextField("https://...", text: $urlText)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(T.sans(17, .medium))
                    .foregroundColor(T.ink)
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                    .glassSurface(.card, cornerRadius: 22)

                Button {
                    guard isValid else { return }
                    onImport()
                    dismiss()
                } label: {
                    Text(tr("Import", "استيراد", "هاوردەکردن"))
                        .font(T.sans(17, .semibold))
                        .foregroundColor(.white.opacity(isValid ? 1 : 0.4))
                        .frame(width: 170, height: 48)
                        .background(Capsule().fill(T.accent.opacity(isValid ? 1 : 0.25)))
                }
                .buttonStyle(.plain)
                .disabled(!isValid)
            }
            .padding(.horizontal, T.pad)
        }
    }
}
