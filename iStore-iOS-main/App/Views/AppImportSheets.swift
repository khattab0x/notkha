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
    /// Rounded card used by every section of the editor.
    func editorCard(_ radius: CGFloat = 28) -> some View {
        modifier(EditorCardModifier(radius: radius))
    }
}

/// Dark: solid charcoal card with a thin light rim. Light: the regular glass card.
private struct EditorCardModifier: ViewModifier {
    let radius: CGFloat
    @Environment(\.forgeTheme) private var T

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if T.isDark {
            content
                .background(Color(red: 0.105, green: 0.108, blue: 0.118).opacity(0.96), in: shape)
                .overlay {
                    shape.stroke(
                        LinearGradient(colors: [Color.white.opacity(0.20), Color.white.opacity(0.08)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
                }
        } else {
            content.glassSurface(.card, cornerRadius: radius)
        }
    }
}

/// Page background shared by the editor and every page pushed from it
/// (name, version, bundle ID, modifications): pure black with a very soft blue
/// glow on the right near the top and a soft violet glow on the left lower down.
private struct EditorBackdrop: View {
    @Environment(\.forgeTheme) private var T
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if T.isDark || colorScheme == .dark {
                Color.black
                RadialGradient(colors: [Color(red: 0.010, green: 0.055, blue: 0.090), .clear],
                               center: UnitPoint(x: 1.0, y: 0.24),
                               startRadius: 0, endRadius: 330)
                RadialGradient(colors: [Color(red: 0.050, green: 0.013, blue: 0.060), .clear],
                               center: UnitPoint(x: 0.0, y: 0.59),
                               startRadius: 0, endRadius: 360)
                RadialGradient(colors: [Color(red: 0.004, green: 0.020, blue: 0.020), .clear],
                               center: UnitPoint(x: 1.0, y: 0.92),
                               startRadius: 0, endRadius: 220)
            } else {
                T.bg
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Plain page background for the single-field pages (name, version, bundle ID):
/// pure black in dark mode with no colored glows.
private struct EditorPlainBackdrop: View {
    @Environment(\.forgeTheme) private var T
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if T.isDark || colorScheme == .dark {
                Color.black
            } else {
                T.bg
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Round 44pt back button used in the editor top bar (same size as the other round buttons in the app).
private struct EditorBackButton: View {
    let action: () -> Void
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    var body: some View {
        Button(action: action) {
            Image(systemName: AppLanguage.usesArabicScript(languageCode) ? "chevron.right" : "chevron.left")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 44, height: 44)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(AppLanguage.pick(languageCode, en: "Back", ar: "رجوع", ku: "گەڕانەوە"))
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
                EditorBackButton(action: onBack)
                Spacer(minLength: 0)
                trailing
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }
}

/// A much lighter blur than the system materials, so scrolled text keeps its
/// shape behind the bar. `amount` runs from 0 (none) to 1 (full blur).
private struct SoftBlur: UIViewRepresentable {
    let amount: CGFloat

    func makeUIView(context: Context) -> SoftBlurView {
        let view = SoftBlurView(effect: nil)
        view.amount = amount
        NotificationCenter.default.addObserver(view,
                                               selector: #selector(SoftBlurView.apply),
                                               name: UIApplication.willEnterForegroundNotification,
                                               object: nil)
        return view
    }

    func updateUIView(_ view: SoftBlurView, context: Context) {}
}

private final class SoftBlurView: UIVisualEffectView {
    var amount: CGFloat = 0.2
    private var animator: UIViewPropertyAnimator?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply()
    }

    /// Holds a blur animation part-way; iOS drops it in the background, so
    /// it is rebuilt on return.
    @objc func apply() {
        animator?.stopAnimation(true)
        animator = nil
        effect = nil
        guard window != nil else { return }
        let next = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in
            self?.effect = UIBlurEffect(style: .regular)
        }
        next.pausesOnCompletion = true
        next.fractionComplete = amount
        animator = next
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
                .font(T.sans(AppLanguage.usesArabicScript(languageCode) ? 18 : 16, .semibold))
                .foregroundColor(T.isDark ? .white : .black)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minWidth: 116)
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
                .font(.system(size: 18, weight: .bold))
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
                .editorCard(24)
                .padding(.horizontal, 14)

            Spacer(minLength: 0)
        }
        .background { EditorPlainBackdrop() }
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
    @State private var showPhotoPicker = false
    @State private var showIconDocumentPicker = false
    @State private var showDylibFileImporter = false
    @State private var showDylibError = false
    @State private var inspectedDylib: DylibSelection?
    @State private var showShareSheet = false
    @State private var showShareError = false
    @State private var showCertificates = false
    @State private var cloneCount = 0
    @State private var showAddedTag = false
    @State private var lastCertCount = 0
    @State private var unlockFeatures = false
    @State private var removeAds = false
    @State private var fixLogin = false
    @State private var fixAppIssues = false
    @State private var cloneBase: (name: String, bundle: String)?
    @State private var showCertPicker = false
    @State private var pendingP12: URL?
    @State private var pendingProfile: URL?
    @State private var showPasswordPrompt = false
    @State private var passwordInput = ""

    @EnvironmentObject private var certStore: CertificateStore
    @EnvironmentObject private var profileStore: ProfileStore

    @AppStorage("editor.removeURLSchemes") private var removeURLSchemes = false
    @AppStorage("editor.fixWhiteIcon") private var fixWhiteIcon = false
    @AppStorage("editor.fixDarkIcon") private var fixDarkIcon = false
    @AppStorage("editor.injectDirectly") private var injectDirectly = false
    @AppStorage("editor.removeEmbeddedProfile") private var removeEmbeddedProfile = true
    @AppStorage("editor.removeWatchApp") private var removeWatchApp = false
    @AppStorage("editor.deleteAfterSigning") private var deleteAfterSigning = false
    @AppStorage("editor.installAfterSigning") private var installAfterSigning = true

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String) -> String {
        isArabic ? ar : en
    }

    private let editorBlue = Color(red: 0.23, green: 0.51, blue: 0.96)

    private func popPage() {
        if !path.isEmpty { path.removeLast() }
    }

    // MARK: Clone

    private func changeClone(by delta: Int) {
        let next = max(0, cloneCount + delta)
        guard next != cloneCount else { return }
        if cloneCount == 0 { cloneBase = (appName, bundleID) }
        cloneCount = next
        if let base = cloneBase {
            if next == 0 {
                appName = base.name
                bundleID = base.bundle
                cloneBase = nil
            } else {
                appName = "\(base.name) \(next)"
                bundleID = "\(base.bundle).\(next)"
            }
        }
    }

    private func resetEditor() {
        cloneCount = 0
        cloneBase = nil
        onReset()
    }

    // MARK: Certificate import (Files)

    /// Only .p12 / .pfx and .mobileprovision can be picked.
    private static var certPickerTypes: [UTType] {
        var types: [UTType] = [.pkcs12]
        for ext in ["p12", "pfx", "mobileprovision"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        if UTType(filenameExtension: "mobileprovision") == nil { types = [.item] }
        return types
    }

    private func handlePickedCertificates(_ urls: [URL]) {
        let p12s = urls.filter { ["p12", "pfx"].contains($0.pathExtension.lowercased()) }
        let profiles = urls.filter { $0.pathExtension.lowercased() == "mobileprovision" }

        guard !p12s.isEmpty || !profiles.isEmpty else {
            TopBannerCenter.shared.show(tr("Please choose a .p12 certificate and a .mobileprovision profile.",
                                           "يرجى اختيار شهادة .p12 وملف الحماية .mobileprovision."))
            return
        }
        pendingP12 = p12s.first
        pendingProfile = profiles.first

        if pendingP12 != nil {
            passwordInput = ""
            promptForCertificatePassword()
        } else {
            finishCertificateImport()
        }
    }

    /// The Files sheet must be fully gone before an alert can appear.
    private func promptForCertificatePassword() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            showPasswordPrompt = true
        }
    }

    private func clearPendingCertificate() {
        pendingP12 = nil
        pendingProfile = nil
        passwordInput = ""
    }

    private func finishCertificateImport() {
        var certificate: CertificateRecord?
        var profile: ProfileRecord?

        if let url = pendingP12 {
            switch certStore.importCertificate(from: url, password: passwordInput, rememberPassword: true) {
            case .success(let record):
                certificate = record
            case .failure(let failure):
                let message: String
                switch failure {
                case .unreadable: message = tr("The file could not be read.", "تعذر قراءة الملف.")
                case .badPassword: message = tr("Wrong password, or not a valid signing certificate.",
                                                "كلمة المرور خاطئة أو أن الملف ليس شهادة توقيع صالحة.")
                case .copyFailed: message = tr("The certificate could not be saved.", "تعذر حفظ الشهادة داخل التطبيق.")
                }
                TopBannerCenter.shared.show(message)
                if failure == .badPassword {
                    passwordInput = ""
                    promptForCertificatePassword()
                } else {
                    clearPendingCertificate()
                }
                return
            }
        }

        if let url = pendingProfile {
            switch profileStore.importProfile(from: url) {
            case .success(let record):
                profile = record
            case .failure(let failure):
                let message: String
                switch failure {
                case .unreadable: message = tr("The file could not be read.", "تعذر قراءة الملف.")
                case .notAProfile: message = tr("Not a valid .mobileprovision file.", "الملف ليس Provisioning Profile صالحاً.")
                case .copyFailed: message = tr("The profile could not be saved.", "تعذر حفظ ملف الحماية داخل التطبيق.")
                }
                TopBannerCenter.shared.show(message)
            }
        }

        if let certificate, let profile {
            certStore.linkProfile(profile.id, to: certificate)
            certStore.selectedID = certificate.id
            profileStore.selectedID = profile.id
        }
        clearPendingCertificate()
    }

    private func selectCertificate(_ cert: CertificateRecord) {
        withAnimation(.easeInOut(duration: 0.15)) {
            certStore.selectedID = cert.id
            if let profileID = cert.profileID { profileStore.selectedID = profileID }
        }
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
        .sheet(item: $inspectedDylib) { selection in
            DylibInfoSheet(url: selection.url,
                           installPath: installPath(for: selection.url),
                           arabic: isArabic)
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
        .sheet(isPresented: $showCertPicker) {
            ForgeDocumentPicker(contentTypes: Self.certPickerTypes,
                                allowsMultipleSelection: true) { urls in
                showCertPicker = false
                handlePickedCertificates(urls)
            } onCancel: {
                showCertPicker = false
            }
            .ignoresSafeArea()
        }
        .alert(tr("Certificate Password", "كلمة مرور الشهادة"), isPresented: $showPasswordPrompt) {
            SecureField(tr("Password", "كلمة المرور"), text: $passwordInput)
            Button(tr("Cancel", "إلغاء"), role: .cancel) { clearPendingCertificate() }
            Button(tr("Save", "حفظ")) { finishCertificateImport() }
        } message: {
            Text(tr("Enter the password linked to your certificate. Leave it empty if there is none.",
                    "أدخل كلمة المرور المرتبطة بالشهادة. اتركها فارغة إذا لم تكن هناك كلمة مرور."))
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhoto, matching: .images)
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
            VStack(spacing: 14) {
                heroHeader
                infoCard
                toolsCard
                signingSectionCard
                passwordCard
                projectSettingsCard
                advancedSettingsCard
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            EditorTopBar(title: appName.isEmpty ? tr("Application", "التطبيق") : appName,
                         onBack: { dismiss() }) {
                EditorPill(title: tr("Reset", "إعادة تعيين"), action: resetEditor)
            }
            .background {
                // Frosted bar, pinned with the buttons; content blurs as it scrolls under.
                SoftBlur(amount: 0.18)
                    // Dims what passes underneath; lower = text shows more clearly.
                    .overlay((T.isDark ? Color(white: 0.08) : T.bg).opacity(0.76))
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(T.rule).frame(height: 0.5)
                    }
                    .ignoresSafeArea(edges: .top)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            startButton
        }
        .background { EditorBackdrop() }
        .onAppear { lastCertCount = certStore.certificates.count }
        .onChange(of: certStore.certificates.count) { newCount in
            if newCount > lastCertCount {
                withAnimation(.easeInOut(duration: 0.2)) { showAddedTag = true }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                    withAnimation(.easeInOut(duration: 0.2)) { showAddedTag = false }
                }
            }
            lastCertCount = newCount
        }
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
        Rectangle().fill(T.rule).frame(height: 0.75)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(T.ink3)
    }

    // MARK: Hero (icon + name)

    private var heroHeader: some View {
        VStack(spacing: 8) {
            Menu {
                Button(tr("Choose from Files", "اختيار من الملفات")) { showIconDocumentPicker = true }
                Button(tr("Choose from Photos", "اختيار من الصور")) { showPhotoPicker = true }
            } label: {
                ZStack(alignment: .bottomLeading) {
                    heroIcon
                    Circle()
                        .fill(editorBlue)
                        .frame(width: 23, height: 23)
                        .overlay(
                            Image(systemName: "pencil")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                        )
                        .offset(x: -4, y: 4)
                }
                .environment(\.layoutDirection, .leftToRight)
                .contentShape(Rectangle())
            }
            .menuStyle(.automatic)
            Text(appName.isEmpty ? tr("Application", "التطبيق") : appName)
                .font(T.sans(19, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
        .padding(.bottom, 4)
    }

    private var heroIcon: some View {
        Group {
            if let iconURL, let image = UIImage(contentsOfFile: iconURL.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundColor(T.accent2)
            }
        }
        .frame(width: 78, height: 78)
        .background(Color.black.opacity(T.isDark ? 0.5 : 0.04))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(T.rule, lineWidth: AppStroke.hairline)
        }
    }

    // MARK: Shared card pieces

    private func cardHeader(_ title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(T.sans(isArabic ? 19 : 18, .bold))
                .foregroundColor(T.ink)
            Spacer(minLength: 0)
        }
        .padding(.top, 16)
        .padding(.bottom, 6)
    }

    private func titleStack(_ title: String, _ subtitle: String? = nil, value: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(T.sans(isArabic ? 17 : 16, .bold))
                .foregroundColor(T.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let value {
                Text(value.isEmpty ? "—" : value)
                    .font(T.sans(15, .medium))
                    .foregroundColor(T.ink3)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if let subtitle {
                Text(subtitle)
                    .font(T.sans(isArabic ? 14 : 13, .medium))
                    .foregroundColor(T.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoNavRow(_ title: String, value: String, route: EditorRoute) -> some View {
        Button {
            path.append(route)
        } label: {
            HStack(spacing: 10) {
                titleStack(title, value: value)
                chevron
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private func addButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                Text(tr("Add", "إضافة"))
                    .font(T.sans(isArabic ? 17 : 16, .bold))
            }
            .foregroundColor(editorBlue)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private func radioRow(_ title: String, _ subtitle: String, _ isOn: Binding<Bool>) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { isOn.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 12) {
                titleStack(title, subtitle)
                ZStack {
                    Circle()
                        .stroke(T.ink4.opacity(0.9), lineWidth: 2.5)
                        .opacity(isOn.wrappedValue ? 0 : 1)
                    Circle().fill(editorBlue)
                        .opacity(isOn.wrappedValue ? 1 : 0)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(.white)
                        .opacity(isOn.wrappedValue ? 1 : 0)
                }
                .frame(width: 20, height: 20)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func switchRow(_ title: String, _ subtitle: String, _ isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            titleStack(title, subtitle)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(editorBlue)
        }
        .padding(.vertical, 5)
    }

    // MARK: App info card

    private var infoCard: some View {
        VStack(spacing: 0) {
            cardHeader(tr("App Information", "معلومات التطبيق"), icon: "info.circle.fill", tint: editorBlue)
            infoNavRow(tr("Name", "الاسم"), value: appName, route: .name)
            divider
            infoNavRow(tr("Version", "الإصدار"), value: version, route: .version)
            divider
            infoNavRow(tr("Bundle ID", "معرف الحزمة"), value: bundleID, route: .bundleID)
            divider
            cloneRow
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .editorCard()
    }

    private var cloneRow: some View {
        HStack(spacing: 12) {
            titleStack(tr("Clone", "استنساخ"),
                       tr("Clone the app and change the bundle path", "استنساخ التطبيق وتغيير مسار الحزمة"))
            HStack(spacing: 14) {
                Button {
                    changeClone(by: 1)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(editorBlue))
                }
                .buttonStyle(.plain)
                Text("\(cloneCount)")
                    .font(T.sans(16, .bold))
                    .foregroundColor(T.ink)
                    .frame(minWidth: 18)
                Button {
                    changeClone(by: -1)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(cloneCount > 0 ? .white : T.ink3)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(cloneCount > 0 ? editorBlue : Color.gray.opacity(0.45)))
                }
                .buttonStyle(.plain)
            }
            .padding(5)
            .background(Capsule().fill(Color.white.opacity(T.isDark ? 0.08 : 0.06)))
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.vertical, 5)
    }

    // MARK: Modification tools card

    private var toolsCard: some View {
        VStack(spacing: 0) {
            cardHeader(tr("Modification Tools", "أدوات التعديل"), icon: "wand.and.stars", tint: Color(red: 0.2, green: 0.6, blue: 0.95))
            if dylibURLs.isEmpty {
                HStack(spacing: 12) {
                    titleStack(tr("Add Dylib or DEB", "إضافة دايلب أو DEB"),
                               tr("Inject dylib & deb files and external tools into the app",
                                  "حقن ملفات dylib و deb وأدوات خارجية في التطبيق"))
                    addButton { showDylibFileImporter = true }
                }
                .padding(.vertical, 5)
            } else {
                tweaksList
            }
            divider
            radioRow(tr("Unlock App Features", "فتح مميزات التطبيق"),
                     tr("Enable free purchases and subscriptions without jailbreak",
                        "تفعيل الشراء المجاني واشتراكات البرامج بدون جلبريك"),
                     $unlockFeatures)
            divider
            radioRow(tr("Remove Ads", "إزالة الإعلانات"),
                     tr("Block intrusive ads and in-app popups",
                        "حظر الإعلانات المزعجة والنوافذ المنبثقة داخل التطبيق"),
                     $removeAds)
            divider
            radioRow(tr("Fix Login Issues", "إصلاح مشاكل تسجيل الدخول"),
                     tr("Fix sign-in, Keychain and app-group errors",
                        "حل أخطاء تسجيل الدخول والـ Keychain ومجموعات التطبيقات"),
                     $fixLogin)
            divider
            radioRow(tr("Fix App Issues", "إصلاح مشاكل التطبيق"),
                     tr("Fix file-picker crashes, clear cache and improve stability",
                        "إصلاح انهيار اختيار الملفات وتفريغ الكاش واستقرار التطبيق"),
                     $fixAppIssues)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .editorCard()
    }

    private func installPath(for url: URL) -> String {
        injectionPath + injectionFolder + url.lastPathComponent
    }

    private var tweaksList: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "puzzlepiece.extension.fill")
                    .font(.system(size: 16))
                    .foregroundColor(editorBlue)
                Text(tr("Added tools and plugins", "الأدوات والملحقات المضافة"))
                    .font(T.sans(isArabic ? 15 : 14, .bold))
                    .foregroundColor(T.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(verbatim: "\(dylibURLs.count)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 17, minHeight: 16)
                    .background(Capsule().fill(editorBlue))
                Spacer(minLength: 8)
                Button {
                    showDylibFileImporter = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text(tr("Add", "إضافة"))
                    }
                    .font(T.sans(isArabic ? 15 : 14, .bold))
                    .foregroundColor(editorBlue)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)

            ForEach(dylibURLs, id: \.path) { url in
                DylibCard(url: url,
                          installPath: installPath(for: url),
                          arabic: isArabic,
                          onInfo: { inspectedDylib = DylibSelection(url: url) },
                          onDelete: { onRemoveDylib(url) })
                    .contextMenu {
                        // Long press: injection settings (apply to every dylib).
                        Picker(tr("Injection Path", "مسار الحقن"), selection: $injectionPath) {
                            ForEach(["@executable_path", "@rpath"], id: \.self) { Text(verbatim: $0).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Picker(tr("Injection Folder", "مجلد الحقن"), selection: $injectionFolder) {
                            ForEach(["/", "/Frameworks/"], id: \.self) { Text(verbatim: $0).tag($0) }
                        }
                        .pickerStyle(.menu)
                    }
            }
        }
        .padding(.bottom, 8)
    }

    // MARK: Signing card

    private func certificateSubtitle(_ cert: CertificateRecord) -> String {
        if let team = cert.teamID, !team.isEmpty { return team }
        return cert.organization ?? ""
    }

    private var signingSectionCard: some View {
        VStack(spacing: 0) {
            cardHeader(tr("Signing", "التوقيع"), icon: "checkmark.seal.fill", tint: Color(red: 0.3, green: 0.78, blue: 0.35))
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 10) {
                        Text(tr("Add Certificate", "إضافة شهادة"))
                            .font(T.sans(isArabic ? 17 : 16, .bold))
                            .foregroundColor(T.ink)
                        if showAddedTag {
                            Text(tr("New certificate added", "تم إضافة شهادة جديدة"))
                                .font(T.sans(isArabic ? 13 : 12, .bold))
                                .foregroundColor(T.good)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(T.good.opacity(0.2)))
                                .transition(.opacity)
                        }
                    }
                    Text(tr("Import new certificate files (mobileprovision and p12)",
                            "استيراد ملفات شهادة جديدة (mobileprovision و p12)"))
                        .font(T.sans(isArabic ? 14 : 13, .medium))
                        .foregroundColor(T.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                addButton { showCertPicker = true }
            }
            .padding(.vertical, 5)
            ForEach(certStore.certificates) { cert in
                divider
                certificateRow(cert)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .editorCard()
    }

    private func certificateRow(_ cert: CertificateRecord) -> some View {
        let isSelected = certStore.selectedID == cert.id
        return Button {
            selectCertificate(cert)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(cert.displayName)
                        .font(T.sans(19, .bold))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if !certificateSubtitle(cert).isEmpty {
                        Text(certificateSubtitle(cert))
                            .font(T.sans(15, .medium))
                            .foregroundColor(T.ink3)
                            .lineLimit(1)
                    }
                    if let expiry = cert.notAfter {
                        expiryPills(expiry)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    Circle()
                        .stroke(T.ink4.opacity(0.9), lineWidth: 2.5)
                        .opacity(isSelected ? 0 : 1)
                    Circle().fill(editorBlue)
                        .opacity(isSelected ? 1 : 0)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(.white)
                        .opacity(isSelected ? 1 : 0)
                }
                .frame(width: 20, height: 20)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .contextMenu {
            Button {
                showCertificates = true
            } label: {
                Label(tr("Manage Certificates", "إدارة الشهادات"), systemImage: "list.bullet")
            }
        }
    }

    private func expiryPills(_ expiry: Date) -> some View {
        let expired = expiry < Date()
        let days = Calendar.current.dateComponents([.day], from: Date(), to: expiry).day ?? 0
        let tint: Color = expired ? T.bad : (days < 30 ? T.warn : T.good)
        return HStack(spacing: 6) {
            statusPill(text: expired ? tr("Expired", "منتهية") : tr("Valid", "صالحة"),
                       icon: expired ? "exclamationmark.circle" : "checkmark.circle",
                       tint: tint)
            statusPill(text: daysText(days: days, expired: expired),
                       icon: "clock",
                       tint: tint)
        }
        .padding(.top, 3)
    }

    private func statusPill(text: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(tint)
            Text(text)
                .font(T.sans(isArabic ? 15 : 14, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background(Capsule().fill(tint.opacity(0.22)))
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
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .editorCard()
        }
    }

    // MARK: Project settings card

    private var projectSettingsCard: some View {
        VStack(spacing: 0) {
            cardHeader(tr("Project Settings", "إعدادات المشروع"),
                       icon: "slider.horizontal.3",
                       tint: Color(red: 0.72, green: 0.35, blue: 0.95))
            switchRow(tr("Enable File Sharing", "تفعيل مشاركة الملفات"),
                      tr("Access app documents directly in the Files app",
                         "الوصول لمستندات التطبيق مباشرة في تطبيق الملفات"),
                      $enableDocuments)
            divider
            switchRow(tr("Remove URL Schemes", "إزالة روابط التحويل"),
                      tr("Remove links to prevent conflicts with other apps",
                         "إزالة الروابط لمنع التداخل مع التطبيقات الأخرى"),
                      $removeURLSchemes)
            divider
            switchRow(tr("Fix White Icon", "إصلاح الأيقونة البيضاء"),
                      tr("Rewrite icon references to fix blank icons",
                         "إعادة كتابة مراجع الأيقونات لإصلاح الأيقونات الفارغة"),
                      $fixWhiteIcon)
            divider
            switchRow(tr("Fix Dark Icon", "إصلاح الأيقونة الداكنة"),
                      tr("Restore automatic light / dark switching",
                         "استعادة التبديل التلقائي للوضع الليلي والنهاري"),
                      $fixDarkIcon)
            divider
            switchRow(tr("Inject Additions Directly", "حقن الإضافات مباشرة"),
                      tr("Inject changes directly into the main executable, bypassing LoadControl.",
                         "يتم حقن التعديلات مباشرة في الملف التنفيذي الأساسي متجاوزاً LoadControl."),
                      $injectDirectly)
            divider
            switchRow(tr("Remove Embedded Profile", "إزالة ملف التضمين"),
                      tr("Don't write the embedded profile into the signed app; useful for TrollStore apps.",
                         "عدم كتابة ملف التضمين في التطبيق الموقّع؛ مفيد لتطبيقات TrollStore."),
                      $removeEmbeddedProfile)
            divider
            switchRow(tr("Remove Watch App", "إزالة تطبيق الساعة"),
                      tr("Remove the Watch app to reduce installation errors.",
                         "إزالة تطبيق الساعة لتقليل أخطاء التثبيت الناتجة عنه."),
                      $removeWatchApp)
            divider
            switchRow(tr("Remove App Extensions", "إزالة الامتدادات"),
                      tr("Remove app extensions to avoid install errors",
                         "إزالة ملحقات التطبيق لتجنب أخطاء التثبيت"),
                      $removeExtensions)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .editorCard()
    }

    // MARK: Advanced settings card

    private var advancedSettingsCard: some View {
        VStack(spacing: 0) {
            cardHeader(tr("Advanced Settings", "إعدادات متقدمة"),
                       icon: "sparkles",
                       tint: Color(red: 1.0, green: 0.62, blue: 0.18))
            switchRow(tr("Delete App After Signing", "حذف التطبيق بعد التوقيع"),
                      tr("Remove the app from downloads once signing completes.",
                         "حذف التطبيق من التنزيلات بعد اكتمال التوقيع."),
                      $deleteAfterSigning)
            divider
            switchRow(tr("Install After Signing", "تثبيت بعد التوقيع"),
                      tr("Install the app automatically after successful signing.",
                         "تثبيت التطبيق تلقائياً بعد نجاح التوقيع."),
                      $installAfterSigning)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .editorCard()
    }

    // MARK: Start button

    private var startButton: some View {
        Button(action: onStartSigning) {
            HStack(spacing: 10) {
                if isSigning {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "signature")
                        .font(.system(size: 19, weight: .semibold))
                }
                Text(isSigning ? tr("Signing…", "جارٍ التوقيع…") : tr("Start Signing", "بدء التوقيع"))
                    .font(T.sans(isArabic ? 19 : 17, .bold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(Capsule().fill(editorBlue))
            .shadow(color: editorBlue.opacity(0.45), radius: 12, y: 3)
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(!canSign || isSigning)
        .opacity(canSign && !isSigning ? 1 : 0.45)
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(
            (T.isDark ? Color(white: 0.15) : T.bg)
                .opacity(T.isDark ? 0.96 : 0.94)
                .ignoresSafeArea(edges: .bottom)
        )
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
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .background { EditorBackdrop() }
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

// MARK: - Dylib cards


/// Details read straight from a staged dylib's Mach-O header.
struct DylibInfo: Sendable {
    var size: Int64 = 0
    var architectures: [String] = []
    var installName: String?
    var dependencies: [String] = []

    var architectureText: String {
        architectures.isEmpty ? "—" : architectures.joined(separator: ", ")
    }

    func sizeText(arabic: Bool) -> String {
        size.formatted(.byteCount(style: .file)
            .locale(Locale(identifier: arabic ? "ar_AE" : "en_US")))
    }

    static func read(_ url: URL) -> DylibInfo {
        var info = DylibInfo()
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return info }
        info.size = Int64(data.count)
        let bytes = [UInt8](data)

        func u32(_ offset: Int, bigEndian: Bool = false) -> UInt32? {
            guard offset >= 0, offset + 4 <= bytes.count else { return nil }
            let value = (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[offset + $1]) << (8 * $1) }
            return bigEndian ? value.byteSwapped : value
        }

        func string(_ start: Int, _ end: Int) -> String? {
            guard start >= 0, start < end, end <= bytes.count else { return nil }
            return String(decoding: bytes[start..<end].prefix(while: { $0 != 0 }), as: UTF8.self)
        }

        // Fat files list one slice per architecture; thin files are one slice.
        var slices = [0]
        if u32(0, bigEndian: true) == 0xcafebabe, let count = u32(4, bigEndian: true), count < 20 {
            slices = (0..<Int(count)).compactMap { u32(8 + $0 * 20 + 8, bigEndian: true).map(Int.init) }
        }

        for base in slices {
            guard let magic = u32(base), magic == 0xfeedfacf || magic == 0xfeedface,
                  let cpu = u32(base + 4), let subtype = u32(base + 8),
                  let commandCount = u32(base + 16) else { continue }
            let arch: String
            switch cpu {
            case 0x0100000c: arch = subtype & 0x00ffffff == 2 ? "arm64e" : "arm64"
            case 0x0000000c: arch = "armv7"
            case 0x01000007: arch = "x86_64"
            default: arch = "unknown"
            }
            if !info.architectures.contains(arch) { info.architectures.append(arch) }

            var offset = base + (magic == 0xfeedfacf ? 32 : 28)
            for _ in 0..<min(commandCount, 4096) {
                guard let command = u32(offset), let length = u32(offset + 4), length >= 8 else { break }
                // LC_ID_DYLIB, then load / weak / reexport / upward dependencies.
                let isID = command == 0xd
                let isDependency = [0xc, 0x80000018, 0x8000001f, 0x80000023].contains(command)
                if isID || isDependency,
                   let nameOffset = u32(offset + 8),
                   let name = string(offset + Int(nameOffset), offset + Int(length)) {
                    if isID {
                        info.installName = name
                    } else {
                        let short = (name as NSString).lastPathComponent
                        if !info.dependencies.contains(short) { info.dependencies.append(short) }
                    }
                }
                offset += Int(length)
            }
        }
        return info
    }
}

private let dylibBlue = Color(red: 0.25, green: 0.55, blue: 0.97)

private struct DylibBadge: View {
    var body: some View {
        Text(verbatim: "DYLIB")
            .font(.system(size: 9, weight: .heavy))
            .foregroundColor(dylibBlue)
            .padding(.horizontal, 6)
            .frame(height: 14)
            .background(Capsule().fill(dylibBlue.opacity(0.16)))
            .overlay(Capsule().strokeBorder(dylibBlue.opacity(0.3), lineWidth: 1))
    }
}

/// One added dylib inside the Modification Tools card.
struct DylibCard: View {
    let url: URL
    let installPath: String
    let arabic: Bool
    let onInfo: () -> Void
    let onDelete: () -> Void

    @Environment(\.forgeTheme) private var T
    @State private var info = DylibInfo()

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.system(size: 19))
                .foregroundColor(dylibBlue)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(dylibBlue.opacity(0.15)))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(dylibBlue.opacity(0.28), lineWidth: 1))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(url.deletingPathExtension().lastPathComponent)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
                    DylibBadge()
                }
                Text(verbatim: "\(info.sizeText(arabic: arabic))  •  \(info.architectureText)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(T.ink3)
                Text(verbatim: installPath)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(T.ink3)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onInfo) {
                Image(systemName: "info.circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(dylibBlue)
                    .frame(width: 26, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(arabic ? "معلومات الملحق" : "Plugin info")

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.red.opacity(0.85))
                    .frame(width: 24, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(arabic ? "إزالة" : "Remove")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(minHeight: 61)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(T.isDark ? Color.white.opacity(0.05) : Color.black.opacity(0.04)))
        .task(id: url) { info = DylibInfo.read(url) }
    }
}

/// The "Plugin Info" sheet.
struct DylibInfoSheet: View {
    let url: URL
    let installPath: String
    let arabic: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var info = DylibInfo()

    private func tr(_ en: String, _ ar: String) -> String { arabic ? ar : en }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 15) {
                    headerCard
                    detailsCard
                    listCard(title: tr("Embedded dylibs to inject", "ملفات الدايلب المضمنة للحقن"),
                             icon: "puzzlepiece.extension",
                             tint: .purple,
                             items: [url.lastPathComponent],
                             monospaced: true)
                    if !info.dependencies.isEmpty {
                        listCard(title: tr("Required dependencies", "التبعيات المطلوبة"),
                                 icon: "externaldrive.connected.to.line.below",
                                 tint: dylibBlue,
                                 items: info.dependencies,
                                 monospaced: false)
                    }
                }
                .padding(15)
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(tr("Plugin Info", "معلومات الملحق"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Close", "إغلاق")) { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, arabic ? .rightToLeft : .leftToRight)
        .task { info = DylibInfo.read(url) }
    }

    private var headerCard: some View {
        VStack(spacing: 9) {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.system(size: 32))
                .foregroundColor(dylibBlue)
                .frame(width: 65, height: 65)
                .background(Circle().fill(dylibBlue.opacity(0.17)))
            Text(url.deletingPathExtension().lastPathComponent)
                .font(.system(size: 18, weight: .heavy))
                .multilineTextAlignment(.center)
            DylibBadge()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .modifier(SheetCard())
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            row("doc", tr("File name", "اسم الملف"), url.lastPathComponent)
            line
            row("scalemass", tr("File size", "حجم الملف"), info.sizeText(arabic: arabic))
            line
            row("shippingbox", tr("Bundle identifier", "معرف الحزمة"), info.installName ?? installPath)
            line
            row("cpu", tr("Architecture", "المعمارية"), info.architectureText)
            line
            row("link", tr("Install path", "مسار التثبيت"), installPath)
        }
        .modifier(SheetCard())
    }

    private var line: some View {
        Divider().padding(.leading, 38)
    }

    private func row(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(dylibBlue)
                .frame(width: 18)
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.secondary)
                .layoutPriority(1)
            Spacer(minLength: 8)
            Text(verbatim: value)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 13)
        .frame(height: 36)
    }

    private func listCard(title: String, icon: String, tint: Color,
                          items: [String], monospaced: Bool) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(tint)
                Text(title)
                    .font(.system(size: 13, weight: .bold))
            }
            ForEach(items, id: \.self) { item in
                HStack(spacing: 9) {
                    Circle().fill(tint).frame(width: 6, height: 6)
                    Text(verbatim: item)
                        .font(.system(size: 12, weight: .semibold, design: monospaced ? .monospaced : .default))
                        .foregroundColor(monospaced ? .primary : .secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .modifier(SheetCard())
    }
}

private struct SheetCard: ViewModifier {
    func body(content: Content) -> some View {
        content.background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(uiColor: .secondarySystemGroupedBackground)))
    }
}

/// `sheet(item:)` needs an Identifiable value.
struct DylibSelection: Identifiable {
    let url: URL
    var id: String { url.path }
}
