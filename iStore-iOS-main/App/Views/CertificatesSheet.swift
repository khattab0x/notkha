import SwiftUI
import UniformTypeIdentifiers

/// Certificates screen: glass [+] / back buttons, a big title and one card per
/// saved certificate or provisioning profile. Each card shows the remaining
/// validity in a tinted capsule. [+] opens the "New certificate" sheet.
struct CertificatesSheet: View {
    @EnvironmentObject private var store: CertificateStore
    @EnvironmentObject private var profileStore: ProfileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var showNewSheet = false

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func localized(_ english: String, _ arabic: String) -> String {
        isArabic ? arabic : english
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    topButtonsRow
                    titleView

                    if store.certificates.isEmpty && profileStore.profiles.isEmpty {
                        emptyState
                    } else {
                        VStack(spacing: 12) {
                            ForEach(store.certificates) { cert in
                                certificateCard(cert)
                            }
                            ForEach(profileStore.profiles) { profile in
                                profileCard(profile)
                            }
                        }
                        .padding(.horizontal, T.pad)
                        .padding(.top, 6)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showNewSheet) {
            NewCertificateSheet()
        }
        .presentationDetents([.large])
    }

    // MARK: - Top row + title

    /// [+] on one side, back on the other (mirrored in English).
    private var topButtonsRow: some View {
        let glyph: Color = T.isDark ? .white : .black
        let plus = Button {
            showNewSheet = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(glyph)
                .frame(width: 44, height: 44)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(localized("Add Certificate", "إضافة شهادة"))

        let back = Button {
            dismiss()
        } label: {
            Image(systemName: isArabic ? "chevron.right" : "chevron.left")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(glyph)
                .frame(width: 44, height: 44)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(localized("Back", "رجوع"))

        return HStack(spacing: 12) {
            if isArabic {
                plus
                Spacer(minLength: 8)
                back
            } else {
                back
                Spacer(minLength: 8)
                plus
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, T.pad)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var titleView: some View {
        Text(localized("Certificates", "الشهادات"))
            .font(T.sans(40, .bold))
            .foregroundColor(T.ink)
            .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
            .padding(.horizontal, T.pad)
            .padding(.top, 14)
            .padding(.bottom, 12)
            .environment(\.layoutDirection, .leftToRight)
    }

    private var emptyState: some View {
        VStack(spacing: T.gap) {
            Image(systemName: "key.fill")
                .font(.system(size: 20))
                .foregroundColor(T.ink3)
            Text(localized("No saved certificates", "لا توجد شهادات محفوظة"))
                .font(T.sans(15))
                .foregroundColor(T.ink)
            MonoText(text: localized("Tap + to import a .p12 once — it stays on this device.", "اضغط + لاستيراد ملف .p12 مرة واحدة — وسيبقى محفوظاً على هذا الجهاز."), size: 10, color: T.ink3)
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

    // MARK: - Cards

    private var cardFill: Color {
        T.isDark ? Color(red: 0.082, green: 0.082, blue: 0.09) : Color(white: 0.94)
    }

    private var cardStroke: Color {
        T.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
    }

    private let selectionBlue = Color(red: 0.25, green: 0.56, blue: 0.98)

    private func certificateCard(_ cert: CertificateRecord) -> some View {
        fileCard(
            title: cert.filename,
            subtitle: cert.commonName,
            expiry: expiryInfo(cert.notAfter),
            isSelected: store.selectedID == cert.id,
            onSelect: { store.selectedID = cert.id },
            onDelete: { store.delete(cert) }
        )
    }

    private func profileCard(_ profile: ProfileRecord) -> some View {
        fileCard(
            title: profile.displayName,
            subtitle: nil,
            expiry: expiryInfo(profile.notAfter),
            isSelected: profileStore.selectedID == profile.id,
            onSelect: { profileStore.selectedID = profile.id },
            onDelete: { profileStore.delete(profile) }
        )
    }

    private func fileCard(
        title: String,
        subtitle: String?,
        expiry: (text: String, color: Color, symbol: String),
        isSelected: Bool,
        onSelect: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(T.sans(22, .bold))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(T.sans(18, .semibold))
                            .foregroundColor(T.ink3)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            expiryCapsule(expiry, action: onSelect)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(cardFill))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(isSelected ? selectionBlue : cardStroke, lineWidth: isSelected ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contextMenu {
            Button(role: .destructive, action: onDelete) {
                Label(localized("Delete", "حذف"), systemImage: "trash")
            }
        }
    }

    /// Full-width tinted capsule with a clock and the remaining validity.
    private func expiryCapsule(
        _ expiry: (text: String, color: Color, symbol: String),
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: expiry.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(expiry.color)
                Text(expiry.text)
                    .font(T.sans(18, .bold))
                    .foregroundColor(T.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(expiry.color.opacity(0.16)))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private func expiryInfo(_ notAfter: Date?) -> (text: String, color: Color, symbol: String) {
        let base = P12Inspector.expiry(notAfter, languageCode: languageCode)
        var text = base.text
        if let notAfter, notAfter.timeIntervalSinceNow >= 86_400 {
            let days = Int((notAfter.timeIntervalSinceNow / 86_400).rounded(.up))
            text = isArabic ? arabicDays(days) : "\(days) days"
        }
        let symbol = base.tone == .bad ? "exclamationmark.circle" : "clock"
        return (text, base.tone.color(in: T), symbol)
    }

    private func arabicDays(_ n: Int) -> String {
        switch n {
        case 1: return "يوم واحد"
        case 2: return "يومان"
        case 3...10: return "\(n) أيام"
        default: return "\(n) يومًا"
        }
    }
}

// MARK: - New certificate sheet

/// "New certificate": Save / title / close header, the two file rows
/// (.p12 and .mobileprovision) and the password field.
private struct NewCertificateSheet: View {
    private enum Pick: Identifiable {
        case p12, profile
        var id: Int { self == .p12 ? 0 : 1 }
    }

    @EnvironmentObject private var store: CertificateStore
    @EnvironmentObject private var profileStore: ProfileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var p12URL: URL?
    @State private var profileURL: URL?
    @State private var password = ""
    @State private var error: String?
    @State private var pick: Pick?

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }
    private var canSave: Bool { p12URL != nil || profileURL != nil }

    private func localized(_ english: String, _ arabic: String) -> String {
        isArabic ? arabic : english
    }

    private var sheetFill: Color { T.isDark ? Color(white: 0.125) : Color(white: 0.96) }
    private var fieldFill: Color { T.isDark ? Color(white: 0.175) : Color(white: 0.90) }
    private let linkBlue = Color(red: 0.0, green: 0.57, blue: 1.0)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header

                sectionTitle(localized("Files", "الملفات"))
                VStack(spacing: 0) {
                    fileRow(
                        title: p12URL?.lastPathComponent ?? localized("Import p12 file", "استيراد ملف p12"),
                        picked: p12URL != nil
                    ) { pick = .p12 }
                    Divider()
                        .overlay(T.rule2)
                        .padding(.horizontal, 18)
                    fileRow(
                        title: profileURL?.lastPathComponent ?? localized("Import mp file", "استيراد ملف mp"),
                        picked: profileURL != nil
                    ) { pick = .profile }
                }
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(fieldFill))

                sectionTitle(localized("Password", "كلمة المرور"))
                SecureField("", text: $password, prompt: Text(localized("Enter password", "أدخل كلمة المرور")))
                    .textFieldStyle(.plain)
                    .font(T.sans(19, .semibold))
                    .foregroundColor(T.ink)
                    .multilineTextAlignment(isArabic ? .trailing : .leading)
                    .padding(.horizontal, 18)
                    .frame(height: 56)
                    .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(fieldFill))

                Text(localized(
                    "Enter the password linked to your certificate. Leave it empty if there is none.",
                    "أدخل كلمة المرور المرتبطة بالشهادة الخاصة بك. اتركه فارغاً إذا لم تكن هناك كلمة مرور."
                ))
                .font(T.sans(14, .medium))
                .foregroundColor(T.ink3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)

                if let error {
                    Text(error)
                        .font(T.sans(14, .semibold))
                        .foregroundColor(T.bad)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(sheetFill)
        .presentationDetents([.medium, .large])
        .presentationBackground(sheetFill)
        .presentationCornerRadius(34)
        .presentationDragIndicator(.hidden)
        .sheet(item: $pick) { mode in
            ForgeDocumentPicker { urls in
                pick = nil
                guard let url = urls.first else { return }
                handle(url, mode: mode)
            } onCancel: {
                pick = nil
            }
            .ignoresSafeArea()
        }
    }

    // MARK: Header

    private var header: some View {
        let glyph: Color = T.isDark ? .white : .black
        let saveButton = Button {
            self.save()
        } label: {
            Text(localized("Save", "حفظ"))
                .font(T.sans(19, .bold))
                .foregroundColor(glyph.opacity(canSave ? 1 : 0.35))
                .padding(.horizontal, 26)
                .frame(minWidth: 84)
                .frame(height: 44)
                .fLiquidGlassPill(in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(!canSave)

        let close = Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(glyph)
                .frame(width: 44, height: 44)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(localized("Close", "إغلاق"))

        let title = Text(localized("New Certificate", "شهادة جديدة"))
            .font(T.sans(19, .bold))
            .foregroundColor(T.ink)
            .lineLimit(1)

        return HStack {
            if isArabic {
                saveButton
                Spacer(minLength: 8)
                title
                Spacer(minLength: 8)
                close
            } else {
                close
                Spacer(minLength: 8)
                title
                Spacer(minLength: 8)
                saveButton
            }
        }
        .frame(maxWidth: .infinity)
        .environment(\.layoutDirection, .leftToRight)
        .padding(.bottom, 8)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(T.sans(24, .bold))
            .foregroundColor(T.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.top, 8)
    }

    private func fileRow(title: String, picked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if picked {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(T.good)
                }
                Text(title)
                    .font(T.sans(20, .semibold))
                    .foregroundColor(picked ? T.ink : linkBlue)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 18)
            .frame(height: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func handle(_ url: URL, mode: Pick) {
        let ext = url.pathExtension.lowercased()
        switch mode {
        case .p12:
            guard ext == "p12" || ext == "pfx" else {
                error = localized("Please choose a .p12 or .pfx certificate.", "يرجى اختيار شهادة بامتداد .p12 أو .pfx.")
                return
            }
            p12URL = url
            error = nil
        case .profile:
            guard ext == "mobileprovision" else {
                error = localized("Please choose a .mobileprovision profile.", "يرجى اختيار ملف حماية بامتداد .mobileprovision.")
                return
            }
            profileURL = url
            error = nil
        }
    }

    private func save() {
        error = nil
        if let url = p12URL {
            switch store.importCertificate(from: url, password: password, rememberPassword: true) {
            case .success:
                p12URL = nil   // already saved; a retry must not import it twice
            case .failure(let failure):
                error = certificateMessage(failure)
                return
            }
        }
        if let url = profileURL {
            switch profileStore.importProfile(from: url) {
            case .success:
                break
            case .failure(let failure):
                error = profileMessage(failure)
                return
            }
        }
        dismiss()
    }

    private func certificateMessage(_ failure: CertificateStore.ImportError) -> String {
        switch failure {
        case .unreadable:
            return localized("The file could not be read.", "تعذر قراءة الملف.")
        case .badPassword:
            return localized("Wrong password, or not a valid signing certificate.", "كلمة المرور خاطئة أو أن الملف ليس شهادة توقيع صالحة.")
        case .copyFailed:
            return localized("The certificate could not be saved.", "تعذر حفظ الشهادة داخل التطبيق.")
        }
    }

    private func profileMessage(_ failure: ProfileStore.ImportError) -> String {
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
