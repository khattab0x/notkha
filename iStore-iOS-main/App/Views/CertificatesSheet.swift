import SwiftUI
import UniformTypeIdentifiers

/// Certificates screen: glass [+] / back buttons, a big title and ONE card per
/// imported certificate (the .p12 and its .mobileprovision are shown together).
///
/// [+] opens the Files picker directly, limited to .p12 and .mobileprovision
/// files. Pick both files at once; if a .p12 is among them the app asks for
/// its password and then saves everything as a single card.
///
/// Card: name + ID with a rename pencil, and two tinted capsules (status and
/// remaining days). The outline of the selected card follows the app color.
/// Long-press: Rename / Get Info / Delete.
struct CertificatesSheet: View {
    @EnvironmentObject private var store: CertificateStore
    @EnvironmentObject private var profileStore: ProfileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("app.accentHex") private var accentHex = "F7D54A"

    private enum RenameTarget {
        case certificate(UUID)
        case profile(UUID)
    }

    private struct InfoPayload: Identifiable {
        struct Section {
            let title: String
            let rows: [(label: String, value: String)]
        }
        let id = UUID()
        let title: String
        let sections: [Section]
    }

    // Import flow
    @State private var showPicker = false
    @State private var pendingP12: URL?
    @State private var pendingProfile: URL?
    @State private var showPasswordPrompt = false
    @State private var passwordInput = ""

    // Rename / info
    @State private var renameTarget: RenameTarget?
    @State private var renameText = ""
    @State private var showRename = false
    @State private var info: InfoPayload?

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }
    private var accent: Color { Color(hex: accentHex) }

    private func localized(_ english: String, _ arabic: String) -> String {
        isArabic ? arabic : english
    }

    /// Only these files can be picked: .p12 / .pfx and .mobileprovision.
    private static var pickerTypes: [UTType] {
        var types: [UTType] = [.pkcs12]
        for ext in ["p12", "pfx", "mobileprovision"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        // Extensions are validated again after picking, so a generic item is a
        // safe fallback if Files cannot filter by the profile extension.
        if UTType(filenameExtension: "mobileprovision") == nil { types = [.item] }
        return types
    }

    private var linkedProfileIDs: Set<UUID> {
        Set(store.certificates.compactMap(\.profileID))
    }

    private var standaloneProfiles: [ProfileRecord] {
        profileStore.profiles.filter { !linkedProfileIDs.contains($0.id) }
    }

    private var hasNoCertificates: Bool {
        store.certificates.isEmpty && standaloneProfiles.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    topButtonsRow
                    titleView

                    if !hasNoCertificates {
                        VStack(spacing: 12) {
                            ForEach(store.certificates) { cert in
                                certificateCard(cert)
                            }
                            ForEach(standaloneProfiles) { profile in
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
            // Centered on the whole screen, not under the title.
            .overlay {
                if hasNoCertificates {
                    emptyState
                }
            }
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .alert(
                localized("Rename Certificate", "تعديل اسم الشهادة"),
                isPresented: $showRename
            ) {
                TextField(localized("Name", "الاسم"), text: $renameText)
                Button(localized("Cancel", "إلغاء"), role: .cancel) {}
                Button(localized("Save", "حفظ")) { applyRename() }
            } message: {
                Text(localized("Enter the new name for the certificate:",
                               "أدخل الاسم الجديد للشهادة:"))
            }
        }
        .alert(
            localized("Certificate Password", "كلمة سر الشهادة"),
            isPresented: $showPasswordPrompt
        ) {
            SecureField(localized("Enter password", "أدخل كلمة السر"), text: $passwordInput)
            Button(localized("Cancel", "إلغاء"), role: .cancel) { clearPending() }
            Button(localized("Confirm", "تأكيد")) { finishImport() }
        } message: {
            Text(localized(
                "Please enter the certificate password (leave it empty if there is none):",
                "يرجى إدخال كلمة سر الشهادة (اتركها فارغة إذا لم تكن هناك كلمة سر):"
            ))
        }
        .sheet(isPresented: $showPicker) {
            ForgeDocumentPicker(
                contentTypes: Self.pickerTypes,
                allowsMultipleSelection: true
            ) { urls in
                showPicker = false
                handlePicked(urls)
            } onCancel: {
                showPicker = false
            }
            .ignoresSafeArea()
        }
        .sheet(item: $info) { payload in
            CertificateInfoSheet(title: payload.title,
                                 sections: payload.sections.map { ($0.title, $0.rows) })
        }
        .presentationDetents([.large])
    }

    // MARK: - Top row + title

    /// [+] on one side, back on the other (mirrored in English).
    private var topButtonsRow: some View {
        let glyph: Color = T.isDark ? .white : .black
        let plus = Button {
            showPicker = true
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

        let back = GlassBackButton(action: { dismiss() })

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
        VStack(spacing: 0) {
            Image(systemName: "questionmark.folder.fill")
                .font(.system(size: 40))
                .foregroundColor(Color(uiColor: .systemGray))
                .accessibilityHidden(true)

            Text(localized("No Certificate", "لا توجد شهادة"))
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(T.ink)
                .padding(.top, 20)

            Text(localized("Get started signing by importing your first certificate.",
                           "ابدأ التوقيع عبر استيراد شهادتك الأولى."))
                .font(.system(size: 17))
                .foregroundColor(Color(uiColor: .systemGray))
                .padding(.top, 6)

            Button {
                showPicker = true
            } label: {
                Text(localized("Import", "استيراد"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.blue)
                    .padding(.horizontal, 11)
                    .frame(minWidth: 63, minHeight: 28)
                    .fLiquidGlassPill(in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(GlassTactileButtonStyle())
            .padding(.top, 26)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, T.pad)
    }

    // MARK: - Cards

    private var cardFill: Color {
        T.isDark ? Color(red: 0.082, green: 0.082, blue: 0.09) : Color(white: 0.94)
    }

    private var cardStroke: Color {
        T.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
    }

    private func linkedProfile(for cert: CertificateRecord) -> ProfileRecord? {
        guard let id = cert.profileID else { return nil }
        return profileStore.profiles.first { $0.id == id }
    }

    private func certificateCard(_ cert: CertificateRecord) -> some View {
        let profile = linkedProfile(for: cert)
        // The pair is only as valid as its shortest-lived file.
        let expiry = [cert.notAfter, profile?.notAfter].compactMap { $0 }.min()
        return fileCard(
            title: cert.title,
            subtitle: cert.teamID ?? cert.organization,
            expiry: expiry,
            isSelected: store.selectedID == cert.id,
            onSelect: { select(cert, profile: profile) },
            onRename: { startRename(.certificate(cert.id), current: cert.title) },
            onInfo: { info = infoPayload(cert: cert, profile: profile) },
            onDelete: {
                if let profile { profileStore.delete(profile) }
                store.delete(cert)
            }
        )
    }

    private func profileCard(_ profile: ProfileRecord) -> some View {
        fileCard(
            title: profile.title,
            subtitle: profile.teamID,
            expiry: profile.notAfter,
            isSelected: profileStore.selectedID == profile.id,
            onSelect: { profileStore.selectedID = profile.id },
            onRename: { startRename(.profile(profile.id), current: profile.title) },
            onInfo: { info = infoPayload(cert: nil, profile: profile) },
            onDelete: { profileStore.delete(profile) }
        )
    }

    private func select(_ cert: CertificateRecord, profile: ProfileRecord?) {
        store.selectedID = cert.id
        if let profile { profileStore.selectedID = profile.id }
    }

    private func fileCard(
        title: String,
        subtitle: String?,
        expiry notAfter: Date?,
        isSelected: Bool,
        onSelect: @escaping () -> Void,
        onRename: @escaping () -> Void,
        onInfo: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) -> some View {
        let state = expiryState(notAfter)

        let pencil = Button(action: onRename) {
            Image(systemName: "pencil")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(T.ink3)
                .frame(width: 28, height: 28)
                .background(Circle().fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(localized("Rename", "تعديل الاسم"))

        let texts = VStack(alignment: isArabic ? .trailing : .leading, spacing: 4) {
            Text(title)
                .font(T.sans(22, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(T.sans(20, .semibold))
                    .foregroundColor(T.ink3)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }

        let statusChip = chip(symbol: state.statusSymbol, text: state.statusText, color: state.color)
        let daysChip = chip(symbol: "clock", text: state.daysText, color: state.color)

        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                if isArabic {
                    pencil
                    Spacer(minLength: 8)
                    texts
                } else {
                    texts
                    Spacer(minLength: 8)
                    pencil
                }
            }
            HStack(spacing: 6) {
                if isArabic {
                    daysChip
                    statusChip
                } else {
                    statusChip
                    daysChip
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 15)
        .padding(.top, 14)
        .padding(.bottom, 11)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(cardFill))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(isSelected ? accent : cardStroke, lineWidth: isSelected ? 1.8 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .onTapGesture(perform: onSelect)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 30, style: .continuous))
        .contextMenu {
            Button(action: onRename) {
                Label(localized("Rename", "تعديل الاسم"), systemImage: "pencil")
            }
            Button(action: onInfo) {
                Label(localized("Get Info", "عرض المعلومات"), systemImage: "info.circle")
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label(localized("Delete", "حذف"), systemImage: "trash")
            }
        }
    }

    /// Tinted capsule: colored status icon + short text.
    private func chip(symbol: String, text: String, color: Color) -> some View {
        let icon = Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(color)
        let label = Text(text)
            .font(T.sans(17, .bold))
            .foregroundColor(T.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        return HStack(spacing: 7) {
            if isArabic {
                label
                icon
            } else {
                icon
                label
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background(Capsule().fill(color.opacity(0.16)))
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: - Validity

    private struct ExpiryState {
        let statusText: String
        let statusSymbol: String
        let daysText: String
        let color: Color
    }

    private func expiryState(_ notAfter: Date?) -> ExpiryState {
        let base = P12Inspector.expiry(notAfter, languageCode: languageCode)
        let color = base.tone.color(in: T)

        var daysText = base.text
        if let notAfter, notAfter.timeIntervalSinceNow >= 86_400 {
            let days = Int((notAfter.timeIntervalSinceNow / 86_400).rounded(.up))
            daysText = isArabic ? arabicDays(days) : "\(days) days"
        }

        let statusText: String
        let symbol: String
        if notAfter == nil {
            statusText = localized("Unknown", "غير معروفة")
            symbol = "questionmark.circle"
        } else if base.tone == .bad {
            statusText = localized("Expired", "منتهية")
            symbol = "xmark.circle"
        } else if base.tone == .warn {
            statusText = localized("Expiring Soon", "تنتهي قريباً")
            symbol = "exclamationmark.circle"
        } else {
            statusText = localized("Valid", "صالحة")
            symbol = "checkmark.circle"
        }
        return ExpiryState(statusText: statusText, statusSymbol: symbol, daysText: daysText, color: color)
    }

    private func arabicDays(_ n: Int) -> String {
        switch n {
        case 1: return "يوم واحد"
        case 2: return "يومان"
        case 3...10: return "\(n) أيام"
        default: return "\(n) يومًا"
        }
    }

    // MARK: - Rename

    private func startRename(_ target: RenameTarget, current: String) {
        renameTarget = target
        renameText = current
        showRename = true
    }

    private func applyRename() {
        defer { renameTarget = nil }
        switch renameTarget {
        case .certificate(let id):
            if let record = store.certificates.first(where: { $0.id == id }) {
                store.rename(record, to: renameText)
            }
        case .profile(let id):
            if let record = profileStore.profiles.first(where: { $0.id == id }) {
                profileStore.rename(record, to: renameText)
            }
        case nil:
            break
        }
    }

    // MARK: - Get Info

    private func formatted(_ date: Date?) -> String? {
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: isArabic ? "ar" : "en_US")
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    private func infoPayload(cert: CertificateRecord?, profile: ProfileRecord?) -> InfoPayload {
        var sections: [InfoPayload.Section] = []

        if let cert {
            var rows: [(label: String, value: String)] = []
            rows.append((localized("Name", "الاسم"), cert.title))
            if let value = cert.commonName { rows.append((localized("Common Name", "الاسم الشائع"), value)) }
            if let value = cert.organization { rows.append((localized("Organization", "المؤسسة"), value)) }
            if let value = cert.teamID { rows.append((localized("Team ID", "معرّف الفريق"), value)) }
            if let value = formatted(cert.notAfter) { rows.append((localized("Expires", "تاريخ الانتهاء"), value)) }
            rows.append((localized("File", "الملف"), cert.filename))
            sections.append(.init(title: localized("Certificate (.p12)", "الشهادة (.p12)"), rows: rows))
        }

        if let profile {
            var rows: [(label: String, value: String)] = []
            rows.append((localized("Name", "الاسم"), profile.title))
            if let value = profile.applicationIdentifier { rows.append((localized("App ID", "معرّف التطبيق"), value)) }
            if let value = profile.teamID { rows.append((localized("Team ID", "معرّف الفريق"), value)) }
            if profile.provisionsAllDevices == true {
                rows.append((localized("Devices", "الأجهزة"), localized("All devices", "كل الأجهزة")))
            } else if let count = profile.provisionedDeviceCount {
                rows.append((localized("Devices", "الأجهزة"), "\(count)"))
            }
            if let value = formatted(profile.notAfter) { rows.append((localized("Expires", "تاريخ الانتهاء"), value)) }
            rows.append((localized("File", "الملف"), profile.filename))
            sections.append(.init(title: localized("Provisioning Profile", "ملف الحماية"), rows: rows))
        }

        return InfoPayload(title: cert?.title ?? profile?.title ?? "", sections: sections)
    }

    // MARK: - Import

    /// Sorts the picked files into one .p12 and one .mobileprovision. A .p12
    /// needs its password first; a profile alone is saved right away.
    private func handlePicked(_ urls: [URL]) {
        let p12s = urls.filter { ["p12", "pfx"].contains($0.pathExtension.lowercased()) }
        let profiles = urls.filter { $0.pathExtension.lowercased() == "mobileprovision" }

        guard !p12s.isEmpty || !profiles.isEmpty else {
            TopBannerCenter.shared.show(localized(
                "Please choose a .p12 certificate and a .mobileprovision profile.",
                "يرجى اختيار شهادة .p12 وملف الحماية .mobileprovision."
            ))
            return
        }

        pendingP12 = p12s.first
        pendingProfile = profiles.first

        if pendingP12 != nil {
            passwordInput = ""
            promptForPassword()
        } else {
            finishImport()
        }
    }

    /// The Files sheet must be fully gone before an alert can appear.
    private func promptForPassword() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            showPasswordPrompt = true
        }
    }

    private func clearPending() {
        pendingP12 = nil
        pendingProfile = nil
        passwordInput = ""
    }

    private func finishImport() {
        var certificate: CertificateRecord?
        var profile: ProfileRecord?

        if let url = pendingP12 {
            switch store.importCertificate(from: url, password: passwordInput, rememberPassword: true) {
            case .success(let record):
                certificate = record
            case .failure(let failure):
                TopBannerCenter.shared.show(certificateMessage(failure))
                // Keep the picked files so the password can simply be retyped.
                if failure == .badPassword {
                    passwordInput = ""
                    promptForPassword()
                } else {
                    clearPending()
                }
                return
            }
        }

        if let url = pendingProfile {
            switch profileStore.importProfile(from: url) {
            case .success(let record):
                profile = record
            case .failure(let failure):
                TopBannerCenter.shared.show(profileMessage(failure))
            }
        }

        // One card for the pair.
        if let certificate, let profile {
            store.linkProfile(profile.id, to: certificate)
            store.selectedID = certificate.id
            profileStore.selectedID = profile.id
        }

        clearPending()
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

// MARK: - Get Info sheet

/// Read-only details of a certificate (and its provisioning profile).
private struct CertificateInfoSheet: View {
    let title: String
    let sections: [(String, [(label: String, value: String)])]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }
    private var sheetFill: Color { T.isDark ? Color(white: 0.125) : Color(white: 0.96) }
    private var cardFill: Color { T.isDark ? Color(white: 0.175) : Color(white: 0.90) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                    VStack(spacing: 8) {
                        Text(section.0)
                            .font(T.sans(22, .bold))
                            .foregroundColor(T.ink)
                            .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
                            .padding(.horizontal, 18)
                            .environment(\.layoutDirection, .leftToRight)

                        VStack(spacing: 0) {
                            ForEach(Array(section.1.enumerated()), id: \.offset) { index, row in
                                infoRow(row.label, row.value)
                                if index < section.1.count - 1 {
                                    Rectangle()
                                        .fill(T.rule)
                                        .frame(height: AppStroke.hairline)
                                        .padding(.horizontal, 18)
                                }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(cardFill))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 17)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(sheetFill)
        .presentationDetents([.medium, .large])
        .presentationBackground(sheetFill)
        .presentationCornerRadius(34)
        .presentationDragIndicator(.hidden)
    }

    private var header: some View {
        let glyph: Color = T.isDark ? .white : .black
        let close = Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(glyph)
                .frame(width: 38, height: 38)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())

        let titleText = Text(title)
            .font(T.sans(17, .bold))
            .foregroundColor(T.ink)
            .lineLimit(1)
            .truncationMode(.middle)

        return HStack {
            if isArabic {
                Spacer(minLength: 46)
                titleText
                Spacer(minLength: 8)
                close
            } else {
                close
                Spacer(minLength: 8)
                titleText
                Spacer(minLength: 46)
            }
        }
        .frame(maxWidth: .infinity)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        let labelText = Text(label)
            .font(T.sans(16, .medium))
            .foregroundColor(T.ink3)
        let valueText = Text(value)
            .font(T.sans(16, .semibold))
            .foregroundColor(T.ink)
            .lineLimit(1)
            .truncationMode(.middle)
        return HStack(spacing: 12) {
            if isArabic {
                valueText
                Spacer(minLength: 8)
                labelText
            } else {
                labelText
                Spacer(minLength: 8)
                valueText
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 18)
        .frame(height: 46)
    }
}
