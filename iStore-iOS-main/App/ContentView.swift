import SwiftUI
import UIKit
import Foundation
import PhotosUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var signer = SigningService()

    @EnvironmentObject private var certStore: CertificateStore
    @EnvironmentObject private var profileStore: ProfileStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var install: InstallController
    @EnvironmentObject private var repoStore: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.pageSlideEnabled) private var slideEnabled
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var ipaURL: URL?
    @State private var importedAppURLs: [URL] = []
    /// Icon + name read from each imported IPA, keyed by the staged file path.
    @State private var importedMeta: [String: ImportedAppMeta] = [:]
    @State private var password = ""
    @State private var bundleId = ""
    @State private var removeExtensions = false
    @State private var enableDocuments = false
    @State private var dylibURLs: [URL] = []
    @State private var injectIntoExtensions = false
    @State private var injectionPath = "@executable_path"
    @State private var injectionFolder = "/Frameworks/"
    @State private var preflightState: IPAPreflightState = .idle
    @State private var signedIPA: URL?
    @State private var signedBundleId = ""
    @State private var signedVersion = "1.2"
    @State private var lastRecordID: UUID?
    @State private var automaticInstallAppID: String?
    @State private var automaticInstallAsAdditionalCopy = false
    @State private var automaticCustomBundleID: String?
    @State private var automaticCustomIconURL: URL?
    @State private var showIPAImporter = false
    @State private var showImportSheet = false
    @State private var showProfileSheet = false
    @State private var showCertSheet = false
    @State private var showAppEditor = false
    @State private var importURLText = ""
    @State private var isDownloadingImport = false
    @State private var appDisplayName = ""
    @State private var appVersion = ""
    @State private var selectedIconURL: URL?
    @State private var showShare = false
    @State private var showSources = false
    @State private var showLibrary = false
    @State private var showUpdates = false
    @State private var isCleaningFiles = false
    @State private var isUpdatingSources = false
    @State private var cleanupMessage: String?
    @State private var showCleanupConfirmation = false

    // Library screen
    @EnvironmentObject private var router: LibraryRouter
    @StateObject private var importProgress = ImportProgressModel()
    /// True while an IPA sent from the iOS share sheet is being imported.
    @State private var isSharedImport = false
    @State private var sharedImportFailed = false

    /// Imported IPAs live here: the launch cleanup doesn't scan this folder.
    private static let importsDir: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Imported", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    @State private var searchText = ""
    @State private var isEditing = false
    /// Keys of rows ticked in Edit mode: "imp:<path>" or "sig:<uuid>".
    @State private var selectedKeys: Set<String> = []
    @State private var showURLScreen = false   // drives the "Import from URL" alert
    /// Several IPA files found in one GitHub release: the user picks one.
    @State private var ipaChoices: [IPALinkCandidate] = []
    @State private var showDownloadsPicker = false
    @State private var activeRecord: SigningRecord?
    @State private var shareRecord: SigningRecord?
    @FocusState private var searchFocused: Bool

    // MARK: - Body (Library host)

    /// ContentView no longer draws a tab. It stays mounted at the root so the
    /// GET / auto-sign engine keeps running, and it presents the Library
    /// full-screen whenever `LibraryRouter.isPresented` is set.
    /// Space kept free at the bottom so the root tab bar stays visible and
    /// tappable under the Library (floating tab bar + home-indicator gap).
    private let tabBarClearance: CGFloat = 56

    var body: some View {
        ZStack {
            Color.clear
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if router.isPresented {
                libraryScreen
                    .background { T.bg.ignoresSafeArea(edges: .top) }
                    .padding(.bottom, tabBarClearance)
                    .transition(slideEnabled ? .move(edge: .trailing) : .opacity)
            }
            // Shared file: show the percentage ring at the top of any tab.
            // The Signing screen already has its own ring.
            if isSharedImport && !router.isPresented {
                ImportProgressRing(fraction: importRingFraction, accent: libraryRed, size: 52)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
            .animation(.easeInOut(duration: 0.25), value: isSharedImport)
            .onOpenURL { url in importSharedIPA(url) }
            .task { await restoreImports() }
            .alert(localized("The IPA could not be imported.", "تعذر استيراد ملف IPA."),
                   isPresented: $sharedImportFailed) {
                Button(localized("OK", "حسنًا"), role: .cancel) {}
            }
            .animation(slideEnabled ? ForgePageSlide.animation : .easeInOut(duration: 0.2), value: router.isPresented)
            .onChange(of: install.installStatus, perform: { status in
                if status.hasPrefix("Install failed") {
                    if let id = lastRecordID {
                        history.setInstallState(.failed, for: id)
                    }
                    repoStore.completeInstallAttempt(automaticInstallAppID, error: status)
                    automaticInstallAppID = nil
                    automaticInstallAsAdditionalCopy = false
                }
            })
            .task {
                if let pendingIPA = repoStore.pendingIPA {
                    await receiveDownloadedRepositoryIPA(pendingIPA)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .istoreImportedAppsReset)) { _ in
                importedAppURLs.forEach { try? FileManager.default.removeItem(at: $0) }
                importedAppURLs = []
                importedMeta = [:]
                ipaURL = nil
                preflightState = .idle
                isEditing = false
            }
            .onChange(of: isEditing) { editing in
                if !editing { selectedKeys = [] }
            }
            .onChange(of: repoStore.pendingIPA) { pendingIPA in
                guard let pendingIPA else { return }
                Task {
                    await receiveDownloadedRepositoryIPA(pendingIPA)
                }
            }
    }

    // MARK: - Library screen

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }
    @AppStorage("app.accentHex") private var accentHex = "FF3B30"
    private var libraryRed: Color { Color(hex: accentHex) }
    /// Fixed neutral tint for the import pop-ups (menu + URL alert): no accent colour.
    private var neutralTint: Color { T.isDark ? .white : .black }

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredImported: [URL] {
        guard !query.isEmpty else { return importedAppURLs }
        return importedAppURLs.filter { url in
            let meta = importedMeta[url.path]
            return url.lastPathComponent.localizedCaseInsensitiveContains(query) ||
                (meta?.name ?? "").localizedCaseInsensitiveContains(query) ||
                (meta?.bundleId ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    private var filteredSigned: [SigningRecord] {
        guard !query.isEmpty else { return history.records }
        return history.records.filter {
            $0.inputName.localizedCaseInsensitiveContains(query) ||
            $0.bundleId.localizedCaseInsensitiveContains(query)
        }
    }

    private var libraryBody: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    topButtonsRow
                    librarySearchBar
                        .padding(.horizontal, barSideMargin)
                        .padding(.bottom, 8)
                    libraryContent
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .background {
                // The alert lives on its own zero-size host so the neutral tint
                // only affects the alert buttons (no accent colour on them).
                Color.clear
                    .frame(width: 0, height: 0)
                    .alert(localized("Import from URL", "استيراد من رابط"), isPresented: $showURLScreen) {
                        TextField("URL", text: $importURLText)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button(localized("Cancel", "إلغاء"), role: .cancel) {
                            importURLText = ""
                        }
                        Button(localized("OK", "موافق")) {
                            if IPALinkResolver.normalize(importURLText) != nil {
                                importFromURL()
                                importURLText = ""
                            } else {
                                TopBannerCenter.shared.show(localized("Enter a valid URL.", "أدخل رابطًا صحيحًا."))
                            }
                        }
                    }
                    .tint(neutralTint)
            }
            .confirmationDialog(
                localized("Choose an IPA", "اختر ملف IPA"),
                isPresented: Binding(
                    get: { !ipaChoices.isEmpty },
                    set: { if !$0 { ipaChoices = [] } }
                ),
                titleVisibility: .visible
            ) {
                ForEach(ipaChoices) { choice in
                    Button(choice.name) {
                        Task { await downloadIPA(from: choice.url, fileName: choice.name) }
                    }
                }
                Button(localized("Cancel", "إلغاء"), role: .cancel) {}
            }
        }
    }

    /// Files picker filter: only .ipa files are selectable (others are greyed out).
    private static var ipaPickerTypes: [UTType] {
        var types: [UTType] = []
        if let t = UTType("com.apple.itunes.ipa") { types.append(t) }
        if let t = UTType(filenameExtension: "ipa"), !types.contains(t) { types.append(t) }
        return types.isEmpty ? [.item] : types
    }

    private var libraryScreen: some View {
        libraryBody
            .sheet(isPresented: $showIPAImporter) {
                ForgeDocumentPicker(contentTypes: Self.ipaPickerTypes) { urls in
                    showIPAImporter = false
                    guard let url = urls.first else { return }
                    let ext = url.pathExtension.lowercased()
                    guard ext == "ipa" else {
                        TopBannerCenter.shared.show(localized("Choose an IPA file.", "اختر ملف IPA."))
                        return
                    }
                    startImport(url)
                } onCancel: {
                    showIPAImporter = false
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showDownloadsPicker) {
                ForgeDocumentPicker(contentTypes: [.item],
                                    initialDirectory: repoStore.downloadsDir) { urls in
                    showDownloadsPicker = false
                    guard let url = urls.first else { return }
                    let ext = url.pathExtension.lowercased()
                    guard ext == "ipa" || ext == "zip" else {
                        TopBannerCenter.shared.show(localized("Choose an IPA file.", "اختر ملف IPA."))
                        return
                    }
                    startImport(url)
                } onCancel: {
                    showDownloadsPicker = false
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showProfileSheet) {
                ProfilesSheet()
            }
            .sheet(isPresented: $showCertSheet) {
                CertificatesSheet()
                    .liquidGlassSheet()
            }
            .sheet(isPresented: $showShare) {
                if let signedIPA { ShareSheet(items: [signedIPA]) }
            }
            .sheet(item: $shareRecord) { record in
                ShareSheet(items: [history.outputURL(for: record)])
            }
            .fullScreenCover(isPresented: $showAppEditor) {
                AppEditorSheet(appName: $appDisplayName,
                               bundleID: $bundleId,
                               version: $appVersion,
                               password: $password,
                               hasSavedPassword: certStore.selected.flatMap { certStore.savedPassword(for: $0) } != nil,
                               certificate: certStore.selected,
                               isSigning: signer.phase == .signing,
                               canSign: canSign,
                               dylibURLs: dylibURLs,
                               iconURL: selectedIconURL,
                               shareURL: signedIPA ?? ipaURL,
                               removeExtensions: $removeExtensions,
                               enableDocuments: $enableDocuments,
                               injectionPath: $injectionPath,
                               injectionFolder: $injectionFolder,
                               onChooseIcon: { url in
                                   selectedIconURL = signer.stage(url, as: "custom-icon-\(url.lastPathComponent)")
                               },
                               onChoosePhoto: { item in
                                   guard let item else { return }
                                   Task { @MainActor in
                                       if let data = try? await item.loadTransferable(type: Data.self) {
                                           let iconURL = signer.workDir.appendingPathComponent("custom-icon.png")
                                           try? data.write(to: iconURL, options: .atomic)
                                           selectedIconURL = iconURL
                                       }
                                   }
                               },
                               onChooseDylibs: { urls in stageDylibs(urls) },
                               onRemoveDylib: { url in
                                   dylibURLs.removeAll { $0.path == url.path }
                                   if dylibURLs.isEmpty { injectIntoExtensions = false }
                               },
                               onReset: {
                                   if case .ready(let inspection) = preflightState {
                                       appDisplayName = inspection.appName
                                       bundleId = inspection.bundleIdentifier
                                       appVersion = inspection.shortVersion
                                       selectedIconURL = inspection.iconURL
                                   }
                               },
                               onStartSigning: {
                                   let installAfter = UserDefaults.standard.object(forKey: "editor.installAfterSigning") as? Bool ?? true
                                   sign(installAfter: installAfter)
                               })
            }
            .confirmationDialog(
                activeRecord?.outputName ?? "",
                isPresented: Binding(get: { activeRecord != nil },
                                     set: { if !$0 { activeRecord = nil } }),
                presenting: activeRecord
            ) { record in
                if history.fileExists(for: record) {
                    Button(localized("Install on Device", "تثبيت على الجهاز")) {
                        installRecord(record)
                    }
                    Button(localized("Share / Save IPA", "مشاركة / حفظ IPA")) {
                        shareRecord = record
                    }
                }
                Button(localized("Delete", "حذف"), role: .destructive) {
                    history.delete(record)
                }
            }
    }

    // MARK: Top row, title, search

    @ViewBuilder
    private var importMenuButtons: some View {
        Button {
            showIPAImporter = true
        } label: {
            Label(localized("Import from Files", "استيراد من الملفات"), systemImage: "folder")
        }
        Button {
            importURLText = ""   // always open empty so "URL" shows as a placeholder only
            showURLScreen = true
        } label: {
            Label(localized("IPA Link", "رابط IPA"), systemImage: "link")
        }
        Button {
            showDownloadsPicker = true
        } label: {
            Label(localized("Downloads", "التنزيلات"), systemImage: "icloud.and.arrow.down")
        }
    }

    /// Size of the round / capsule glass controls in the Signing top bar.
    private let barControlSize: CGFloat = 44
    /// Height of the search capsule (kept at 40 while the top buttons are 44).
    private let searchBarHeight: CGFloat = 40
    private let barSideMargin: CGFloat = 20

    /// [import] on one side, Edit + Back on the other (mirrored in English).
    /// The import button is a round glass button with the circled-lines icon;
    /// it still opens the import menu (Files / IPA link / Downloads).
    private var topButtonsRow: some View {
        let glyph: Color = T.isDark ? .white : .black
        let size = barControlSize

        let plus = Menu {
            importMenuButtons
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(glyph)
                .frame(width: size, height: size)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .tint(neutralTint)
        .accessibilityLabel(localized("Import", "استيراد"))

        let hasSelection = !selectedKeys.isEmpty
        let trash = Button {
            deleteSelected()
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(glyph.opacity(hasSelection ? 1 : 0.35))
                .frame(width: size, height: size)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(!hasSelection)
        .accessibilityLabel(localized("Delete", "حذف"))

        let edit = Button {
            withAnimation(.easeInOut(duration: 0.2)) { isEditing.toggle() }
        } label: {
            if isEditing {
                Image(systemName: "checkmark")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: size, height: size)
                    .background(Circle().fill(libraryRed))
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 0.8))
                    .contentShape(Circle())
            } else {
                Text(localized("Edit", "تعديل"))
                    .font(T.sans(isArabic ? 16 : 14.5, .bold))
                    .foregroundColor(glyph)
                    .padding(.horizontal, 16)
                    .frame(minWidth: 68)
                    .frame(height: size)
                    .fLiquidGlassPill(in: Capsule())
                    .contentShape(Capsule())
            }
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(isEditing ? localized("Done", "تم") : localized("Edit", "تعديل"))

        // Trash only exists while editing. While something is being imported or
        // downloaded the import button becomes a small progress ring.
        let ring = ImportProgressRing(fraction: importRingFraction, accent: libraryRed, size: size)
        let leading = Group {
            if isEditing {
                trash
            } else if showsImportRing {
                ring
            } else {
                plus
            }
        }

        let back = Button {
            isEditing = false
            searchFocused = false
            router.isPresented = false
        } label: {
            Image(systemName: isArabic ? "chevron.right" : "chevron.left")
                .font(.system(size: 21, weight: .bold))
                .foregroundColor(glyph)
                .frame(width: size, height: size)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(localized("Back", "رجوع"))

        let row = HStack(spacing: 12) {
            if isArabic {
                leading
                Spacer(minLength: 8)
                edit
                back
            } else {
                back
                edit
                Spacer(minLength: 8)
                leading
            }
        }

        // "التوقيع" sits in the exact middle of the bar, between the buttons.
        return ZStack {
            row
            Text(localized("Signing", "التوقيع"))
                .font(T.sans(isArabic ? 16 : 15, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, barSideMargin)
        .padding(.top, 0)
        .padding(.bottom, 10)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var librarySearchBar: some View {
        let icon = Button {
            searchFocused = false
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        let field = ZStack(alignment: isArabic ? .trailing : .leading) {
            if searchText.isEmpty {
                Text(localized("Search", "بحث"))
                    .font(T.sans(16.4, .bold))
                    .foregroundColor(T.isDark ? .white.opacity(0.48) : .black.opacity(0.35))
                    .allowsHitTesting(false)
            }
            TextField("", text: $searchText)
                .font(T.sans(16.4, .bold))
                .foregroundColor(T.ink)
                .multilineTextAlignment(isArabic ? .trailing : .leading)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
        }
        .frame(maxWidth: .infinity)

        return HStack(spacing: 4) {
            if isArabic {
                field
                icon
            } else {
                icon
                field
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 10)
        .frame(height: searchBarHeight)
        .background(Capsule().fill(T.isDark ? Color(white: 0.12) : Color(white: 0.93)))
        .overlay(
            Capsule().stroke(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 1)
        )
        .contentShape(Capsule())
    }

    // MARK: Import progress ring (top bar)

    /// True while a file is being imported, a link is downloading, or an app is
    /// downloading from a source.
    private var showsImportRing: Bool {
        isDownloadingImport || repoStore.activeDownloadID != nil || preflightState == .inspecting
    }

    /// nil = unknown progress (the ring just spins).
    private var importRingFraction: Double? {
        if isDownloadingImport { return importProgress.fraction > 0 ? importProgress.fraction : nil }
        if repoStore.activeDownloadID != nil { return repoStore.downloadFraction > 0 ? repoStore.downloadFraction : nil }
        return nil
    }

    // MARK: Download progress (import from URL)

    private var downloadBanner: some View {
        let fraction = min(max(importProgress.fraction, 0), 1)
        return VStack(spacing: 8) {
            Text(importProgress.fileName)
                .font(T.sans(20, .semibold))
                .foregroundColor(T.ink3)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
            GeometryReader { geo in
                ZStack(alignment: isArabic ? .trailing : .leading) {
                    Capsule().fill(T.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08))
                    Capsule()
                        .fill(libraryRed.opacity(0.85))
                        .frame(width: geo.size.width * CGFloat(fraction))
                }
            }
            .frame(height: 5)
            Text("\(Int((fraction * 100).rounded()))%")
                .font(T.sans(18, .medium))
                .foregroundColor(T.ink3)
                .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 14)
        .animation(.linear(duration: 0.15), value: fraction)
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: Content

    @ViewBuilder
    private var libraryContent: some View {
        let imported = filteredImported
        let signed = filteredSigned
        if importedAppURLs.isEmpty && history.records.isEmpty {
            emptyLibraryState
        } else if imported.isEmpty && signed.isEmpty {
            Text(localized("No apps found.", "لا توجد تطبيقات."))
                .font(T.sans(16, .medium))
                .foregroundColor(T.ink3)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 40)
        } else {
            librarySectionHeader(localized("Signing History", "سجل التوقيع"),
                                 count: imported.count + signed.count)
            if !signed.isEmpty {
                ForEach(signed) { record in
                    SwipeToDeleteRow(
                        deleteTitle: localized("Delete", "حذف"),
                        isEnabled: !isEditing,
                        onDelete: { history.delete(record) }
                    ) {
                        signedRow(record)
                    }
                }
            }
            if !imported.isEmpty {
                ForEach(imported, id: \.path) { url in
                    SwipeToDeleteRow(
                        deleteTitle: localized("Delete", "حذف"),
                        isEnabled: !isEditing,
                        onDelete: { removeImported(url) }
                    ) {
                        importedRow(url)
                    }
                }
            }
        }
    }

    private func librarySectionHeader(_ title: String, count: Int) -> some View {
        HStack {
            Text(title)
                .font(T.sans(25, .bold))
                .foregroundColor(T.ink)
            Spacer()
            Text("\(count)")
                .font(T.sans(15, .bold))
                .foregroundColor(T.ink3)
                .padding(.horizontal, count > 9 ? 8 : 0)
                .frame(minWidth: 22, minHeight: 25)
                .background(Capsule().fill(T.isDark ? Color(white: 0.11) : Color.black.opacity(0.07)))
        }
        .padding(.horizontal, 20)
        .padding(.top, 30)
        .padding(.bottom, 8)
    }

    private var emptyLibraryState: some View {
        VStack(spacing: 10) {
            AnimatedEmptyBox(scale: 0.37)
                .padding(.bottom, 19)
            Text(localized("Start by importing your first IPA file.",
                           "ابدأ عن طريق استيراد ملف IPA الأول الخاص بك."))
                .font(T.sans(14.7, .medium))
                .foregroundColor(T.ink3)
                .multilineTextAlignment(.center)
            Menu {
                importMenuButtons
            } label: {
                Text(localized("Import", "استيراد"))
                    .font(T.sans(isArabic ? 17 : 15, .bold))
                    .foregroundColor(libraryRed)
                    .frame(width: 76, height: 29)
                    .background(Capsule().fill(T.isDark ? Color(white: 0.12) : Color(white: 0.90)))
                    .contentShape(Capsule())
            }
            .tint(neutralTint)
            .padding(.top, 7)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 240)
    }

    // MARK: Rows

    private func rowSubtitle(version: String, detail: String) -> String {
        let parts = [version, detail].filter { !$0.isEmpty }
        if parts.isEmpty { return localized("Imported application", "تطبيق مستورد") }
        return parts.joined(separator: " \u{2022} ")
    }

    private func capsuleButton(_ title: String, filled: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            guard !SwipeGuard.blocking else { return }
            action()
        } label: {
            Text(title)
                .font(T.sans(isArabic ? 18 : 16, .bold))
                .foregroundColor(filled ? .white : libraryRed)
                .lineLimit(1)
                .frame(width: 90, height: 34)
                .background(Capsule().fill(filled
                    ? Color(hex: "66CC66")
                    : (T.isDark ? Color(white: 0.12) : Color(white: 0.90))))
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private func rowSeparator() -> some View {
        Rectangle()
            .fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
            .frame(height: 1)
            // Starts at the text edge (after the tick circle in Edit mode + icon).
            .padding(.leading, 22 + (isEditing ? 42 : 0) + 56 + 18)
            .padding(.trailing, 20)
    }

    private func selectionCircle(_ selected: Bool) -> some View {
        ZStack {
            if selected {
                Circle().fill(libraryRed)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(.black.opacity(0.85))
            } else {
                Circle().stroke(Color(white: 0.55), lineWidth: 2)
            }
        }
        .frame(width: 22, height: 22)
    }

    private func toggleSelection(_ key: String) {
        if selectedKeys.contains(key) { selectedKeys.remove(key) } else { selectedKeys.insert(key) }
    }

    private func deleteSelected() {
        let keys = selectedKeys
        guard !keys.isEmpty else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            for url in importedAppURLs where keys.contains("imp:" + url.path) {
                removeImported(url)
            }
            for record in history.records where keys.contains("sig:" + record.id.uuidString) {
                history.delete(record)
            }
        }
        selectedKeys = []
        if importedAppURLs.isEmpty && history.records.isEmpty { isEditing = false }
    }

    private func importedRow(_ url: URL) -> some View {
        let meta = importedMeta[url.path]
        let metaName = meta?.name ?? ""
        let title = metaName.isEmpty ? url.deletingPathExtension().lastPathComponent : metaName
        let subtitle = rowSubtitle(version: meta?.version ?? "", detail: meta?.bundleId ?? "")
        let key = "imp:" + url.path
        return HStack(spacing: 20) {
            if isEditing {
                selectionCircle(selectedKeys.contains(key))
            }
            Button {
                guard !SwipeGuard.blocking else { return }
                // App details open only from the Sign button.
                if isEditing { toggleSelection(key) }
            } label: {
                HStack(spacing: 18) {
                    ImportedAppIcon(url: meta?.iconURL, size: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(T.sans(18, .bold))
                            .foregroundColor(T.ink)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(T.sans(15, .medium))
                            .foregroundColor(T.ink3)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !isEditing {
                capsuleButton(localized("Sign", "توقيع")) {
                    openEditor(for: url)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) { rowSeparator() }
        .contextMenu {
            Button {
                installImported(url)
            } label: {
                Label("Install", systemImage: "square.and.arrow.down")
            }
            Divider()
            Button {
                removeImported(url)
            } label: {
                Label(localized("Delete", "حذف"), systemImage: "trash")
            }
        }
    }

    private func signedRow(_ record: SigningRecord) -> some View {
        let name = (record.inputName as NSString).deletingPathExtension
        let subtitle = rowSubtitle(version: record.version, detail: record.bundleId)
        let exists = history.fileExists(for: record)
        let key = "sig:" + record.id.uuidString
        return HStack(spacing: 20) {
            if isEditing {
                selectionCircle(selectedKeys.contains(key))
            }
            Button {
                guard !SwipeGuard.blocking else { return }
                if isEditing { toggleSelection(key) } else { activeRecord = record }
            } label: {
                HStack(spacing: 18) {
                    ImportedAppIcon(url: importedMeta[history.outputURL(for: record).path]?.iconURL, size: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name.isEmpty ? record.outputName : name)
                            .font(T.sans(18, .bold))
                            .foregroundColor(T.ink)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(T.sans(15, .medium))
                            .foregroundColor(T.ink3)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !isEditing && exists {
                capsuleButton(localized("Install", "تثبيت"), filled: true) {
                    installRecord(record)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) { rowSeparator() }
        .task(id: record.id) { await loadSignedIcon(record) }
        .contextMenu {
            Button {
                openInstalledApp(record.bundleId)
            } label: {
                Label("Open", systemImage: "app.badge.checkmark")
            }
            if exists {
                Button {
                    installRecord(record)
                } label: {
                    Label("Install", systemImage: "square.and.arrow.down")
                }
                Button {
                    resign(record)
                } label: {
                    Label("Re-sign", systemImage: "signature")
                }
            }
            Divider()
            Button {
                history.delete(record)
            } label: {
                Label(localized("Delete", "حذف"), systemImage: "trash")
            }
        }
    }

    // MARK: Library actions

    /// Reads the icon out of the signed IPA so its row shows the real one.
    private func loadSignedIcon(_ record: SigningRecord) async {
        let ipa = history.outputURL(for: record)
        guard importedMeta[ipa.path] == nil, history.fileExists(for: record) else { return }
        let temporaryDirectory = signer.workDir
        let result = await Task.detached(priority: .utility) {
            IPAPreflightService.inspect(ipa: ipa, temporaryDirectory: temporaryDirectory)
        }.value
        if case .success(let inspection) = result {
            importedMeta[ipa.path] = ImportedAppMeta(name: inspection.appName,
                                                     iconURL: inspection.iconURL,
                                                     version: inspection.shortVersion,
                                                     bundleId: inspection.bundleIdentifier)
        }
    }

    /// Signs an imported IPA with the selected certificate, then installs it.
    private func installImported(_ url: URL) {
        if url.path != ipaURL?.path { stageIPA(url, alreadyStaged: true) }
        Task { await autoSignDownloadedIPAWhenReady() }
    }

    private func resign(_ record: SigningRecord) {
        stageIPA(history.outputURL(for: record))
        if ipaURL != nil { showAppEditor = true }
    }

    /// Opens another app by bundle ID (private API, fine for sideloaded builds).
    private func openInstalledApp(_ bundleID: String) {
        guard let type = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
              let workspace = type.perform(NSSelectorFromString("defaultWorkspace"))?
                .takeUnretainedValue() as? NSObject else { return }
        let open = NSSelectorFromString("openApplicationWithBundleID:")
        guard workspace.responds(to: open) else { return }
        _ = workspace.perform(open, with: bundleID)
    }

    private func openEditor(for url: URL) {
        // Imported files are already inside iStore storage, so reuse them
        // directly instead of copying the file onto itself.
        if url.path != ipaURL?.path { stageIPA(url, alreadyStaged: true) }
        showAppEditor = true
    }

    private func removeImported(_ url: URL) {
        importedAppURLs.removeAll { $0.path == url.path }
        importedMeta[url.path] = nil
        if ipaURL?.path == url.path {
            ipaURL = nil
            preflightState = .idle
            appDisplayName = ""
            bundleId = ""
            appVersion = ""
            selectedIconURL = nil
        }
        // Only delete copies that live in iStore's own staging folder.
        if url.path.hasPrefix(signer.workDir.path) || url.path.hasPrefix(Self.importsDir.path) {
            try? FileManager.default.removeItem(at: url)
        }
        if importedAppURLs.isEmpty && history.records.isEmpty { isEditing = false }
    }

    private func installRecord(_ record: SigningRecord) {
        let ipa = history.outputURL(for: record)
        let meta = importedMeta[ipa.path]
        let fallback = (record.inputName as NSString).deletingPathExtension
        install.install(ipa: ipa,
                        bundleId: record.bundleId,
                        version: record.version,
                        title: meta?.name ?? fallback,
                        iconURL: meta?.iconURL)
    }

    /// Claims one completed repository download, stages it for signing, and
    /// starts the automatic signing path. Clearing `pendingIPA` happens first
    /// so a tab change cannot trigger duplicate work for the same file.
    @MainActor
    private func receiveDownloadedRepositoryIPA(_ pendingIPA: URL) async {
        guard repoStore.pendingIPA == pendingIPA else { return }

        let downloadedAppID = repoStore.pendingAppID
        let downloadedAppName = repoStore.pendingAppName
        let installAsAdditionalCopy = repoStore.pendingInstallAsAdditionalCopy
        let customName = repoStore.pendingCustomName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let customBundleID = repoStore.pendingCustomBundleID?.trimmingCharacters(in: .whitespacesAndNewlines)
        let customIconURL = repoStore.pendingCustomIconURL
        repoStore.pendingIPA = nil
        repoStore.pendingAppID = nil
        repoStore.pendingAppName = nil
        repoStore.pendingInstallAsAdditionalCopy = false
        repoStore.pendingCustomName = nil
        repoStore.pendingCustomBundleID = nil
        repoStore.pendingCustomIconURL = nil

        automaticCustomIconURL = customIconURL
        automaticInstallAppID = downloadedAppID
        automaticInstallAsAdditionalCopy = installAsAdditionalCopy
        automaticCustomBundleID = (customBundleID?.isEmpty ?? true) ? nil : customBundleID
        // The repository download is already inside iStore's persistent
        // download directory. Reuse it directly instead of copying a large
        // IPA synchronously on MainActor before signing.
        stageIPA(pendingIPA, fallbackToSource: true, alreadyStaged: true)

        guard ipaURL != nil else {
            let message = localized(
                "The downloaded IPA could not be prepared for signing.",
                "تعذر تجهيز ملف IPA الذي تم تنزيله للتوقيع."
            )
            repoStore.completeInstallAttempt(downloadedAppID, error: message)
            automaticInstallAppID = nil
            automaticInstallAsAdditionalCopy = false
            return
        }

        if let downloadedAppName, !downloadedAppName.isEmpty {
            appDisplayName = downloadedAppName
        }

        if installAsAdditionalCopy {
            if let customName, !customName.isEmpty {
                // Name typed by the user in the Customize sheet.
                appDisplayName = customName
            } else if let downloadedAppName, !downloadedAppName.isEmpty {
                // Keep a stable per-app counter so every generated copy has a
                // distinct visible name: App 2, App 3, App 4, and so on.
                let copyNumber = nextRepeatDisplayNumber(for: downloadedAppID)
                appDisplayName = "\(downloadedAppName) \(copyNumber)"
            }
        }

        // GET is a silent install flow: close only any editor left from a
        // previous manual import. Keep the storefront visible while signing
        // and handing the IPA to iOS.
        showAppEditor = false
        await autoSignDownloadedIPAWhenReady()
    }

    private func nextRepeatDisplayNumber(for appID: String?) -> Int {
        guard let appID, !appID.isEmpty else { return 2 }
        let key = "repo.repeat.displayNumber.\(appID)"
        let next = max(UserDefaults.standard.integer(forKey: key) + 1, 2)
        UserDefaults.standard.set(next, forKey: key)
        return next
    }

    private func additionalCopyIdentifier(from original: String) -> String? {
        let base = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return nil }
        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(6).lowercased()
        let prefix = String(base.prefix(230)).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let candidate = "\(prefix).copy\(token)"
        return candidate.count <= 255 ? candidate : nil
    }

    // MARK: - Sign tab (import rows + apps)

    private var importRows: some View {
        VStack(spacing: 0) {
            Button {
                showIPAImporter = true
            } label: {
                importRow(localized("Import from Files", "استيراد من الملفات"))
            }
            Rectangle()
                .fill(T.rule)
                .frame(height: AppStroke.hairline)
                .padding(.leading, 16)
            NavigationLink {
                ImportURLScreen(urlText: $importURLText) {
                    importFromURL()
                }
                .toolbar(.hidden, for: .navigationBar)
            } label: {
                importRow(localized("Import from URL", "استيراد من رابط"))
            }
        }
        .buttonStyle(GlassTactileButtonStyle())
        .glassSurface(.card, cornerRadius: 22)
        .padding(.horizontal, T.pad)
    }

    private func importRow(_ title: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(T.sans(17, .semibold))
                .foregroundColor(T.ink)
            Spacer(minLength: 8)
            Image(systemName: "chevron.forward")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(T.ink3)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private func importedAppRow(_ url: URL) -> some View {
        let isActive = url.path == ipaURL?.path
        let title = isActive && !appDisplayName.isEmpty
            ? appDisplayName
            : url.deletingPathExtension().lastPathComponent
        return Button {
            if url.path != ipaURL?.path { stageIPA(url) }
            showAppEditor = true
        } label: {
            HStack(spacing: 12) {
                ImportedAppIcon(url: importedMeta[url.path]?.iconURL, size: 40)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(T.sans(20, .bold))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(localized("Imported application", "تطبيق مستورد"))
                        .font(T.sans(17, .semibold))
                        .foregroundColor(T.ink3)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.forward")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(T.ink3)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private var appsSection: some View {
        VStack(spacing: 16) {
            HStack(spacing: 14) {
                Rectangle().fill(T.rule).frame(height: 1)
                Text(localized("Apps", "التطبيقات"))
                    .font(T.sans(17, .semibold))
                    .foregroundColor(T.ink3)
                Rectangle().fill(T.rule).frame(height: 1)
            }

            if isDownloadingImport {
                HStack(spacing: 12) {
                    ProgressView()
                    Text(localized("Downloading…", "جارٍ التنزيل…"))
                        .font(T.sans(16, .medium))
                        .foregroundColor(T.ink3)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(height: 50)
                .glassSurface(.card, cornerRadius: 22)
            }

            if importedAppURLs.isEmpty && !isDownloadingImport {
                HStack(spacing: 12) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(T.ink3)
                    Text(localized("Import an app to start", "استورد تطبيقًا للبدء"))
                        .font(T.sans(17, .medium))
                        .foregroundColor(T.ink3)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(height: 50)
                .frame(maxWidth: .infinity)
                .glassSurface(.card, cornerRadius: 22)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(importedAppURLs.enumerated()), id: \.element.path) { index, url in
                        importedAppRow(url)
                        if index < importedAppURLs.count - 1 {
                            Rectangle()
                                .fill(T.rule)
                                .frame(height: AppStroke.hairline)
                                .padding(.leading, 16)
                        }
                    }
                }
                .glassSurface(.card, cornerRadius: 26)
            }

            if case .failed(let message) = preflightState, ipaURL == nil {
                Text(message)
                    .font(T.mono(10))
                    .foregroundColor(T.bad)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 26)
    }

    // MARK: - Import

    private var importSection: some View {
        Button {
            showImportSheet = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(T.isDark ? .white : T.ink)
                    .frame(width: 40, height: 40)
                    .fClearGlass(in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Text(localized("Import Application", "استيراد تطبيق"))
                    .font(T.sans(17, .bold))
                    .foregroundColor(T.isDark ? .white : T.ink)
                Spacer()
            }
            .foregroundColor(T.ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 66)
            .contentShape(Rectangle())
            .glassSurface(.button, cornerRadius: 18)
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(T.rule, lineWidth: AppStroke.hairline)
            }
        }
        .buttonStyle(GlassTactileButtonStyle())
        .contentShape(Rectangle())
        .frame(maxWidth: .infinity)
        .padding(.horizontal, T.pad)
        .padding(.top, 24)
    }

    private var certificateSection: some View {
        Button {
            showCertSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "key.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(T.isDark ? .white : T.ink)
                    .frame(width: 40, height: 40)
                    .fClearGlass(in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(certStore.selected == nil
                         ? localized("Import Certificate", "استيراد شهادة")
                         : localized("Certificate", "الشهادة"))
                        .font(T.sans(17, .bold))
                        .foregroundColor(T.isDark ? .white : T.ink)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 66)
            .contentShape(Rectangle())
            .foregroundColor(T.ink)
            .glassSurface(.button, cornerRadius: 18)
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(T.rule, lineWidth: AppStroke.hairline)
            }
        }
        .buttonStyle(GlassTactileButtonStyle())
        .frame(maxWidth: .infinity)
        .padding(.horizontal, T.pad)
        .padding(.top, 14)
    }

    private var yourApplicationsSection: some View {
        GlassSection("Your Application") {
            if importedAppURLs.isEmpty {
                emptyMainState(icon: "square.and.arrow.down", text: "Import an application to get started")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(importedAppURLs.enumerated()), id: \.element.path) { index, url in
                        Button {
                            if url.path != ipaURL?.path { stageIPA(url) }
                            showAppEditor = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "app.fill")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(T.accent2)
                                    .frame(width: 40, height: 40)
                                    .fClearGlass(in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(url.path == ipaURL?.path && !appDisplayName.isEmpty ? appDisplayName : url.deletingPathExtension().lastPathComponent)
                                        .font(T.sans(15, .medium))
                                        .foregroundColor(T.ink)
                                        .lineLimit(1)
                                    Text(url.path == ipaURL?.path ? "Ready to edit and sign" : "Imported application")
                                        .font(T.mono(9))
                                        .foregroundColor(T.ink3)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(GlassTactileButtonStyle())
                        if index < importedAppURLs.count - 1 { GlassRowDivider() }
                    }
                }
            }
        }
    }

    private var libraryPreviewSection: some View {
        GlassSection("Library") {
            if history.records.isEmpty {
                emptyMainState(icon: "shippingbox", text: "Signed applications will appear here")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(history.records.prefix(3).enumerated()), id: \.element.id) { index, record in
                        Button { showLibrary = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "app.fill")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(T.accent2)
                                    .frame(width: 40, height: 40)
                                    .fClearGlass(in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(record.outputName)
                                        .font(T.mono(12, .medium))
                                        .foregroundColor(T.ink)
                                        .lineLimit(1)
                                    Text(record.bundleId)
                                        .font(T.mono(9))
                                        .foregroundColor(T.ink3)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(record.installState.rawValue)
                                    .font(T.mono(9, .semibold))
                                    .foregroundColor(T.accent)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(GlassTactileButtonStyle())
                        if index < min(history.records.count, 3) - 1 { GlassRowDivider() }
                    }
                }
            }
        }
    }

    private func localized(_ english: String, _ arabic: String) -> String {
        AppLanguage.usesArabicScript(languageCode) ? arabic : english
    }

    private func presentAfterImportDismiss(_ action: @escaping () -> Void) {
        showImportSheet = false
        // Wait for the sheet dismissal transaction to finish before presenting
        // a file importer or another sheet. Presenting both in the same frame
        // makes iOS ignore the second presentation.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            action()
        }
    }

    private func emptyMainState(icon: String, text: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .foregroundColor(T.ink3)
            Text(LocalizedStringKey(text))
                .font(T.sans(13, .medium))
                .foregroundColor(T.ink3)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
    }

    private func importButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(LocalizedStringKey(title))
                    .font(T.sans(15, .semibold))
            }
            .foregroundColor(T.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
                        .glassSurface(.button, cornerRadius: 16)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous)

                    .stroke(T.rule, lineWidth: AppStroke.hairline)
            }
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private func importedAppCard(url: URL) -> some View {
        Button {
            showAppEditor = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "app.fill")
                    .font(.system(size: 25, weight: .medium))
                    .foregroundColor(T.accent2)
                    .frame(width: 58, height: 58)
                    .glassSurface(.button, cornerRadius: 15)

                VStack(alignment: .leading, spacing: 5) {
                    Text(appDisplayName.isEmpty ? url.deletingPathExtension().lastPathComponent : appDisplayName)
                        .font(T.sans(16, .semibold))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
                    if case .ready(let inspection) = preflightState {
                        Text(inspection.bundleIdentifier)
                            .font(T.mono(10))
                            .foregroundColor(T.ink3)
                            .lineLimit(1)
                    } else if case .inspecting = preflightState {
                        Text("Reading app details…")
                            .font(T.mono(10))
                            .foregroundColor(T.ink3)
                    } else {
                        Text("Tap to edit and sign")
                            .font(T.mono(10))
                            .foregroundColor(T.ink3)
                    }
                }

                Spacer(minLength: 8)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(.card, cornerRadius: 18)
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(T.rule, lineWidth: AppStroke.hairline)
            }
        }
        .buttonStyle(GlassTactileButtonStyle())
        .padding(.horizontal, T.pad)
        .padding(.top, 18)
    }

    // MARK: - Workspace

    private var workspaceSection: some View {
        VStack(spacing: 14) {
            automaticInstallStatus

            GlassSecondaryButton(label: localized("Sources", "المصادر"), systemImage: "square.stack.3d.up") {
                showSources = true
            }
            GlassSecondaryButton(label: localized("Library", "المكتبة"), systemImage: "clock.arrow.circlepath") {
                showLibrary = true
            }
            GlassSecondaryButton(
                label: isCleaningFiles
                    ? localized("Cleaning…", "جارٍ التنظيف…")
                    : localized("Clean", "تنضيف"),
                systemImage: isCleaningFiles ? "hourglass" : "trash.slash"
            ) {
                guard !isCleaningFiles else { return }
                showCleanupConfirmation = true
            }
            .disabled(isCleaningFiles || isUpdatingSources)
            GlassSecondaryButton(
                label: isUpdatingSources
                    ? localized("Updating…", "جارٍ التحديث…")
                    : localized("Updates", "التحديثات"),
                systemImage: isUpdatingSources ? "hourglass" : "arrow.clockwise"
            ) {
                showUpdates = true
                updateSources()
            }
            .disabled(isCleaningFiles || isUpdatingSources)
            if let cleanupMessage {
                Text(cleanupMessage)
                    .font(T.mono(10))
                    .foregroundColor(T.good)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 14)
    }

    private func cleanFilesAndLibrary() {
        isCleaningFiles = true
        cleanupMessage = nil
        history.deleteAllSignedApps()
        signedIPA = nil
        signedBundleId = ""
        lastRecordID = nil
        signer.phase = .idle
        CleanupManager.shared.cleanNow { [self] in
            isCleaningFiles = false
            cleanupMessage = localized("Files and signed library cleaned.", "تم تنضيف الملفات ومكتبة التطبيقات الموقعة.")
        }
    }

    private func updateSources() {
        guard !isUpdatingSources else { return }
        isUpdatingSources = true
        cleanupMessage = nil
        Task { @MainActor in
            let repositories = repoStore.repositories
            await withTaskGroup(of: Void.self) { group in
                for repository in repositories {
                    group.addTask {
                        await repoStore.refresh(repository)
                    }
                }
            }
            isUpdatingSources = false
            cleanupMessage = localized("Apps updated.", "تم تحديث التطبيقات.")
        }
    }

    @ViewBuilder
    private var automaticInstallStatus: some View {
        switch signer.phase {
        case .signing:
            HStack(spacing: 10) {
                ProgressView()
                    .tint(T.accent)
                Text(localized("Signing and preparing the iOS install…", "جارِ توقيع التطبيق وتجهيز التثبيت على iOS…"))
                    .font(T.sans(13, .semibold))
                    .foregroundColor(T.ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .glassSurface(.card, cornerRadius: 16)

        case .failed(let message):
            errorCard(message)
                .padding(.horizontal, 2)

        case .done(let message):
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(T.good)
                Text(message)
                    .font(T.sans(13, .semibold))
                    .foregroundColor(T.ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .glassSurface(.card, cornerRadius: 16)

        case .idle:
            EmptyView()
        }
    }

    // MARK: - Input

    private var inputSection: some View {
        GlassSection("Input") {
            GlassFileRow(icon: "doc.zipper", label: "IPA", file: ipaURL) { showIPAImporter = true }
            GlassRowDivider()
            certificateRow
            GlassRowDivider()
            profileRow
            GlassRowDivider()
            if let cert = certStore.selected, certStore.savedPassword(for: cert) != nil {
                GlassRow(label: "P12 password") {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10))
                            .foregroundColor(T.accent2)
                        GlassStatusPill(text: "Keychain", color: T.accent)
                    }
                }
            } else {
                GlassInputRow(icon: "lock.fill", label: "P12 password", placeholder: "Required", text: $password, isSecure: true)
            }
        }
    }

    private var certificateRow: some View {
        Button {
            showCertSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "key.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(T.accent2)
                    .frame(width: 40, height: 40)
                    .fClearGlass(in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Text(localized("Certificate", "الشهادة"))
                    .font(T.sans(15, .medium))
                    .foregroundColor(T.ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let cert = certStore.selected {
                    let expiry = P12Inspector.expiry(cert.notAfter, languageCode: languageCode)
                    GlassStatusPill(text: expiry.text, color: expiry.tone.color(in: T))
                    Text(localized("Certificate", "الشهادة"))
                        .font(T.mono(12))
                        .foregroundColor(T.ink2)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 130, alignment: .trailing)
                } else {
                    Text(localized("Choose…", "اختيار…"))
                        .font(T.sans(13, .medium))
                        .foregroundColor(T.ink3)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private var profileRow: some View {
        Button {
            showProfileSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(T.accent2)
                    .frame(width: 40, height: 40)
                    .fClearGlass(in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Text(localized("Profile (.mobileprovision)", "ملف الحماية (.mobileprovision)"))
                    .font(T.sans(15, .medium))
                    .foregroundColor(T.ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let profile = profileStore.selected {
                    let expiry = P12Inspector.expiry(profile.notAfter, languageCode: languageCode)
                    GlassStatusPill(text: expiry.text, color: expiry.tone.color(in: T))
                    Text(profile.displayName)
                        .font(T.mono(12))
                        .foregroundColor(T.ink2)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 130, alignment: .trailing)
                } else {
                    Text(localized("Choose…", "اختيار…"))
                        .font(T.sans(13, .medium))
                        .foregroundColor(T.ink3)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    // MARK: - Options

    private var optionsSection: some View {
        GlassSection("Options") {
            GlassInputRow(icon: "curlybraces", label: "New bundle ID", placeholder: "Optional", text: $bundleId)
            GlassRowDivider()
            GlassToggleRow(label: "Remove app extensions", isOn: $removeExtensions)
            GlassRowDivider()
            GlassToggleRow(label: "Enable Files import / sharing", isOn: $enableDocuments)
        }
    }

    // MARK: - Sign CTA

    private var signButton: some View {
        let signing = signer.phase == .signing
        return Button(action: { sign() }) {
            HStack(spacing: 8) {
                if signing {
                    ProgressView()
                        .tint(.white)
                    Text("Signing…").font(T.sans(15, .semibold))
                } else {
                    Image(systemName: "signature")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Sign IPA").font(T.sans(15, .semibold))
                }
            }
            .foregroundColor(T.isDark ? .white : T.ink)
            .padding(.horizontal, 16)
            .frame(height: 52)
            .frame(maxWidth: .infinity)
            .glassSurface(.button)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(T.rule2, lineWidth: AppStroke.hairline)
            }
            .shimmer(isActive: signing)
            .opacity(!canSign || signing ? 0.45 : 1)
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(!canSign || signing)
        .padding(.horizontal, T.pad)
        .padding(.top, 28)
    }

    // MARK: - Error

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Rectangle()
                .fill(T.bad)
                .frame(width: 2)
                .frame(maxHeight: .infinity)
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundColor(T.bad)
                .padding(.top, 1)
            Text(message)
                .font(T.mono(11))
                .foregroundColor(T.ink2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .fGlass(cornerRadius: 14)
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(T.bad.opacity(0.35), lineWidth: AppStroke.hairline)
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 24)
    }

    // MARK: - Result

    private func resultSection(_ signedIPA: URL) -> some View {
        GlassSection("Result") {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    GlassStatusPill(text: "Signed", color: T.good)
                    Text(signedIPA.lastPathComponent)
                        .font(T.mono(12))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                GlassRowDivider()

                GlassRow(label: "Bundle ID") {
                    Text(signedBundleId)
                        .font(T.mono(12))
                        .foregroundColor(T.ink2)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                if !install.installStatus.isEmpty {
                    GlassRowDivider()
                    HStack(spacing: 8) {
                        Image(systemName: "iphone")
                            .font(.system(size: 11))
                            .foregroundColor(T.accent2)
                        Text(install.installStatus)
                            .font(T.mono(10))
                            .foregroundColor(T.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                }

                GlassRowDivider()

	                VStack(spacing: T.gap) {
	                    GlassPrimaryButton(label: "Install on Device", systemImage: "arrow.down.app") {
	                        startInstall()
	                    }
	                    if install.installServer != nil {
	                        GlassSecondaryButton(label: "Retry via Safari", systemImage: "safari") {
	                            install.openInstallPage()
	                        }
	                    }
	                    GlassSecondaryButton(label: "Share / Save signed IPA", systemImage: "square.and.arrow.up") {
	                        showShare = true
                    }
                }
                .padding(16)
            }
        }
    }

    // MARK: - Import URL

    private func importFromURL() {
        guard let url = IPALinkResolver.normalize(importURLText), !isDownloadingImport else { return }

        // The banner is shown while the link is being resolved too (a GitHub
        // project link is first turned into its IPA file).
        isDownloadingImport = true
        importProgress.fileName = url.host ?? "IPA"
        importProgress.fraction = 0

        Task { @MainActor in
            do {
                switch try await IPALinkResolver.resolve(url) {
                case .direct(let file):
                    await downloadIPA(from: file.url, fileName: file.name)
                case .choices(let files):
                    isDownloadingImport = false
                    ipaChoices = files
                }
            } catch {
                isDownloadingImport = false
                TopBannerCenter.shared.show(importLinkMessage(for: error))
            }
        }
    }

    private func importLinkMessage(for error: Error) -> String {
        switch error as? IPALinkError {
        case .invalidURL:
            return localized("Enter a valid URL.", "أدخل رابطًا صحيحًا.")
        case .noIPAFound:
            return localized("No IPA file was found at this link.", "لم يتم العثور على ملف IPA في هذا الرابط.")
        case .rateLimited:
            return localized("GitHub is limiting requests. Try again in a few minutes.",
                             "GitHub يحدّ الطلبات حاليًا. حاول بعد دقائق.")
        case .notFound:
            return localized("Project not found or it is private.", "المشروع غير موجود أو خاص.")
        case nil:
            return localized("Could not download the IPA from this URL.",
                             "تعذر تنزيل ملف IPA من هذا الرابط.")
        }
    }

    /// Downloads one IPA file (with progress) and adds it to the imported list.
    private func downloadIPA(from url: URL, fileName: String) async {
        isDownloadingImport = true
        importProgress.fileName = fileName
        importProgress.fraction = 0
        defer { isDownloadingImport = false }

        let progressModel = importProgress
        let downloader = ImportDownloader()
        do {
            let (downloaded, response) = try await downloader.download(from: url) { fraction in
                // The download fills 0–90%, preparing the app fills the rest.
                Task { @MainActor in
                    progressModel.fraction = max(progressModel.fraction, fraction * 0.9)
                }
            }
            if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                try? FileManager.default.removeItem(at: downloaded)
                throw URLError(.badServerResponse)
            }
            await importIPA(downloaded, as: fileName)
            try? FileManager.default.removeItem(at: downloaded)
        } catch {
            TopBannerCenter.shared.show(importLinkMessage(for: error))
        }
    }

    // MARK: - Import from the share sheet

    /// Imports an IPA opened from another app without leaving the current screen.
    private func importSharedIPA(_ url: URL) {
        guard url.isFileURL, url.pathExtension.lowercased() == "ipa" else { return }
        Task { @MainActor in
            // One import at a time: wait for the running one to finish.
            while isDownloadingImport {
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            isDownloadingImport = true
            isSharedImport = true
            importProgress.fileName = url.lastPathComponent
            importProgress.fraction = 0.01
            await importIPA(url)
            isSharedImport = false
            sharedImportFailed = !importedAppURLs.contains { $0.lastPathComponent == url.lastPathComponent }
            // iOS leaves a copy in Documents/Inbox; it isn't needed any more.
            if url.deletingLastPathComponent().lastPathComponent == "Inbox" {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    /// Puts the previously imported apps back in the list after a relaunch.
    @MainActor
    private func restoreImports() async {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: Self.importsDir.path)) ?? []
        let temporaryDirectory = signer.workDir
        for name in names.sorted() where !name.hasPrefix(".") {
            let url = Self.importsDir.appendingPathComponent(name)
            if !importedAppURLs.contains(where: { $0.path == url.path }) {
                importedAppURLs.append(url)
            }
            let result = await Task.detached(priority: .utility) {
                IPAPreflightService.inspect(ipa: url, temporaryDirectory: temporaryDirectory)
            }.value
            if case .success(let inspection) = result {
                importedMeta[url.path] = ImportedAppMeta(name: inspection.appName,
                                                         iconURL: inspection.iconURL,
                                                         version: inspection.shortVersion,
                                                         bundleId: inspection.bundleIdentifier)
            }
        }
    }

    // MARK: - Import with counter

    private func startImport(_ source: URL) {
        guard !isDownloadingImport else { return }
        isDownloadingImport = true
        importProgress.fileName = source.lastPathComponent
        importProgress.fraction = 0.01
        Task { @MainActor in await importIPA(source) }
    }

    /// Copies and inspects the IPA while the ring counts up. The app is added
    /// to the list only after the counter reaches 100%.
    @MainActor
    private func importIPA(_ source: URL, as stagedName: String? = nil) async {
        defer { isDownloadingImport = false }

        let progressModel = importProgress
        // iOS reports no progress for copying / unzipping, so the counter
        // advances smoothly and waits at 95% until the work is really done.
        let ticker = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 50_000_000)
                if Task.isCancelled { break }
                let f = progressModel.fraction
                if f < 0.95 {
                    progressModel.fraction = min(f + max((0.95 - f) * 0.04, 0.002), 0.95)
                }
            }
        }
        defer { ticker.cancel() }

        let destination = Self.importsDir.appendingPathComponent(stagedName ?? source.lastPathComponent)
        let copyTask = Task.detached(priority: .userInitiated) { () -> Bool in
            let scoped = source.startAccessingSecurityScopedResource()
            defer { if scoped { source.stopAccessingSecurityScopedResource() } }
            if source.standardizedFileURL == destination.standardizedFileURL { return true }
            try? FileManager.default.removeItem(at: destination)
            // Coordinated read: a shared file may still be in another app
            // or in iCloud, and this makes iOS fetch it first.
            var copied = false
            var coordinationError: NSError?
            NSFileCoordinator().coordinate(readingItemAt: source, options: [],
                                           error: &coordinationError) { readable in
                copied = (try? FileManager.default.copyItem(at: readable, to: destination)) != nil
            }
            return copied
        }
        guard await copyTask.value else {
            TopBannerCenter.shared.show(localized("The IPA could not be imported.",
                                                  "تعذر استيراد ملف IPA."))
            return
        }

        let temporaryDirectory = signer.workDir
        let inspectTask = Task.detached(priority: .userInitiated) {
            IPAPreflightService.inspect(ipa: destination,
                                        temporaryDirectory: temporaryDirectory)
        }
        let result = await inspectTask.value

        // Finish the count up to 100%.
        ticker.cancel()
        while progressModel.fraction < 1 {
            progressModel.fraction = min(progressModel.fraction + 0.02, 1)
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try? await Task.sleep(nanoseconds: 300_000_000)

        // Now show the app.
        ipaURL = destination
        appDisplayName = ""
        bundleId = ""
        appVersion = ""
        selectedIconURL = nil
        signedIPA = nil
        signer.phase = .idle

        switch result {
        case .success(let inspection):
            importedMeta[destination.path] = ImportedAppMeta(name: inspection.appName,
                                                             iconURL: inspection.iconURL,
                                                             version: inspection.shortVersion,
                                                             bundleId: inspection.bundleIdentifier)
            appDisplayName = inspection.appName
            selectedIconURL = inspection.iconURL
            bundleId = inspection.bundleIdentifier
            appVersion = inspection.shortVersion
            preflightState = .ready(inspection)
        case .failure(let error):
            preflightState = .failed(error.localizedDescription)
        }

        withAnimation(.easeInOut(duration: 0.25)) {
            if !importedAppURLs.contains(where: { $0.path == destination.path }) {
                importedAppURLs.append(destination)
            }
        }
    }

    // MARK: - Logic

    private func stageIPA(_ source: URL,
                          as stagedName: String? = nil,
                          fallbackToSource: Bool = false,
                          alreadyStaged: Bool = false) {
        let localURL = alreadyStaged
            ? source
            : (signer.stage(source, as: stagedName) ?? (fallbackToSource ? source : nil))
        guard let localURL else {
            ipaURL = nil
            preflightState = .failed("The IPA could not be copied into iStore storage.")
            return
        }

        ipaURL = localURL
        if !importedAppURLs.contains(where: { $0.path == localURL.path }) {
            importedAppURLs.append(localURL)
        }
        appDisplayName = ""
        bundleId = ""
        appVersion = ""
        selectedIconURL = nil
        signedIPA = nil
        signer.phase = .idle
        preflightState = .inspecting
        let temporaryDirectory = signer.workDir

        Task.detached(priority: .userInitiated) {
            let result = IPAPreflightService.inspect(ipa: localURL,
                                                      temporaryDirectory: temporaryDirectory)
            await MainActor.run {
                if case .success(let inspection) = result {
                    importedMeta[localURL.path] = ImportedAppMeta(name: inspection.appName,
                                                                  iconURL: inspection.iconURL,
                                                                  version: inspection.shortVersion,
                                                                  bundleId: inspection.bundleIdentifier)
                }
                guard ipaURL == localURL else { return }
                switch result {
                case .success(let inspection):
                    if appDisplayName.isEmpty { appDisplayName = inspection.appName }
                    if selectedIconURL == nil, let iconURL = inspection.iconURL {
                        selectedIconURL = iconURL
                    }
                    if bundleId.isEmpty { bundleId = inspection.bundleIdentifier }
                    if appVersion.isEmpty { appVersion = inspection.shortVersion }
                    preflightState = .ready(inspection)
                case .failure(let error):
                    preflightState = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func stageDylibs(_ sources: [URL]) {
        for source in sources {
            guard let staged = signer.stage(source, as: source.lastPathComponent) else { continue }
            if !dylibURLs.contains(where: { $0.lastPathComponent == staged.lastPathComponent }) {
                dylibURLs.append(staged)
            }
        }
    }

    private var effectivePassword: String? {
        if let cert = certStore.selected, let saved = certStore.savedPassword(for: cert) {
            return saved
        }
        return password.isEmpty ? nil : password
    }

    private var isSigningConfigurationValid: Bool {
        guard let certificateExpiry = certStore.selected?.notAfter,
              let profileExpiry = profileStore.selected?.notAfter else { return false }
        return certificateExpiry > .now && profileExpiry > .now
    }

    private var canSign: Bool {
        ipaURL != nil &&
        certStore.selected != nil &&
        profileStore.selected != nil &&
        effectivePassword != nil &&
        isSigningConfigurationValid
    }

    private func autoSignDownloadedIPAWhenReady() async {
        // Preflight runs off the main actor. Wait for its result instead of
        // guessing with a fixed delay, otherwise signing can start with an
        // empty bundle ID or display name on slower devices.
        for _ in 0..<600 {
            switch preflightState {
            case .ready:
                autoSignDownloadedIPA()
                return
            case .failed(let message):
                repoStore.completeInstallAttempt(automaticInstallAppID, error: message)
                automaticInstallAppID = nil
                automaticInstallAsAdditionalCopy = false
                signer.phase = .failed(message)
                return
            case .idle, .inspecting:
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        let message = localized(
            "IPA inspection timed out. Please try the download again.",
            "انتهت مهلة فحص IPA. حاول تنزيل التطبيق مرة ثانية."
        )
        repoStore.completeInstallAttempt(automaticInstallAppID, error: message)
        automaticInstallAppID = nil
        automaticInstallAsAdditionalCopy = false
        signer.phase = .failed(message)
    }

    private func autoSignDownloadedIPA() {
        // Never expose the manual editor during an automatic GET install.
        showAppEditor = false
        guard ipaURL != nil,
              certStore.selected != nil,
              profileStore.selected != nil,
              effectivePassword != nil else {
            let message = localized(
                "Add a valid certificate, provisioning profile, and P12 password before using GET.",
                "أضف شهادة صالحة وملف حماية وكلمة مرور P12 قبل استخدام زر GET."
            )
            repoStore.completeInstallAttempt(automaticInstallAppID, error: message)
            automaticInstallAppID = nil
            automaticInstallAsAdditionalCopy = false
            signer.phase = .failed(message)
            return
        }
        if automaticInstallAsAdditionalCopy, let custom = automaticCustomBundleID, !custom.isEmpty {
            // Bundle ID typed by the user in the Customize sheet.
            bundleId = custom
            automaticCustomBundleID = nil
        } else if automaticInstallAsAdditionalCopy {
            guard let copyIdentifier = additionalCopyIdentifier(from: bundleId) else {
                let message = localized(
                    "Could not create a valid identifier for the additional copy.",
                    "تعذر إنشاء معرّف صالح للنسخة الثانية."
                )
                repoStore.completeInstallAttempt(automaticInstallAppID, error: message)
                automaticInstallAppID = nil
                automaticInstallAsAdditionalCopy = false
                signer.phase = .failed(message)
                return
            }
            // Do not reject a profile based on a local entitlement heuristic.
            // zsign loads the exact profile/certificate pair and returns the
            // authoritative signing error if this generated ID is not allowed.
            bundleId = copyIdentifier
        }
        if let customIcon = automaticCustomIconURL {
            // Icon picked from the photo library in the Customize App sheet.
            selectedIconURL = customIcon
            automaticCustomIconURL = nil
        }
        sign(installAfter: true)
    }

    private func sign(installAfter: Bool = true) {
        guard let ipa = ipaURL,
              let cert = certStore.selected,
              let pw = effectivePassword,
              let profile = profileStore.selected else {
            let message = localized(
                "Add a valid certificate, provisioning profile, and P12 password before using GET.",
                "أضف شهادة صالحة وملف حماية وكلمة مرور P12 قبل استخدام زر GET."
            )
            repoStore.completeInstallAttempt(automaticInstallAppID, error: message)
            automaticInstallAppID = nil
            automaticInstallAsAdditionalCopy = false
            signer.phase = .failed(message)
            return
        }
        let p12 = certStore.fileURL(for: cert)
        let profileFile = profileStore.fileURL(for: profile)
        let certCN = cert.commonName

        signer.phase = .signing
	        signedIPA = nil
	        lastRecordID = nil
	        install.installStatus = ""
	        install.installServer?.stop()
	        install.installServer = nil
        // Stay alive while signing when an install follows.
        if installAfter {
            InstallKeepAlive.shared.start()
        } else {
            InstallKeepAlive.shared.stop()
        }
        // Every install attempt gets a fresh output path. Reusing the first
        // signed IPA can make a second install fail after the app was deleted.
        let attemptID = UUID().uuidString.prefix(8)
        let outName = ipa.deletingPathExtension().lastPathComponent + "-signed-\(attemptID).ipa"
        let output = history.signedDir.appendingPathComponent(outName)
        let tempDir = signer.tempDir
        let bid = bundleId.trimmingCharacters(in: .whitespaces)
        let rmExt = removeExtensions
        let enDocs = enableDocuments
        let selectedDylibs = dylibURLs
        let injectExt = injectIntoExtensions
        let injPath = injectionPath
        let injFolder = injectionFolder
        let shouldInstall = installAfter

        Task.detached(priority: .userInitiated) {
            let signingIPA: URL
            var preparedIPA: URL?
            if !selectedDylibs.isEmpty {
                let prepared = tempDir.appendingPathComponent("fs-injected-\(UUID().uuidString).ipa")
                switch DylibInjectionService.prepare(ipa: ipa,
                                                      dylibs: selectedDylibs,
                                                      output: prepared,
                                                      temporaryDirectory: tempDir,
                                                      injectIntoExtensions: injectExt,
                                                      injectionPath: injPath,
                                                      injectionFolder: injFolder) {
                case .success:
                    signingIPA = prepared
                    preparedIPA = prepared
                case .failure(let error):
                    await MainActor.run {
                        repoStore.completeInstallAttempt(automaticInstallAppID, error: error.localizedDescription)
                        automaticInstallAppID = nil
                        automaticInstallAsAdditionalCopy = false
                        signer.phase = .failed(error.localizedDescription)
                    }
                    return
                }
            } else {
                signingIPA = ipa
            }

            let result = await SigningService.sign(ipa: signingIPA, p12: p12, password: pw, profile: profileFile,
                                             bundleId: bid,
                                             displayName: appDisplayName.trimmingCharacters(in: .whitespacesAndNewlines),
                                             shortVersion: appVersion.trimmingCharacters(in: .whitespacesAndNewlines),
                                             icon: selectedIconURL,
                                             output: output, tempDir: tempDir,
                                             removeExtensions: rmExt, enableDocuments: enDocs)
            if let preparedIPA {
                try? FileManager.default.removeItem(at: preparedIPA)
            }
            await MainActor.run {
                repoStore.removeDownloadedIPA(ipa)
                let signedFileIsValid: Bool = {
                    guard result.ok,
                          FileManager.default.fileExists(atPath: output.path),
                          let attributes = try? FileManager.default.attributesOfItem(atPath: output.path),
                          let fileSize = attributes[.size] as? NSNumber else { return false }
                    return fileSize.int64Value > 0
                }()
                if signedFileIsValid {
                    signedIPA = output
                    signedBundleId = result.signedBundleId
                    signedVersion = result.signedVersion
                    signer.phase = .done(localized(
                        "Signed and ready to install.",
                        "تم توقيع التطبيق وتجهيزه للتثبيت."
                    ))
                    showAppEditor = false
                    let record = history.append(inputName: ipa.lastPathComponent,
                                                outputName: outName,
                                                bundleId: result.signedBundleId,
                                                version: result.signedVersion,
                                                certificateCN: certCN)
                    lastRecordID = record.id
                    if shouldInstall {
                        Task { @MainActor in
                            if let appID = automaticInstallAppID {
                                // Store installs: complete the ring first.
                                guard repoStore.activeInstallID == appID else { return }
                                await repoStore.finishRing()
                                // Stop may have been pressed meanwhile.
                                guard repoStore.activeInstallID == appID else { return }
                            }
                            startInstall()
                        }
                    }
                } else {
                    let message = result.ok
                        ? localized(
                            "Signing finished but the signed IPA was not created correctly.",
                            "اكتمل التوقيع لكن ملف IPA الموقّع غير صالح أو غير موجود."
                        )
                        : result.message
                    repoStore.completeInstallAttempt(automaticInstallAppID, error: message)
                    automaticInstallAppID = nil
                    automaticInstallAsAdditionalCopy = false
                    signer.phase = .failed(message)
                }
            }
        }
    }

    private func startInstall() {
        guard let ipa = signedIPA else {
            repoStore.completeInstallAttempt(automaticInstallAppID, error: localized(
                "The signed IPA is unavailable. Please try again.",
                "ملف IPA الموقّع غير متوفر. حاول مرة ثانية."
            ))
            automaticInstallAppID = nil
            automaticInstallAsAdditionalCopy = false
            return
        }
        let recordID = lastRecordID
        if let recordID {
            history.setInstallState(.installing, for: recordID)
        }
        // "From device" store installs use the same glass card as Signing.
        // Repeat App copies keep the queued flow.
        let storeAppID = automaticInstallAppID
        let useCard = UserDefaults.standard.string(forKey: "app.installMethod") == "device"
            && storeAppID != nil && !automaticInstallAsAdditionalCopy
        install.onDelivered = {
            if let recordID,
               let record = history.records.first(where: { $0.id == recordID }) {
                history.delete(record)
            }
            if let storeAppID {
                repoStore.markInstalled(storeAppID, version: signedVersion)
                repoStore.completeInstallAttempt(storeAppID)
                self.automaticInstallAppID = nil
                self.automaticInstallAsAdditionalCopy = false
            }
        }
        let installTitle = appDisplayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ipa.deletingPathExtension().lastPathComponent
            : appDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        install.install(ipa: ipa,
                        bundleId: signedBundleId,
                        version: signedVersion,
                        title: installTitle,
                        iconURL: selectedIconURL,
                        showsCard: useCard || (router.isPresented && automaticInstallAppID == nil))
        if useCard {
            // The card takes over: release the store button so closing the
            // card never leaves it stuck.
            repoStore.completeInstallAttempt(storeAppID)
            automaticInstallAppID = nil
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}


/// Name and icon read from an imported IPA.
struct ImportedAppMeta: Equatable {
    var name: String
    var iconURL: URL?
    var version: String = ""
    var bundleId: String = ""
}

/// App icon extracted from an IPA (a local PNG file); falls back to a placeholder.
struct ImportedAppIcon: View {
    let url: URL?
    let size: CGFloat

    @Environment(\.forgeTheme) private var T
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: size * 0.5, weight: .medium))
                    .foregroundColor(T.accent2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.06))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .task(id: url) {
            guard let url else {
                image = nil
                return
            }
            image = UIImage(contentsOfFile: url.path)
        }
    }
}


// MARK: - Swipe right to reveal Delete

/// A horizontal swipe on a row must never also fire the row's buttons
/// (Sign / Install / open details). Rows check `SwipeGuard.blocking`.
enum SwipeGuard {
    private final class State: @unchecked Sendable {
        var isDragging = false
        var lastDragEnd = Date.distantPast
    }
    private static let state = State()

    static var isDragging: Bool {
        get { state.isDragging }
        set { state.isDragging = newValue }
    }
    static var lastDragEnd: Date {
        get { state.lastDragEnd }
        set { state.lastDragEnd = newValue }
    }

    static var blocking: Bool {
        isDragging || Date().timeIntervalSince(lastDragEnd) < 0.35
    }
}

/// Wraps a list row: drag it to the right to reveal a round "Delete" button
/// on the left. Drag it back to the left (or tap the row) and it returns to
/// its normal place without deleting anything.
struct SwipeToDeleteRow<Content: View>: View {
    let deleteTitle: String
    let isEnabled: Bool
    let onDelete: () -> Void
    let content: Content

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.forgeTheme) private var T

    @State private var offset: CGFloat = 0
    @State private var isOpen: Bool = false
    /// 0 = not decided yet, 1 = horizontal drag, 2 = vertical drag (ignored).
    @State private var dragAxis: Int = 0

    init(deleteTitle: String,
         isEnabled: Bool = true,
         onDelete: @escaping () -> Void,
         @ViewBuilder content: () -> Content) {
        self.deleteTitle = deleteTitle
        self.isEnabled = isEnabled
        self.onDelete = onDelete
        self.content = content()
    }

    private var openWidth: CGFloat { 104 }

    var body: some View {
        let deleteOpacity: Double = Double(min(1, max(0, offset / 50)))
        let cardOpacity: Double = Double(min(1, max(0, offset / 40)))

        return ZStack(alignment: .leading) {
            deleteButton
                .padding(.leading, 10)
                .opacity(deleteOpacity)
                .allowsHitTesting(isOpen)

            content
                .environment(\.layoutDirection, layoutDirection)
                .background(
                    Color.clear
                        .fGlass(cornerRadius: 30)
                        .opacity(cardOpacity)
                )
                .overlay(tapToCloseLayer)
                .offset(x: offset)
                .simultaneousGesture(dragGesture)
        }
        // Delete stays on the physical left in every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private var tapToCloseLayer: some View {
        if isOpen {
            // While open, a tap anywhere on the row just closes it.
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
                .onTapGesture { close() }
        }
    }

    private var deleteButton: some View {
        Button {
            ForgeInteractionFeedback.playLightHaptic()
            close()
            onDelete()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "trash")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 80, height: 46)
                    .fGlassCapsule()
                Text(deleteTitle)
                    .font(T.sans(15, .medium))
                    .foregroundColor(T.ink3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(deleteTitle)
    }

    private func close() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            isOpen = false
            offset = 0
        }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
                guard isEnabled else { return }
                if dragAxis == 0 {
                    dragAxis = abs(value.translation.width) > abs(value.translation.height) ? 1 : 2
                }
                guard dragAxis == 1 else { return }
                SwipeGuard.isDragging = true
                let base: CGFloat = isOpen ? openWidth : 0
                let raw: CGFloat = base + value.translation.width
                if raw > openWidth {
                    // Rubber-band past the open position.
                    offset = openWidth + (raw - openWidth) * 0.25
                } else {
                    offset = max(0, raw)
                }
            }
            .onEnded { value in
                let wasHorizontal = (dragAxis == 1)
                dragAxis = 0
                if wasHorizontal {
                    SwipeGuard.isDragging = false
                    SwipeGuard.lastDragEnd = Date()
                }
                guard isEnabled, wasHorizontal else { return }
                let base: CGFloat = isOpen ? openWidth : 0
                let predicted: CGFloat = base + value.predictedEndTranslation.width
                let passedHalf: Bool = predicted > openWidth * 0.5
                let movedEnough: Bool = offset > openWidth * 0.25
                let shouldOpen: Bool = passedHalf && movedEnough
                withAnimation(.interactiveSpring(response: 0.28, dampingFraction: 0.9)) {
                    isOpen = shouldOpen
                    offset = shouldOpen ? openWidth : 0
                }
            }
    }
}

/// Round glass progress ring shown in the Signing top bar instead of the import
/// button while an import / download is running.
private struct ImportProgressRing: View {
    let fraction: Double?
    let accent: Color
    let size: CGFloat

    @Environment(\.forgeTheme) private var T
    @State private var spin = false

    var body: some View {
        ZStack {
            Circle()
                .stroke((T.isDark ? Color.white : Color.black).opacity(0.14), lineWidth: 3)
            if let fraction {
                let f = min(max(fraction, 0), 1)
                Circle()
                    .trim(from: 0, to: max(f, 0.03))
                    .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.15), value: f)
                Text("\(Int((f * 100).rounded()))%")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(T.ink)
                    .minimumScaleFactor(0.7)
            } else {
                Circle()
                    .trim(from: 0, to: 0.28)
                    .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spin)
            }
        }
        .padding(7)
        .frame(width: size, height: size)
        .fLiquidGlassPill(in: Circle())
        .onAppear { spin = true }
        .accessibilityLabel(AppLanguage.pick(UserDefaults.standard.string(forKey: "app.language") ?? "",
                                             en: "Importing", ar: "جارٍ الاستيراد"))
    }
}
