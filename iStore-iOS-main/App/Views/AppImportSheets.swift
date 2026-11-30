import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

struct URLImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T

    @Binding var urlText: String
    let isLoading: Bool
    let importAction: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("IPA URL")
                        .font(T.sans(14, .semibold))
                        .foregroundColor(T.ink)
                    TextField("https://…", text: $urlText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.done)
                        .padding(.horizontal, 14)
                        .frame(height: 50)
                        .glassSurface(.button, cornerRadius: 15)
                        .overlay {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(T.rule, lineWidth: AppStroke.hairline)
                        }
                }

                Button(action: importAction) {
                    HStack(spacing: 8) {
                        if isLoading {
                            ProgressView().tint(T.ink)
                        } else {
                            Image(systemName: "arrow.down.circle.fill")
                        }
                        Text(isLoading ? "Downloading…" : "Import")
                            .font(T.sans(15, .semibold))
                    }
                    .foregroundColor(T.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .glassSurface(.button, cornerRadius: 16)
                }
                .buttonStyle(GlassTactileButtonStyle())
                .disabled(isLoading || urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Spacer()
            }
            .padding(20)
            .background { ForgeBackdrop() }
            .navigationTitle("Import URL")
            .navigationBarTitleDisplayMode(.inline)
        }
        .floatingGlassBackButton(action: { dismiss() })
        .presentationDetents([.height(260)])
        .presentationDragIndicator(.visible)
        .onChange(of: isLoading) { nowLoading in
            if !nowLoading {
                dismiss()
            }
        }
    }
}

// MARK: - App editor (Customize / Signing / Advanced)

private enum EditorRoute: Hashable {
    case name, bundleID, version, modify
}

private extension View {
    /// Large rounded glass card used by every section of the editor.
    func editorCard(_ radius: CGFloat = 32) -> some View {
        self.glassSurface(.card, cornerRadius: radius)
    }
}

/// Round back button on the leading edge, centred title, optional pill on the
/// trailing edge (Reset on the main page, Save on the field pages).
private struct EditorTopBar<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    let trailing: Trailing

    @Environment(\.forgeTheme) private var T

    init(title: String, onBack: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.onBack = onBack
        self.trailing = trailing()
    }

    var body: some View {
        ZStack {
            Text(title)
                .font(T.sans(18, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
                .padding(.horizontal, 120)
            HStack(spacing: 0) {
                GlassBackButton(action: onBack)
                Spacer(minLength: 0)
                trailing
            }
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }
}

/// Glass capsule button for the top bar.
private struct EditorPill: View {
    let title: String
    var enabled: Bool = true
    let action: () -> Void

    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(T.sans(AppLanguage.usesArabicScript(languageCode) ? 20 : 17, .semibold))
                .foregroundColor(T.isDark ? .white : .black)
                .lineLimit(1)
                .padding(.horizontal, 22)
                .frame(height: 44)
                .fLiquidGlassPill(in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
    }
}

/// Round glass icon button for the top bar (e.g. the "+" on the Modifications page).
private struct EditorCircleButton: View {
    let systemName: String
    let label: String
    let action: () -> Void

    @Environment(\.forgeTheme) private var T

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 44, height: 44)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(label)
    }
}

/// Single-field page: title, Save pill (enabled only after a change) and one
/// capsule text field.
private struct EditorTextPage: View {
    let title: String
    let original: String
    let placeholder: String
    let saveTitle: String
    var keyboard: UIKeyboardType = .default
    let onSave: (String) -> Void
    let onBack: () -> Void

    @State private var draft: String
    @Environment(\.forgeTheme) private var T

    init(title: String,
         original: String,
         placeholder: String,
         saveTitle: String,
         keyboard: UIKeyboardType = .default,
         onSave: @escaping (String) -> Void,
         onBack: @escaping () -> Void) {
        self.title = title
        self.original = original
        self.placeholder = placeholder
        self.saveTitle = saveTitle
        self.keyboard = keyboard
        self.onSave = onSave
        self.onBack = onBack
        _draft = State(initialValue: original)
    }

    private var trimmed: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !trimmed.isEmpty && trimmed != original
    }

    var body: some View {
        VStack(spacing: 0) {
            EditorTopBar(title: title, onBack: onBack) {
                EditorPill(title: saveTitle, enabled: canSave) {
                    onSave(trimmed)
                    onBack()
                }
            }

            TextField(placeholder, text: $draft)
                .textFieldStyle(.plain)
                .font(T.sans(22, .medium))
                .foregroundColor(T.ink)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .padding(.horizontal, 20)
                .frame(height: 48)
                .glassSurface(.card, cornerRadius: 24)
                .padding(.horizontal, T.pad)

            Spacer(minLength: 0)
        }
        .background { ForgeBackdrop() }
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct AppEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @Binding var appName: String
    @Binding var bundleID: String
    @Binding var version: String
    @Binding var password: String
    let hasSavedPassword: Bool
    let certificate: CertificateRecord?
    let isSigning: Bool
    let canSign: Bool
    let dylibURLs: [URL]
    let iconURL: URL?
    let shareURL: URL?
    @Binding var removeExtensions: Bool
    @Binding var enableDocuments: Bool
    @Binding var injectionPath: String
    @Binding var injectionFolder: String
    let onChooseIcon: (URL) -> Void
    let onChoosePhoto: (PhotosPickerItem?) -> Void
    let onChooseDylibs: ([URL]) -> Void
    let onRemoveDylib: (URL) -> Void
    let onReset: () -> Void
    let onStartSigning: () -> Void

    @State private var path: [EditorRoute] = []
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showIconOptions = false
    @State private var showPhotoPicker = false
    @State private var showIconDocumentPicker = false
    @State private var showDylibFileImporter = false
    @State private var showDylibError = false
    @State private var showShareSheet = false
    @State private var showShareError = false
    @State private var showCertificates = false

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String) -> String {
        isArabic ? ar : en
    }

    private func popPage() {
        if !path.isEmpty { path.removeLast() }
    }

    // MARK: Body

    var body: some View {
        NavigationStack(path: $path) {
            mainPage
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: EditorRoute.self) { route in
                    destination(for: route)
                }
        }
        .sheet(isPresented: $showIconDocumentPicker) {
            ForgeDocumentPicker(contentTypes: [.image], onPick: { urls in
                showIconDocumentPicker = false
                guard let url = urls.first else { return }
                onChooseIcon(url)
            }, onCancel: {
                showIconDocumentPicker = false
            })
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showDylibFileImporter) {
            // Same picker as the icon, P12 and IPA: it asks Files for any item,
            // so .dylib files are not greyed out, then checks the extension here.
            ForgeDocumentPicker(contentTypes: [.item], allowsMultipleSelection: true, initialDirectory: appDocumentsURL, onPick: { urls in
                showDylibFileImporter = false
                let dylibs = urls.filter { $0.pathExtension.lowercased() == "dylib" }
                if !dylibs.isEmpty {
                    onChooseDylibs(dylibs)
                } else if !urls.isEmpty {
                    showDylibError = true
                }
            }, onCancel: {
                showDylibFileImporter = false
            })
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showShareSheet) {
            if let shareURL {
                ShareSheet(items: [shareURL])
            }
        }
        .sheet(isPresented: $showCertificates) {
            CertificatesSheet()
                .liquidGlassSheet()
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhoto, matching: .images)
        .confirmationDialog(tr("Change Icon", "تغيير الأيقونة"),
                            isPresented: $showIconOptions,
                            titleVisibility: .visible) {
            Button(tr("Photos", "الصور")) { showPhotoPicker = true }
            Button(tr("Files", "الملفات")) { showIconDocumentPicker = true }
            Button(tr("Cancel", "إلغاء"), role: .cancel) { }
        }
        .alert(tr("Invalid file", "ملف غير صالح"), isPresented: $showDylibError) {
            Button(tr("OK", "حسناً"), role: .cancel) { }
        } message: {
            Text(tr("Choose a file that ends with .dylib", "اختر ملفاً ينتهي بـ .dylib"))
        }
        .alert(tr("IPA unavailable", "ملف IPA غير متوفر"), isPresented: $showShareError) {
            Button(tr("OK", "حسناً"), role: .cancel) { }
        } message: {
            Text(tr("Sign or import an IPA before sharing it.", "وقّع ملف IPA أو استورده قبل مشاركته."))
        }
        .onChange(of: selectedPhoto) { item in
            onChoosePhoto(item)
        }
    }

    @ViewBuilder
    private func destination(for route: EditorRoute) -> some View {
        switch route {
        case .name:
            EditorTextPage(title: tr("Name", "الاسم"),
                           original: appName,
                           placeholder: tr("Application name", "اسم التطبيق"),
                           saveTitle: tr("Save", "حفظ"),
                           onSave: { appName = $0 },
                           onBack: popPage)
        case .bundleID:
            EditorTextPage(title: tr("Identifier", "المعرف"),
                           original: bundleID,
                           placeholder: "com.example.app",
                           saveTitle: tr("Save", "حفظ"),
                           keyboard: .URL,
                           onSave: { bundleID = $0 },
                           onBack: popPage)
        case .version:
            EditorTextPage(title: tr("Version", "الإصدار"),
                           original: version,
                           placeholder: "1.0",
                           saveTitle: tr("Save", "حفظ"),
                           keyboard: .numbersAndPunctuation,
                           onSave: { version = $0 },
                           onBack: popPage)
        case .modify:
            modifyPage
        }
    }

    // MARK: Main page

    private var mainPage: some View {
        ScrollView {
            VStack(spacing: 0) {
                sectionTitle(tr("Customize", "التخصيص"))
                customizeCard

                sectionTitle(tr("Signing", "جاري التوقيع"))
                signingCard
                passwordCard

                sectionTitle(tr("Advanced", "متقدم"))
                advancedCard
            }
            .padding(.horizontal, T.pad)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            EditorTopBar(title: appName.isEmpty ? tr("Application", "التطبيق") : appName,
                         onBack: { dismiss() }) {
                EditorPill(title: tr("Reset", "إعادة تعيين"), action: onReset)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            startButton
        }
        .background { ForgeBackdrop() }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(T.sans(30, .bold))
            .foregroundColor(T.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 19)
            .padding(.top, 26)
            .padding(.bottom, 12)
    }

    private var divider: some View {
        Rectangle().fill(T.rule).frame(height: 1)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(T.ink3)
    }

    // MARK: Customize card

    private var customizeCard: some View {
        VStack(spacing: 0) {
            iconRow
            divider
            navRow(tr("Name", "الاسم"), value: appName, route: .name)
            divider
            navRow(tr("Identifier", "المعرف"), value: bundleID, route: .bundleID)
            divider
            navRow(tr("Version", "الإصدار"), value: version, route: .version)
        }
        .padding(.horizontal, 18)
        .editorCard()
    }

    private var iconRow: some View {
        HStack(spacing: 0) {
            Button {
                showIconOptions = true
            } label: {
                iconImage
            }
            .buttonStyle(GlassTactileButtonStyle())
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
    }

    private var iconImage: some View {
        Group {
            if let iconURL, let image = UIImage(contentsOfFile: iconURL.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundColor(T.accent2)
            }
        }
        .frame(width: 50, height: 50)
        .background(Color.black.opacity(T.isDark ? 0.5 : 0.04))
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(T.rule, lineWidth: AppStroke.hairline)
        }
    }

    private func navRow(_ label: String, value: String? = nil, route: EditorRoute) -> some View {
        Button {
            path.append(route)
        } label: {
            HStack(spacing: 10) {
                Text(label)
                    .font(T.sans(isArabic ? 21 : 18, .medium))
                    .foregroundColor(T.ink)
                    .layoutPriority(1)
                Spacer(minLength: 12)
                if let value {
                    Text(value.isEmpty ? "—" : value)
                        .font(T.sans(isArabic ? 21 : 18, .medium))
                        .foregroundColor(T.ink3)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                chevron
            }
            .frame(height: 49)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    // MARK: Signing card

    private var certificateTitle: String {
        guard let certificate else { return tr("Choose a certificate", "اختر شهادة") }
        return certificate.displayName
    }

    private var certificateSubtitle: String {
        guard let certificate else { return "" }
        if let team = certificate.teamID, !team.isEmpty { return team }
        return certificate.organization ?? ""
    }

    private var signingCard: some View {
        Button {
            showCertificates = true
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(certificateTitle)
                        .font(T.sans(20, .bold))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if !certificateSubtitle.isEmpty {
                        Text(certificateSubtitle)
                            .font(T.sans(19, .medium))
                            .foregroundColor(T.ink3)
                            .lineLimit(1)
                    }
                    if let expiry = certificate?.notAfter {
                        expiryPill(expiry)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                chevron
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .editorCard()
    }

    private func expiryPill(_ expiry: Date) -> some View {
        let expired = expiry < Date()
        let days = Calendar.current.dateComponents([.day], from: Date(), to: expiry).day ?? 0
        let tint: Color = expired ? T.bad : (days < 30 ? T.warn : T.good)
        return HStack(spacing: 8) {
            Image(systemName: expired ? "exclamationmark.circle" : "clock")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(tint)
            Text(daysText(days: days, expired: expired))
                .font(T.sans(isArabic ? 17 : 15, .bold))
                .foregroundColor(T.ink)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.22))
        )
    }

    private func daysText(days: Int, expired: Bool) -> String {
        if expired { return tr("Expired", "منتهية") }
        if days == 0 { return tr("Expires today", "تنتهي اليوم") }
        if !isArabic { return days == 1 ? "1 day" : "\(days) days" }
        switch days {
        case 1: return "يوم واحد"
        case 2: return "يومان"
        case 3...10: return "\(days) أيام"
        default: return "\(days) يومًا"
        }
    }

    /// Shown only when the selected certificate has no saved P12 password.
    @ViewBuilder
    private var passwordCard: some View {
        if !hasSavedPassword {
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("P12 Password", "كلمة مرور P12"))
                    .font(T.sans(14, .medium))
                    .foregroundColor(T.ink3)
                SecureField(tr("Required", "مطلوبة"), text: $password)
                    .textFieldStyle(.plain)
                    .font(T.sans(19, .semibold))
                    .foregroundColor(T.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .editorCard()
            .padding(.top, 12)
        }
    }

    // MARK: Advanced card

    private var advancedCard: some View {
        VStack(spacing: 0) {
            navRow(tr("Modify", "تعديل"), route: .modify)
        }
        .padding(.horizontal, 18)
        .editorCard()
    }

    // MARK: Start button

    private var startButton: some View {
        Button(action: onStartSigning) {
            HStack(spacing: 8) {
                if isSigning { ProgressView().tint(.white) }
                Text(isSigning ? tr("Signing…", "جارٍ التوقيع…") : tr("Start Signing", "بدء التوقيع"))
                    .font(T.sans(isArabic ? 22 : 19, .bold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 45)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(red: 0.67, green: 0.21, blue: 0.0))
            )
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(!canSign || isSigning)
        .opacity(canSign && !isSigning ? 1 : 0.45)
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(T.bg.opacity(T.isDark ? 0.92 : 0.94).ignoresSafeArea(edges: .bottom))
    }

    // MARK: Modify page

    private var appDocumentsURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    }

    private let injectionAccent = Color(red: 0.72, green: 0.25, blue: 0.04)

    private var modifyPage: some View {
        VStack(spacing: 0) {
            EditorTopBar(title: tr("Modifications", "التعديلات"), onBack: popPage) {
                EditorCircleButton(systemName: "plus", label: tr("Add", "إضافة")) {
                    showDylibFileImporter = true
                }
            }
            ScrollView {
                VStack(spacing: 0) {
                    sectionTitle("Injection")
                    injectionCard

                    sectionTitle(tr("Modifications", "التعديلات"))
                    tweaksCard

                    sectionTitle(tr("Options", "الخيارات"))
                    optionsCard
                }
                .padding(.horizontal, T.pad)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .background { ForgeBackdrop() }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var injectionCard: some View {
        VStack(spacing: 0) {
            injectionRow(icon: "doc.badge.gearshape",
                         label: tr("Injection Path", "مسار الحقن"),
                         selection: $injectionPath,
                         options: ["@executable_path", "@rpath"])
            divider.padding(.leading, 38)
            injectionRow(icon: "folder.badge.gearshape",
                         label: tr("Injection Folder", "مجلد الحقن"),
                         selection: $injectionFolder,
                         options: ["/", "/Frameworks/"])
        }
        .padding(.horizontal, 18)
        .editorCard()
    }

    private func injectionRow(icon: String,
                              label: String,
                              selection: Binding<String>,
                              options: [String]) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundColor(injectionAccent)
                .frame(width: 24)
            Text(label)
                .font(T.sans(isArabic ? 21 : 18, .medium))
                .foregroundColor(T.ink)
                .layoutPriority(1)
            Spacer(minLength: 12)
            Menu {
                ForEach(options, id: \.self) { option in
                    Button {
                        selection.wrappedValue = option
                    } label: {
                        if selection.wrappedValue == option {
                            Label(option, systemImage: "checkmark")
                        } else {
                            Text(option)
                        }
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(selection.wrappedValue)
                        .font(T.sans(isArabic ? 21 : 18, .medium))
                        .foregroundColor(T.ink3)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(T.ink3)
                }
            }
        }
        .frame(height: 49)
    }

    private var tweaksCard: some View {
        VStack(spacing: 0) {
            if dylibURLs.isEmpty {
                Text(tr("No files selected.", "لم يتم اختيار أي ملفات."))
                    .font(T.sans(isArabic ? 19 : 17, .medium))
                    .foregroundColor(T.ink3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 48)
            } else {
                ForEach(Array(dylibURLs.enumerated()), id: \.offset) { index, url in
                    if index > 0 { divider }
                    HStack(spacing: 12) {
                        Image(systemName: "shippingbox.fill")
                            .font(.system(size: 18))
                            .foregroundColor(injectionAccent)
                            .frame(width: 24)
                        Text(url.lastPathComponent)
                            .font(T.sans(17, .medium))
                            .foregroundColor(T.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Button {
                            onRemoveDylib(url)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 22))
                                .foregroundColor(T.ink3)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Remove", "إزالة"))
                    }
                    .frame(height: 49)
                }
            }
        }
        .padding(.horizontal, 20)
        .editorCard()
    }

    private var optionsCard: some View {
        VStack(spacing: 0) {
            toggleRow(tr("Remove App Extensions", "إزالة الامتداد"), $removeExtensions)
            divider
            toggleRow(tr("Enable Files import / sharing", "تفعيل استيراد ومشاركة الملفات"), $enableDocuments)
            divider
            actionRow(tr("Share IPA", "مشاركة ملف")) {
                guard let shareURL, FileManager.default.fileExists(atPath: shareURL.path) else {
                    showShareError = true
                    return
                }
                showShareSheet = true
            }
        }
        .padding(.horizontal, 18)
        .editorCard()
    }

    private func actionRow(_ label: String,
                           destructive: Bool = false,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label)
                    .font(T.sans(isArabic ? 21 : 18, .medium))
                    .foregroundColor(destructive ? T.bad : T.ink)
                Spacer(minLength: 0)
            }
            .frame(height: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private func toggleRow(_ label: String, _ isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(T.sans(isArabic ? 20 : 17, .medium))
                .foregroundColor(T.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            GlassToggle(isOn: isOn)
        }
        .frame(minHeight: 52)
        .padding(.vertical, 4)
    }
}

/// Small gray label above a larger value (matches the Sign tab layout).
struct StackedField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false

    @Environment(\.forgeTheme) private var T

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LocalizedStringKey(label))
                .font(T.sans(14, .medium))
                .foregroundColor(T.ink3)
            Group {
                if isSecure {
                    SecureField(LocalizedStringKey(placeholder), text: $text)
                } else {
                    TextField(LocalizedStringKey(placeholder), text: $text)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
            }
            .textFieldStyle(.plain)
            .font(T.sans(19, .semibold))
            .foregroundColor(T.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
    }
}

/// Plain full-width text row, no icon.
struct PlainRow: View {
    let label: String
    var destructive: Bool = false
    var action: () -> Void

    @Environment(\.forgeTheme) private var T

    var body: some View {
        Button(action: action) {
            HStack {
                Text(LocalizedStringKey(label))
                    .font(T.sans(18, .semibold))
                    .foregroundColor(destructive ? T.bad : T.ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(height: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }
}
