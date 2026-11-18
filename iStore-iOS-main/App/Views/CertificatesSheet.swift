import SwiftUI
import UniformTypeIdentifiers

/// Picker + manager for remembered signing certificates. Shows remaining
/// validity per certificate, imports new .p12 files (validated against a
/// password) and optionally stores the password in the Keychain.
struct CertificatesSheet: View {
    private enum ImportMode {
        case p12
        case provisioningProfile
    }

    @EnvironmentObject private var store: CertificateStore
    @EnvironmentObject private var profileStore: ProfileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var showImporter = false
    @State private var importMode: ImportMode?
    @State private var pendingURL: URL?
    @State private var pendingPassword = ""
    @State private var rememberPassword = true
    @State private var error: String?
    @State private var profileError: String?

    var body: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    VStack(spacing: 0) {
                        if let pendingURL {
                            verifyCard(pendingURL)
                        }

                        importButtons

                        if let message = profileError ?? (pendingURL == nil ? error : nil) {
                            Text(message)
                                .font(T.mono(10))
                                .foregroundColor(T.bad)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, T.pad)
                                .padding(.top, 10)
                        }

                        if store.certificates.isEmpty && profileStore.profiles.isEmpty && pendingURL == nil {
                            emptyState
                        } else {
                            VStack(spacing: 9) {
                                ForEach(store.certificates) { cert in
                                    certificateCard(cert)
                                }
                                ForEach(profileStore.profiles) { profile in
                                    profileCard(profile)
                                }
                            }
                            .padding(.horizontal, T.pad)
                            .padding(.top, 18)
                        }
                    }
                    .padding(.top, 22)
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .background { ForgeBackdrop() }
                .navigationTitle(localized("Signing Files", "ملفات التوقيع"))
                .navigationBarTitleDisplayMode(.inline)
                .sheet(isPresented: $showImporter) {
                    ForgeDocumentPicker { urls in
                        showImporter = false
                        let mode = importMode
                        importMode = nil

                        guard let url = urls.first else { return }

                        switch mode {
                        case .p12:
                            let ext = url.pathExtension.lowercased()
                            guard ext == "p12" || ext == "pfx" else {
                                error = localized("Please choose a .p12 or .pfx certificate.", "يرجى اختيار شهادة بامتداد .p12 أو .pfx.")
                                return
                            }
                            pendingURL = url
                            pendingPassword = ""
                            error = nil
                        case .provisioningProfile:
                            guard url.pathExtension.lowercased() == "mobileprovision" else {
                                profileError = localized("Please choose a .mobileprovision profile.", "يرجى اختيار ملف حماية بامتداد .mobileprovision.")
                                return
                            }
                            switch profileStore.importProfile(from: url) {
                            case .success:
                                profileError = nil
                            case .failure(let failure):
                                profileError = localizedProfileError(failure)
                            }
                        case .none:
                            break
                        }
                    } onCancel: {
                        showImporter = false
                        importMode = nil
                    }
                    .ignoresSafeArea()
                }
            }
        }
        .floatingGlassBackButton(action: { dismiss() })
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func localized(_ english: String, _ arabic: String) -> String {
        AppLanguage.usesArabicScript(languageCode) ? arabic : english
    }

    private var emptyState: some View {
        VStack(spacing: T.gap) {
            Image(systemName: "key.fill")
                .font(.system(size: 20))
                .foregroundColor(T.ink3)
            Text(localized("No saved certificates", "لا توجد شهادات محفوظة"))
                .font(T.sans(15))
                .foregroundColor(T.ink)
            MonoText(text: localized("Import a .p12 once — it stays on this device.", "استورد ملف .p12 مرة واحدة — وسيبقى محفوظاً على هذا الجهاز."), size: 10, color: T.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, T.pad)
        .fGlass(cornerRadius: 16)
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(T.rule, lineWidth: AppStroke.hairline)
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 24)
    }

    // MARK: - Shared styling

    private var cardFill: Color {
        T.isDark ? Color(red: 0.11, green: 0.11, blue: 0.118) : Color(white: 0.94)
    }

    private var cardStroke: Color {
        T.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
    }

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    // MARK: - Import buttons

    private var importButtons: some View {
        VStack(spacing: 9) {
            importRow(localized("Import P12 Certificate", "استيراد شهادة P12")) {
                importMode = .p12
                DispatchQueue.main.async { showImporter = true }
            }
            importRow(localized("Import Provisioning Profile", "استيراد ملف الحماية")) {
                importMode = .provisioningProfile
                DispatchQueue.main.async { showImporter = true }
            }
        }
        .padding(.horizontal, T.pad)
        .padding(.top, pendingURL == nil ? 0 : 12)
    }

    private func importRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(T.sans(20, .bold))
                .foregroundColor(T.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .frame(height: 54)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(cardFill))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(cardStroke, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    // MARK: - Saved certificate / profile cards

    private func certificateCard(_ cert: CertificateRecord) -> some View {
        let expiry = P12Inspector.expiry(cert.notAfter, languageCode: languageCode)
        return fileCard(
            title: cert.filename,
            subtitle: cert.commonName,
            expiryText: expiry.text,
            expiryColor: expiry.tone.color(in: T),
            isSelected: store.selectedID == cert.id,
            onSelect: { store.selectedID = cert.id },
            onDelete: { store.delete(cert) }
        )
    }

    private func profileCard(_ profile: ProfileRecord) -> some View {
        let expiry = P12Inspector.expiry(profile.notAfter, languageCode: languageCode)
        return fileCard(
            title: profile.displayName,
            subtitle: nil,
            expiryText: expiry.text,
            expiryColor: expiry.tone.color(in: T),
            isSelected: profileStore.selectedID == profile.id,
            onSelect: { profileStore.selectedID = profile.id },
            onDelete: { profileStore.delete(profile) }
        )
    }

    private func fileCard(
        title: String,
        subtitle: String?,
        expiryText: String,
        expiryColor: Color,
        isSelected: Bool,
        onSelect: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) -> some View {
        let deleteColor = Color(red: 0.86, green: 0.42, blue: 0.43)
        return VStack(alignment: .leading, spacing: 10) {
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(T.sans(22, .bold))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(T.sans(17, .semibold))
                            .foregroundColor(T.ink3)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 9) {
                tintedButton(title: expiryText, color: expiryColor, action: onSelect)
                tintedButton(title: localized("Delete", "حذف"), color: deleteColor, action: onDelete)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(cardFill))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(isSelected ? T.accent.opacity(0.9) : cardStroke, lineWidth: isSelected ? 1.5 : 1)
        )
    }

    /// Dark tinted button (soft fill + hairline) used for the remaining-days and delete actions.
    private func tintedButton(title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(T.sans(17, .bold))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(color.opacity(0.16)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(color.opacity(0.22), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    // MARK: - Password card

    private func verifyCard(_ url: URL) -> some View {
        let saveButton = solidButton(
            title: localized("Save", "حفظ"),
            color: Color(red: 0.25, green: 0.56, blue: 0.98)
        ) { verify(url) }
        let cancelButton = solidButton(
            title: localized("Cancel", "إلغاء"),
            color: Color(red: 0.83, green: 0.42, blue: 0.44)
        ) {
            pendingURL = nil
            pendingPassword = ""
            error = nil
        }

        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                Text(url.lastPathComponent)
                    .font(T.mono(14, .medium))
                    .foregroundColor(T.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("P12")
                    .font(T.sans(14, .bold))
                    .foregroundColor(Color(red: 0.25, green: 0.56, blue: 0.98))
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Capsule().fill(Color(red: 0.25, green: 0.56, blue: 0.98).opacity(0.14)))
            }

            SecureField(localized("Password", "كلمة المرور"), text: $pendingPassword)
                .textFieldStyle(.plain)
                .font(T.sans(18, .semibold))
                .foregroundColor(T.ink)
                .padding(.horizontal, 18)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(T.isDark ? Color(white: 0.18) : Color(white: 0.88))
                )

            if let error {
                Text(error)
                    .font(T.mono(10))
                    .foregroundColor(T.bad)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Primary action sits on the leading edge in Arabic (right side), like the design.
            HStack(spacing: 9) {
                if isArabic {
                    saveButton
                    cancelButton
                } else {
                    cancelButton
                    saveButton
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(cardFill))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(cardStroke, lineWidth: 1))
        .padding(.horizontal, T.pad)
    }

    private func solidButton(title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(T.sans(20, .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(color))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private func verify(_ url: URL) {
        switch store.importCertificate(from: url, password: pendingPassword,
                                       rememberPassword: rememberPassword) {
        case .success:
            pendingURL = nil
            pendingPassword = ""
            error = nil
        case .failure(let failure):
            error = localizedCertificateError(failure)
        }
    }

    private func localizedCertificateError(_ failure: CertificateStore.ImportError) -> String {
        switch failure {
        case .unreadable:
            return localized("The file could not be read.", "تعذر قراءة الملف.")
        case .badPassword:
            return localized("Wrong password, or not a valid signing certificate.", "كلمة المرور خاطئة أو أن الملف ليس شهادة توقيع صالحة.")
        case .copyFailed:
            return localized("The certificate could not be saved.", "تعذر حفظ الشهادة داخل التطبيق.")
        }
    }

    private func localizedProfileError(_ failure: ProfileStore.ImportError) -> String {
        switch failure {
        case .unreadable:
            return localized("The file could not be read.", "تعذر قراءة الملف.")
        case .notAProfile:
            return localized("Not a valid .mobileprovision file.", "الملف ليس Provisioning Profile صالحاً.")
        case .copyFailed:
            return localized("The profile could not be saved.", "تعذر حفظ ملف الحماية داخل التطبيق.")
        }
    }
}
