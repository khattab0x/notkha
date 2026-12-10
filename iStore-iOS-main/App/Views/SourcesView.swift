import SwiftUI
import UIKit

/// A suggested source shown under "Your Sources" with a + button.
/// Fill `all` with your own entries (name, subtitle, AltStore URL).
struct FeaturedSource: Identifiable {
    let id = UUID()
    let name: String
    let subtitleEN: String
    let subtitleAR: String
    let iconURL: URL?
    let url: String

    static let all: [FeaturedSource] = [
        // FeaturedSource(name: "MySource",
        //                subtitleEN: "See all apps from MySource",
        //                subtitleAR: "عرض كل التطبيقات من MySource",
        //                iconURL: nil,
        //                url: "https://example.com/source.json"),
    ]
}

/// Sources tab — repository list in the same storefront style as the Apps tab.
/// Adding a source (and import / export) lives in `AddSourceSheet`.
struct SourcesView: View {
    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    /// Called when "Your Sources" is tapped (switches to the Apps tab).
    var onShowAllApps: () -> Void = {}

    @State private var searchText = ""
    @State private var selectedRepo: Repository?
    @State private var repoPendingDeletion: Repository?
    @State private var showDeleteConfirmation = false
    @State private var showAddSheet = false
    @State private var showSettings = false
    @State private var showLibrary = false
    @FocusState private var searchFocused: Bool
    @AppStorage("app.accentHex") private var accentHex = "FF3B30"

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredRepos: [Repository] {
        guard !query.isEmpty else { return store.visibleRepositories }
        return store.visibleRepositories.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.url.absoluteString.localizedCaseInsensitiveContains(query)
        }
    }

    private var filteredFeatured: [FeaturedSource] {
        let notAdded = FeaturedSource.all.filter { item in
            !store.repositories.contains { $0.url.absoluteString == item.url }
        }
        guard !query.isEmpty else { return notAdded }
        return notAdded.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    topButtonsRow
                    Section {
                        ForEach(filteredFeatured) { featuredRow($0) }
                        if store.visibleRepositories.isEmpty && query.isEmpty {
                            noSourcesState
                        } else {
                            repositoriesHeader
                            if filteredRepos.isEmpty {
                                emptyState
                            } else {
                                ForEach(filteredRepos) { repoRow($0) }
                            }
                        }
                    } header: {
                        VStack(spacing: 0) {
                            titleHeader
                            searchBar
                                .padding(.horizontal, T.pad)
                                .padding(.vertical, 8)
                        }
                        .background(T.bg.opacity(T.isDark ? 0.90 : 0.94))
                        .zIndex(2)
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $selectedRepo) { repo in
                RepoDetailSheet(repo: repo)
            }
            .sheet(isPresented: $showAddSheet) {
                AddSourceSheet()
            }
            .topActionSheets(showSettings: $showSettings, showLibrary: $showLibrary)
            .alert(
                tr("Delete source?", "حذف المصدر؟", "سەرچاوە بسڕدرێتەوە؟"),
                isPresented: $showDeleteConfirmation
            ) {
                Button(tr("Cancel", "إلغاء", "پاشگەزبوونەوە"), role: .cancel) {
                    repoPendingDeletion = nil
                }
                Button(tr("Delete", "حذف", "سڕینەوە"), role: .destructive) {
                    if let repoPendingDeletion {
                        store.remove(repoPendingDeletion)
                    }
                    self.repoPendingDeletion = nil
                }
            } message: {
                Text(tr("This source and its cached apps will be removed from the store.",
                        "سيتم حذف هذا المصدر وتطبيقاته المخزنة من المتجر.",
                        "ئەم سەرچاوەیە و بەرنامە پاشەکەوتکراوەکانی لە فرۆشگا دەسڕدرێنەوە."))
            }
        }
    }

    // MARK: Header

    /// Top row: only the round glass [+] button (add source), same size and
    /// position as the [+] in the Signing screen.
    private var topButtonsRow: some View {
        let plus = addSourceButton
        return HStack(spacing: 8) {
            // Arabic: [+] on the left. English: mirrored.
            if isArabic {
                plus
                Spacer(minLength: 8)
            } else {
                Spacer(minLength: 8)
                plus
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .environment(\.layoutDirection, .leftToRight)
    }

    /// Round [+] button: same clear Liquid Glass, size (44 x 44 pt) and icon
    /// as every other [+] button in the app (Signing screen, Dylib editor).
    private var addSourceButton: some View {
        Button {
            ForgeInteractionFeedback.playLightHaptic()
            showAddSheet = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 44, height: 44)
                .fLiquidGlassPill(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(tr("Add Source", "إضافة مصدر", "زیادکردنی سەرچاوە"))
    }

    private var titleHeader: some View {
        Text(tr("Sources", "المصادر", "سەرچاوەکان"))
            .font(T.sans(40, .bold))
            .foregroundColor(T.ink)
            .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
            .padding(.horizontal, T.pad)
            .padding(.top, 14)
            .padding(.bottom, 12)
            .background {
                LinearGradient(
                    colors: [
                        T.bg.opacity(T.isDark ? 0.96 : 0.92),
                        T.bg.opacity(T.isDark ? 0.68 : 0.56),
                        .clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .blur(radius: 14)
                .padding(.horizontal, -22)
                .padding(.top, -12)
                .padding(.bottom, -8)
                .allowsHitTesting(false)
            }
            .environment(\.layoutDirection, .leftToRight)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            if isArabic {
                searchField
                searchIcon
            } else {
                searchIcon
                searchField
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(Capsule().fill(T.isDark ? Color(white: 0.12) : Color(white: 0.93)))
        .overlay(
            Capsule().stroke(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 1)
        )
        .contentShape(Capsule())
    }

    private var searchIcon: some View {
        Button {
            searchFocused = false
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var searchField: some View {
        ZStack(alignment: isArabic ? .trailing : .leading) {
            if searchText.isEmpty {
                Text(tr("Search", "بحث", "گەڕان"))
                    .font(T.sans(18, .bold))
                    .foregroundColor(T.isDark ? .white.opacity(0.48) : .black.opacity(0.35))
                    .allowsHitTesting(false)
            }
            TextField("", text: $searchText)
                .font(T.sans(18, .bold))
                .foregroundColor(T.ink)
                .multilineTextAlignment(isArabic ? .trailing : .leading)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Rows

    private func featuredRow(_ item: FeaturedSource) -> some View {
        sourceRowShell(
            icon: AnyView(CachedAppIcon(url: item.iconURL, size: 54, cornerRadius: 13)),
            title: item.name,
            subtitle: isArabic ? item.subtitleAR : item.subtitleEN,
            showsPlus: true,
            onPlus: { addFeatured(item) },
            action: { addFeatured(item) }
        )
    }

    private func repoRow(_ repo: Repository) -> some View {
        let iconURL = store.catalog[repo.id]?.iconURL
        return sourceRowShell(
            icon: AnyView(CachedAppIcon(url: iconURL, size: 54, cornerRadius: 13)),
            title: repo.name,
            subtitle: tr("See all apps from \(repo.name)",
                         "عرض كل التطبيقات من \(repo.name)",
                         "پیشاندانی هەموو بەرنامەکان لە \(repo.name)"),
            showsPlus: false,
            onPlus: {},
            action: { selectedRepo = repo }
        )
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contextMenu {
            Button {
                UIPasteboard.general.string = repo.url.absoluteString
                ForgeInteractionFeedback.playLightHaptic()
                TopBannerCenter.shared.show(tr("Link copied", "تم نسخ الرابط", "بەستەر کۆپی کرا"))
            } label: {
                Label(tr("Copy source link", "نسخ رابط المصدر", "کۆپیکردنی بەستەری سەرچاوە"),
                      systemImage: "doc.on.doc")
            }

            Divider()

            Button(role: .destructive) {
                repoPendingDeletion = repo
                showDeleteConfirmation = true
            } label: {
                Label(tr("Delete", "حذف", "سڕینەوە"), systemImage: "trash")
            }
        }
    }

    private func sourceRowShell(
        icon: AnyView,
        title: String,
        subtitle: String,
        showsPlus: Bool,
        onPlus: @escaping () -> Void,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 14) {
            Button(action: action) {
                HStack(spacing: 14) {
                    icon
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(T.sans(20, .bold))
                            .foregroundColor(T.ink)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(T.sans(16, .medium))
                            .foregroundColor(T.ink3)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "chevron.forward")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(T.ink3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showsPlus {
                Button(action: onPlus) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 30, weight: .regular))
                        .foregroundColor(T.ink3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Add Source", "إضافة مصدر", "زیادکردنی سەرچاوە"))
            }
        }
        .padding(.horizontal, 13 + T.pad)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
                .frame(height: 1)
                .padding(.leading, 13 + T.pad + 54 + 11)
                .padding(.trailing, T.pad)
        }
    }

    private var repositoriesHeader: some View {
        HStack {
            Text(tr("Repositories", "المستودعات", "کۆگاکان"))
                .font(T.sans(30, .bold))
                .foregroundColor(T.ink)
            Spacer()
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 28)
        .padding(.bottom, 8)
    }

    /// Shown when no source has been added yet: globe, message and an
    /// "Add Source" glass button.
    private var noSourcesState: some View {
        VStack(spacing: 6) {
            Image(systemName: "globe.desk.fill")
                .font(.system(size: 40, weight: .regular))
                .foregroundColor(T.ink3)
                .padding(.bottom, 10)
            Text(tr("No Sources", "لا توجد مصادر", "هیچ سەرچاوەیەک نییە"))
                .font(T.sans(20, .bold))
                .foregroundColor(T.ink)
            Text(tr("Start by adding your first source.",
                    "ابدأ بإضافة أول مصدر لك.",
                    "بە زیادکردنی یەکەم سەرچاوە دەست پێبکە."))
                .font(T.sans(20, .medium))
                .foregroundColor(T.ink3)
                .multilineTextAlignment(.center)
            Button {
                showAddSheet = true
            } label: {
                Text(tr("Add Source", "إضافة مصدر", "زیادکردنی سەرچاوە"))
                    .font(T.sans(14, .bold))
                    .foregroundColor(Color(hex: accentHex))
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .fLiquidGlassPill(in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(GlassTactileButtonStyle())
            .padding(.top, 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, T.pad)
        .padding(.top, 212)
    }

    private var emptyState: some View {
        Text(tr("Tap + to add a source.",
                "اضغط + لإضافة مصدر.",
                "بۆ زیادکردنی سەرچاوە + دابگرە."))
            .font(T.sans(15, .medium))
            .foregroundColor(T.ink3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, T.pad)
            .padding(.top, 12)
    }

    private func addFeatured(_ item: FeaturedSource) {
        switch store.add(urlString: item.url) {
        case .success(let repo):
            Task { await store.refresh(repo) }
            TopBannerCenter.shared.show(tr("Source added", "تمت إضافة المصدر", "سەرچاوە زیادکرا"))
        case .failure(let failure):
            TopBannerCenter.shared.show(failure.errorDescription ?? "")
        }
    }
}

// MARK: - Add source sheet

/// "Add Source" sheet: URL field + Save, plus Import / Export of the source list.
struct AddSourceSheet: View {
    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var urlText = ""
    @State private var errorText: String?
    @State private var showImporter = false
    @State private var exportFile: ExportFile?
    @FocusState private var fieldFocused: Bool

    @AppStorage("app.accentHex") private var accentHex = "FF3B30"
    private var peach: Color { Color(hex: accentHex) }

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }
    private var isEmpty: Bool { urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var cardFill: Color {
        T.isDark ? Color(red: 0.17, green: 0.17, blue: 0.18) : Color(white: 0.93)
    }

    /// Standard dark page-sheet gray (#1C1C1E) so the sheet matches the design.
    private var sheetColor: Color {
        T.isDark ? Color(red: 0.11, green: 0.11, blue: 0.118) : Color(white: 0.97)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    urlField

                    if let errorText {
                        footnote(errorText, color: T.bad)
                    } else {
                        footnote(tr("Enter the URL to verify it.",
                                    "أدخل الرابط للتحقق منه.",
                                    "بەستەرەکە بنووسە بۆ پشتڕاستکردنەوە."))
                    }

                    clipboardButton
                        .padding(.top, 16)

                    footnote(tr("Supports importing from ESign and similar apps.",
                                "يدعم الاستيراد من ESign وغيرها من التطبيقات المماثلة.",
                                "هاوردەکردن لە ESign و بەرنامە هاوشێوەکان پشتگیری دەکرێت."))
                }
                .padding(.horizontal, 19.5)
                .padding(.top, 45)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        // No solid background here: the system sheet material (liquid glass on iOS 26) shows through.
        .presentationDetents([.height(480), .large])
        .presentationDragIndicator(.hidden)
        .sheet(isPresented: $showImporter) {
            ForgeDocumentPicker(contentTypes: [.item], onPick: { urls in
                showImporter = false
                if let url = urls.first { importSources(from: url) }
            }, onCancel: {
                showImporter = false
            })
            .ignoresSafeArea()
        }
        .sheet(item: $exportFile) { file in
            ShareSheet(items: [file.url])
        }
    }

    // MARK: Pieces

    private var topBar: some View {
        ZStack {
            Text(tr("Add Repository", "إضافة مستودع", "زیادکردنی کۆگا"))
                .font(T.sans(17, .bold))
                .foregroundColor(T.ink)

            HStack {
                if isArabic {
                    saveButton
                    Spacer()
                    closeButton
                } else {
                    closeButton
                    Spacer()
                    saveButton
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 19.5)
        .padding(.top, 19)
    }

    private var closeButton: some View {
        Button { dismiss() } label: {
            Text(tr("Cancel", "إلغاء", "پاشگەزبوونەوە"))
                .font(T.sans(17, .semibold))
                .foregroundColor(T.isDark ? .white : .black)
                .padding(.horizontal, 17)
                .frame(height: 43)
                .fNavigationGlass(in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(tr("Cancel", "إلغاء", "پاشگەزبوونەوە"))
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(tr("Add", "إضافة", "زیادکردن"))
                .font(T.sans(17, .semibold))
                .foregroundColor((T.isDark ? Color.white : Color.black).opacity(isEmpty ? 0.35 : 1))
                .padding(.horizontal, 17)
                .frame(height: 43)
                .fNavigationGlass(in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isEmpty)
    }

    private var urlField: some View {
        ZStack(alignment: .leading) {
            if urlText.isEmpty {
                Text(tr("Repository URL", "رابط المستودع", "بەستەری کۆگا"))
                    .font(T.sans(17, .medium))
                    .foregroundColor(T.ink3)
                    .allowsHitTesting(false)
            }
            TextField("", text: $urlText)
                .font(T.sans(17, .semibold))
                .foregroundColor(T.ink)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($fieldFocused)
                .onSubmit { if !isEmpty { save() } }
                .onChange(of: urlText) { _ in errorText = nil }
        }
        .padding(.horizontal, 20)
        .frame(height: 52)
        .background(Capsule().fill(cardFill))
    }

    /// Single capsule button: reads the clipboard (iOS shows the "Allow Paste"
    /// prompt when the text was copied in another app) and adds the links found.
    private var clipboardButton: some View {
        Button {
            fieldFocused = false
            importFromClipboard()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 21, weight: .regular))
                    .frame(width: 24)
                Text(tr("Import from Clipboard", "استيراد من الحافظة", "هاوردەکردن لە کلیپبۆرد"))
                    .font(T.sans(17, .medium))
                Spacer(minLength: 0)
            }
            .foregroundColor(Color(red: 0.04, green: 0.52, blue: 1.0))
            .padding(.horizontal, 21)
            .frame(height: 52)
            .background(Capsule().fill(cardFill))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func footnote(_ text: String, color: Color? = nil) -> some View {
        Text(text)
            .font(T.sans(13, .medium))
            .foregroundColor(color ?? T.ink3)
            .padding(.horizontal, 20)
    }

    // MARK: Actions

    private func save() {
        switch store.add(urlString: urlText) {
        case .success(let repo):
            Task { await store.refresh(repo) }
            dismiss()
        case .failure(let failure):
            errorText = failure.errorDescription
        }
    }

    /// Pulls every http(s) link out of the chosen file (works for the JSON /
    /// text exports of ESign, KravaSign, MapleSign and this app) and adds them.
    private func importSources(from fileURL: URL) {
        guard let data = try? Data(contentsOf: fileURL),
              let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        else {
            TopBannerCenter.shared.show(tr("Could not read the file", "تعذرت قراءة الملف", "فایلەکە نەخوێندرایەوە"))
            return
        }
        importLinks(from: text, emptyMessage: tr("No new sources found", "لم يتم العثور على مصادر جديدة", "هیچ سەرچاوەیەکی نوێ نەدۆزرایەوە"))
    }

    /// Reading `UIPasteboard.general.string` is what makes iOS ask "Allow Paste?".
    private func importFromClipboard() {
        guard let text = UIPasteboard.general.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            TopBannerCenter.shared.show(tr("Clipboard is empty", "الحافظة فارغة", "کلیپبۆرد بەتاڵە"))
            return
        }
        importLinks(from: text, emptyMessage: tr("No links found in the clipboard",
                                                 "لم يتم العثور على روابط في الحافظة",
                                                 "هیچ بەستەرێک لە کلیپبۆرد نەدۆزرایەوە"))
    }

    /// Pulls every http(s) link out of `text` and adds each one as a source.
    private func importLinks(from text: String, emptyMessage: String) {
        let skipped: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "svg", "heic", "ico", "ipa"]
        var found: [String] = []
        if let regex = try? NSRegularExpression(pattern: "https?://[^\\s\"'<>\\\\),\\]\\}]+") {
            let range = NSRange(text.startIndex..., in: text)
            for match in regex.matches(in: text, range: range) {
                guard let r = Range(match.range, in: text) else { continue }
                let link = String(text[r])
                let ext = URL(string: link)?.pathExtension.lowercased() ?? ""
                if skipped.contains(ext) { continue }
                if !found.contains(link) { found.append(link) }
            }
        }
        var added = 0
        for link in found {
            if case .success(let repo) = store.add(urlString: link) {
                added += 1
                Task { await store.refresh(repo) }
            }
        }
        TopBannerCenter.shared.show(
            added > 0
                ? tr("Imported \(added) sources", "تم استيراد \(added) مصدر", "\(added) سەرچاوە هاوردە کرا")
                : emptyMessage
        )
        if added > 0 { dismiss() }
    }

    private func exportSources() {
        guard !store.visibleRepositories.isEmpty else {
            TopBannerCenter.shared.show(tr("No sources to export", "لا توجد مصادر للتصدير", "هیچ سەرچاوەیەک نییە بۆ هەناردەکردن"))
            return
        }
        let payload: [String: Any] = [
            "sources": store.visibleRepositories.map { ["name": $0.name, "url": $0.url.absoluteString] }
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload,
                                                     options: [.prettyPrinted, .sortedKeys]) else { return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("istore-sources.json")
        do {
            try data.write(to: file, options: .atomic)
            exportFile = ExportFile(url: file)
        } catch {
            TopBannerCenter.shared.show(tr("Export failed", "فشل التصدير", "هەناردەکردن سەرنەکەوت"))
        }
    }
}

private struct ExportFile: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - Repo detail (apps list)

/// Sheet listing one repository's apps: title, search, filter menu (Default /
/// Name / Date), "..." menu, and a per-app download action.
struct RepoDetailSheet: View {
    let repo: Repository

    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("app.accentHex") private var accentHex = "FF3B30"

    private enum SortMode: String, CaseIterable {
        case standard, name, date
    }

    private struct DateGroup: Identifiable {
        let id: String
        let day: Date?
        let apps: [RepoApp]
    }

    @State private var selectedApp: RepoApp?
    @State private var searchText = ""
    @State private var sortMode: SortMode = .standard
    @FocusState private var searchFocused: Bool

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Data

    private var allApps: [RepoApp] {
        store.catalog[repo.id]?.apps ?? []
    }

    private var filteredApps: [RepoApp] {
        guard !query.isEmpty else { return allApps }
        return allApps.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.bundleIdentifier.localizedCaseInsensitiveContains(query) ||
            ($0.developerName ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    private var sortedByName: [RepoApp] {
        filteredApps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Newest first, grouped by day (same order as the reference screenshot).
    /// Apps without a date go in a last group. Flip `newestFirst` to reverse.
    private var dateGroups: [DateGroup] {
        let newestFirst = true
        let calendar = Calendar.current
        let dated = filteredApps.compactMap { app -> (Date, RepoApp)? in
            guard let d = app.updatedDate else { return nil }
            return (d, app)
        }
        let undated = filteredApps.filter { $0.updatedDate == nil }

        let grouped = Dictionary(grouping: dated) { calendar.startOfDay(for: $0.0) }
        let days = grouped.keys.sorted { newestFirst ? $0 > $1 : $0 < $1 }
        var groups: [DateGroup] = days.map { day in
            let apps = (grouped[day] ?? [])
                .sorted { newestFirst ? $0.0 > $1.0 : $0.0 < $1.0 }
                .map(\.1)
            return DateGroup(id: "\(day.timeIntervalSince1970)", day: day, apps: apps)
        }
        if !undated.isEmpty {
            groups.append(DateGroup(id: "undated", day: nil, apps: undated))
        }
        return groups
    }

    private func dateTitle(_ day: Date?) -> String {
        guard let day else { return tr("Unknown date", "تاريخ غير معروف", "بەروار نەزانراوە") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: isArabic ? "ar" : "en_US")
        formatter.dateFormat = "MMMM d, yyyy"
        return formatter.string(from: day)
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    titleHeader
                    searchBar
                        .padding(.horizontal, T.pad)
                        .padding(.bottom, 10)
                    content
                }
                .padding(.top, 70)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .overlay(alignment: .top) { topButtons }
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await store.refresh(repo) }
            .fullScreenCover(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
            }
        }
        .floatingGlassBackButton(action: { dismiss() })
        .presentationDetents([.large])
        .task { if store.catalog[repo.id] == nil { await store.refresh(repo) } }
    }

    // MARK: Header pieces

    /// Filter button on the left, "..." button next to the back button on the
    /// right. The back button itself is added by `floatingGlassBackButton`.
    private var topButtons: some View {
        HStack {
            filterMenu
            Spacer()
            moreMenu
        }
        .padding(.leading, isArabic ? 20 : 20 + 44 + 8)
        .padding(.trailing, isArabic ? 20 + 44 + 8 : 20)
        .padding(.top, 12)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var filterMenu: some View {
        Menu {
            Section(tr("Filter by", "تصفية حسب", "فلتەر بە پێی")) {
                Picker(selection: $sortMode) {
                    Text(tr("Default", "افتراضي", "بنەڕەتی")).tag(SortMode.standard)
                    Text(tr("Name", "الاسم", "ناو")).tag(SortMode.name)
                    Text(tr("Date", "التاريخ", "بەروار")).tag(SortMode.date)
                } label: {
                    EmptyView()
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 48, height: 48)
                .fNavigationGlass(in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(tr("Filter", "تصفية", "فلتەر"))
    }

    private var moreMenu: some View {
        Menu {
            Button {
                Task { await store.refresh(repo) }
            } label: {
                Label(tr("Refresh", "تحديث", "نوێکردنەوە"), systemImage: "arrow.clockwise")
            }
            Button {
                UIPasteboard.general.string = repo.url.absoluteString
                TopBannerCenter.shared.show(tr("Link copied", "تم نسخ الرابط", "بەستەر کۆپی کرا"))
            } label: {
                Label(tr("Copy source link", "نسخ رابط المصدر", "کۆپیکردنی بەستەری سەرچاوە"),
                      systemImage: "doc.on.doc")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 48, height: 48)
                .fNavigationGlass(in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(tr("More", "المزيد", "زیاتر"))
    }

    private var titleHeader: some View {
        Text(repo.name)
            .font(T.sans(40, .bold))
            .foregroundColor(T.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
            .padding(.horizontal, T.pad)
            .padding(.top, 8)
            .padding(.bottom, 14)
            .environment(\.layoutDirection, .leftToRight)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            if isArabic {
                searchField
                searchIcon
            } else {
                searchIcon
                searchField
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(Capsule().fill(T.isDark ? Color(white: 0.12) : Color(white: 0.93)))
        .overlay(
            Capsule().stroke(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 1)
        )
        .contentShape(Capsule())
    }

    private var searchIcon: some View {
        Button {
            searchFocused = false
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var searchField: some View {
        ZStack(alignment: isArabic ? .trailing : .leading) {
            if searchText.isEmpty {
                Text(tr("Search", "بحث", "گەڕان"))
                    .font(T.sans(18, .bold))
                    .foregroundColor(T.isDark ? .white.opacity(0.48) : .black.opacity(0.35))
                    .allowsHitTesting(false)
            }
            TextField("", text: $searchText)
                .font(T.sans(18, .bold))
                .foregroundColor(T.ink)
                .multilineTextAlignment(isArabic ? .trailing : .leading)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if store.catalog[repo.id] != nil {
            if allApps.isEmpty {
                message(icon: "tray", tr("This source has no apps.", "هذا المصدر لا يحتوي على تطبيقات.", "ئەم سەرچاوەیە بەرنامەی تێدا نییە."))
            } else if filteredApps.isEmpty {
                message(icon: "magnifyingglass", tr("No apps found.", "لا توجد تطبيقات.", "هیچ بەرنامەیەک نەدۆزرایەوە."))
            } else {
                appsList
                if let downloadError = store.downloadError {
                    Text(downloadError)
                        .font(T.mono(10))
                        .foregroundColor(T.bad)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, T.pad)
                        .padding(.top, 12)
                }
            }
        } else if store.loadingRepoID == repo.id {
            loadingState
        } else if let error = store.fetchError[repo.id] {
            message(icon: "exclamationmark.triangle", error)
        }
    }

    @ViewBuilder
    private var appsList: some View {
        switch sortMode {
        case .standard:
            sectionHeader(countTitle)
            LazyVStack(spacing: 0) {
                ForEach(filteredApps) { appRow($0) }
            }
            .padding(.horizontal, T.pad)
        case .name:
            sectionHeader(countTitle)
            LazyVStack(spacing: 0) {
                ForEach(sortedByName) { appRow($0) }
            }
            .padding(.horizontal, T.pad)
        case .date:
            LazyVStack(spacing: 0) {
                ForEach(dateGroups) { group in
                    sectionHeader(dateTitle(group.day))
                    ForEach(group.apps) { appRow($0) }
                }
            }
            .padding(.horizontal, T.pad)
        }
    }

    private var countTitle: String {
        let n = filteredApps.count
        return tr(n == 1 ? "1 App" : "\(n) Apps", "\(n) تطبيقات", "\(n) بەرنامە")
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(T.sans(22, .bold))
            .foregroundColor(T.ink3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 13)
            .padding(.top, 26)
            .padding(.bottom, 4)
    }

    private var loadingState: some View {
        VStack(spacing: T.gap) {
            ProgressView().tint(T.accent)
            MonoText(text: "Loading repository…", size: 10, color: T.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.top, 24)
    }

    private func message(icon: String, _ text: String) -> some View {
        VStack(spacing: T.gap) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(T.ink3)
            Text(text)
                .font(T.mono(11))
                .foregroundColor(T.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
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

    // MARK: Row

    private func rowSubtitle(_ app: RepoApp) -> String {
        let firstLine = (app.localizedDescription ?? "")
            .split(whereSeparator: \.isNewline)
            .first
            .map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
        let detail = !firstLine.isEmpty ? firstLine : (app.developerName ?? app.category ?? "")
        let version = app.version ?? ""
        switch (version.isEmpty, detail.isEmpty) {
        case (false, false): return "\(version) \u{2022} \(detail)"
        case (false, true): return version
        default: return detail
        }
    }

    private func appRow(_ app: RepoApp) -> some View {
        HStack(spacing: 14) {
            Button {
                selectedApp = app
            } label: {
                HStack(spacing: 14) {
                    CachedAppIcon(url: app.iconURL, size: 54, cornerRadius: 13)
                        .overlay(alignment: isArabic ? .bottomTrailing : .bottomLeading) {
                            sourceBadge
                        }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name)
                            .font(T.sans(20, .bold))
                            .foregroundColor(T.ink)
                            .lineLimit(1)
                        Text(rowSubtitle(app))
                            .font(T.sans(16, .medium))
                            .foregroundColor(T.ink3)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            installButton(app)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            // Hairline from the button edge up to the name, inset past the icon.
            Rectangle()
                .fill(T.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
                .frame(height: 1)
                .padding(.leading, 13 + 54 + 11)
                .padding(.trailing, 13)
        }
    }

    /// Small round source icon on the corner of every app icon.
    private var sourceBadge: some View {
        CachedAppIcon(url: store.catalog[repo.id]?.iconURL, size: 26, cornerRadius: 13)
            .background(Circle().fill(Color.white))
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1.5))
            .offset(x: -6, y: 6)
    }

    private func installButton(_ app: RepoApp) -> some View {
        let isLoading = store.activeInstallID == app.id
        let isDisabled = app.downloadURL == nil ||
            (store.activeInstallID != nil && store.activeInstallID != app.id)
        let blue = Color(hex: accentHex)
        return Button {
            guard !isDisabled else { return }
            ForgeInteractionFeedback.playLightHaptic()
            if store.activeInstallID == app.id {
                store.cancelInstallAttempt(app.id)
            } else {
                ForgeInteractionFeedback.playPressSound()
                store.clearInstalled(app.id)
                Task { await store.download(app) }
            }
        } label: {
            Group {
                if isLoading {
                    InstallLoadingAnimation(color: blue)
                } else {
                    Text(tr("Download", "تنزيل", "داگرتن"))
                        .font(T.sans(isArabic ? 21 : 17, .bold))
                        .lineLimit(1)
                }
            }
            .foregroundColor(blue)
            .padding(.horizontal, 18)
            .frame(minWidth: 86)
            .frame(height: 40)
            .background(Capsule().fill(T.isDark ? Color(white: 0.12) : Color(white: 0.92)))
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.52 : 1)
    }
}

/// Entry point used everywhere. Every app (Ksign's own and imported sources)
/// uses the App Store style page (KsignAppDetailSheet).
struct RepoAppDetailSheet: View {
    let app: RepoApp
    @EnvironmentObject private var store: RepositoryStore

    var body: some View {
        KsignAppDetailSheet(app: app)
    }
}

/// Detail page for a source app. Sizes are measured from the reference
/// design (iPhone, 393pt wide): hero 200pt, icon 98pt, 30pt capsule buttons,
/// 32pt info boxes, 361x203 screenshot cards.
struct StandardRepoAppDetailSheet: View {
    let app: RepoApp

    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("favorites.ids") private var favoritesRaw = ""

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    @State private var isDownloading = false
    @State private var isRepeating = false
    @State private var showCustomizeSheet = false
    @State private var viewerStartIndex: ScreenshotViewerItem?

    @AppStorage("app.accentHex") private var accentHex = "FF3B30"
    /// Follows the color picked in Settings > Appearance.
    private var lavender: Color { Color(hex: accentHex) }
    private let sidePad: CGFloat = 14

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                flatSheetColor.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 0) {
                        hero
                        header
                        fullDivider.padding(.top, 10)
                        infoBoxes
                        fullDivider
                        if !app.screenshotURLs.isEmpty {
                            screenshotsSection
                            fullDivider
                        }
                        descriptionSection
                    }
                    .padding(.bottom, 110)
                }
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .top)

                topBar
            }
        }
        .presentationDetents([.large])
        .presentationCornerRadius(34)
        .presentationDragIndicator(.hidden)
        .presentationBackground { flatSheetColor }
        .sheet(isPresented: $showCustomizeSheet) {
            RepeatCustomizeSheet(
                defaultName: app.name,
                originalBundleID: app.bundleIdentifier
            ) { name, bundleID in
                startCopies(1, customName: name, customBundleID: bundleID)
            }
        }
    }

    private var flatSheetColor: Color {
        T.isDark ? Color.black : Color(red: 0.95, green: 0.95, blue: 0.97)
    }

    private var primaryText: Color { T.isDark ? .white : .black }
    private var secondaryText: Color { T.isDark ? .white.opacity(0.55) : .black.opacity(0.5) }
    private var chipFill: Color { T.isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.07) }

    // MARK: Top bar (share + favorite left, title center, back right)

    private var topBar: some View {
        let isFavorite = Favorites.ids(favoritesRaw).contains(app.favoriteKey)
        let actionsPill = HStack(spacing: 22) {
            ShareLink(item: app.downloadURL?.absoluteString ?? app.name) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(primaryText)
            }
            Button {
                ForgeInteractionFeedback.playLightHaptic()
                withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                    favoritesRaw = Favorites.toggled(app.favoriteKey, in: favoritesRaw)
                }
                TopBannerCenter.shared.show(isFavorite
                    ? localized("Removed from Favorites", "تمت الإزالة من المفضلة")
                    : localized("Added to Favorites", "تمت الإضافة إلى المفضلة"))
            } label: {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(isFavorite ? Color.red : primaryText)
            }
            .accessibilityLabel(isFavorite
                ? localized("Remove from Favorites", "إزالة من المفضلة")
                : localized("Add to Favorites", "إضافة إلى المفضلة"))
        }
        .padding(.horizontal, 9)
        .frame(width: 77, height: 39)
        .fLiquidGlassPill(in: Capsule())
        .contentShape(Capsule())
        return ZStack {
            Text(app.name.isEmpty ? "Untitled" : app.name)
                .font(T.sans(17, .bold))
                .foregroundColor(primaryText)
                .lineLimit(1)
                .padding(.horizontal, 90)

            HStack {
                if isArabic {
                    actionsPill
                    Spacer(minLength: 0)
                    GlassBackButton(action: { dismiss() })
                } else {
                    GlassBackButton(action: { dismiss() })
                    Spacer(minLength: 0)
                    actionsPill
                }
            }
            .padding(.horizontal, 20)
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    // MARK: Hero (blurred icon, hard bottom edge like the reference)

    private var hero: some View {
        ZStack(alignment: .top) {
            AsyncImage(url: app.iconURL ?? app.screenshotURLs.first) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Color.gray.opacity(0.25)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 200)
            .blur(radius: 40)
            .scaleEffect(1.5)
            .clipped()

            LinearGradient(
                colors: [flatSheetColor.opacity(0.85), flatSheetColor.opacity(0.0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 90)
        }
        .frame(height: 200)
        .clipped()
        .allowsHitTesting(false)
    }

    // MARK: Header: icon (leading) + name / subtitle / buttons

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            appIcon
                .padding(.top, 14)

            VStack(alignment: .leading, spacing: 0) {
                Text(app.name.isEmpty ? "Untitled" : app.name)
                    .font(T.sans(22, .bold))
                    .foregroundColor(primaryText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let subtitle = subtitleText {
                    Text(subtitle)
                        .font(T.sans(17, .medium))
                        .foregroundColor(secondaryText)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }

                Spacer(minLength: 0)

                HStack(spacing: 7) {
                    getButton
                    repeatButton
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 121)
        }
        .padding(.horizontal, sidePad + 1)
        .padding(.top, 9)
    }

    private var subtitleText: String? {
        if let category = app.category, !category.isEmpty { return category }
        if let developer = app.developerName, !developer.isEmpty { return developer }
        return nil
    }

    private var fullDivider: some View {
        Rectangle()
            .fill(T.isDark ? Color.white.opacity(0.13) : Color.black.opacity(0.10))
            .frame(height: 0.5)
            .padding(.horizontal, sidePad)
    }

    // MARK: Info boxes (version + size)

    private var infoBoxes: some View {
        HStack(spacing: 6) {
            infoBox(icon: "tag", value: localizedDigits(app.version ?? "—"), highlighted: true)
            infoBox(icon: "archivebox", value: localizedSizeValue, highlighted: false)
        }
        .padding(.horizontal, sidePad)
        .padding(.vertical, 9)
    }

    private func infoBox(icon: String, value: String, highlighted: Bool) -> some View {
        HStack(spacing: 6) {
            Text(value)
                .font(T.sans(16, .bold))
                .foregroundColor(primaryText)
                .lineLimit(1)
            Image(systemName: icon)
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(highlighted ? lavender : secondaryText)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(highlighted ? lavender.opacity(0.12) : chipFill)
        )
    }

    private var localizedSizeValue: String {
        guard let size = app.size else { return "—" }
        let gigabytes = Double(size) / 1_000_000_000
        let text: String
        if gigabytes >= 1 {
            text = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), gigabytes)
                + localized(" GB", " غ.ب.")
        } else {
            let megabytes = Double(size) / 1_000_000
            text = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), megabytes)
                + localized(" MB", " م.ب.")
        }
        return localizedDigits(text)
    }

    private func localized(_ english: String, _ arabic: String) -> String {
        AppLanguage.usesArabicScript(languageCode) ? arabic : english
    }

    private func localizedDigits(_ value: String) -> String {
        guard AppLanguage.usesArabicScript(languageCode) else { return value }
        let western = Array("0123456789")
        let eastern = Array("٠١٢٣٤٥٦٧٨٩")
        return String(value.map { character in
            guard let index = western.firstIndex(of: character) else { return character }
            return eastern[western.distance(from: western.startIndex, to: index)]
        })
    }

    // MARK: Screenshots (portrait cards, tap to open viewer)

    private var screenshotsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localized("Screenshots", "لقطات الشاشة"))
                .font(T.sans(24, .bold))
                .foregroundColor(primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, sidePad + 1)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 11) {
                    ForEach(Array(app.screenshotURLs.enumerated()), id: \.offset) { index, url in
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .scaledToFit()
                            case .failure:
                                Color.gray.opacity(0.18)
                                    .frame(width: 164, height: 356)
                                    .overlay {
                                        Image(systemName: "photo")
                                            .foregroundColor(T.ink3)
                                    }
                            case .empty:
                                ProgressView()
                                    .tint(T.ink3)
                                    .frame(width: 164, height: 356)
                                    .background(Color.gray.opacity(0.12))
                            @unknown default:
                                Color.gray.opacity(0.18).frame(width: 164, height: 356)
                            }
                        }
                        .frame(maxWidth: 361, maxHeight: 356)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(T.rule, lineWidth: AppStroke.hairline)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .onTapGesture {
                            viewerStartIndex = ScreenshotViewerItem(index: index)
                        }
                    }
                }
                .padding(.horizontal, sidePad + 3)
            }
        }
        .padding(.top, 5)
        .padding(.bottom, 9)
        .fullScreenCover(item: $viewerStartIndex) { item in
            ScreenshotViewer(urls: app.screenshotURLs, startIndex: item.index)
        }
    }

    // MARK: Description

    @ViewBuilder
    private var descriptionSection: some View {
        if let text = app.localizedDescription, !text.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(localized("Description", "الوصف"))
                    .font(T.sans(24, .bold))
                    .foregroundColor(primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(text)
                    .font(T.sans(19, .regular))
                    .foregroundColor(primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, sidePad + 1)
            .padding(.top, 8)
        }
    }

    // MARK: Buttons (30pt capsules)

    private var getButton: some View {
        let isInstalling = isDownloading || store.activeInstallID == app.id
        let isDisabled = app.downloadURL == nil ||
            (store.activeInstallID != nil && store.activeInstallID != app.id)
        return Button {
            guard !isDisabled else { return }
            ForgeInteractionFeedback.playLightHaptic()
            if store.activeInstallID == app.id {
                store.cancelInstallAttempt(app.id)
                isDownloading = false
                isRepeating = false
            } else {
                // Download always means a normal installation. The second-copy path
                // is intentionally available only through the Repeat button.
                ForgeInteractionFeedback.playPressSound()
                store.clearInstalled(app.id)
                startDownload()
            }
        } label: {
            Group {
                if isInstalling {
                    InstallLoadingAnimation(color: lavender)
                } else {
                    Text(localized("Download", "تنزيل"))
                        .font(T.sans(17, .bold))
                        .lineLimit(1)
                }
            }
            .foregroundColor(lavender)
            .padding(.horizontal, 14)
            .frame(minWidth: 77)
            .frame(height: 30)
            .background(Capsule().fill(chipFill))
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.52 : 1)
    }

    private var repeatButton: some View {
        let isBusy = isDownloading || store.activeInstallID != nil
        return Menu {
            // Number of copies to create.
            ForEach(1...5, id: \.self) { count in
                Button("\(count)") {
                    ForgeInteractionFeedback.playLightHaptic()
                    ForgeInteractionFeedback.playPressSound()
                    startCopies(count)
                }
            }
            Divider()
            Button {
                showCustomizeSheet = true
            } label: {
                Label(localized("Customize", "تخصيص"), systemImage: "pencil")
            }
        } label: {
            Text(localized("Repeat", "تكرار"))
                .font(T.sans(17, .bold))
                .lineLimit(1)
                .foregroundColor(.white)
                .padding(.horizontal, 13)
                .frame(minWidth: 56)
                .frame(height: 30)
                .background(Capsule().fill(isBusy ? Color.gray.opacity(0.55) : lavender))
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isBusy)
    }

    private func startDownload(asAdditionalCopy: Bool = false) {
        isDownloading = true
        isRepeating = asAdditionalCopy
        Task {
            await store.download(app, asAdditionalCopy: asAdditionalCopy)
            await MainActor.run {
                isDownloading = false
                isRepeating = false
            }
        }
    }

    /// Creates `count` separately signed copies one after another. A custom
    /// name / bundle ID (from the Customize sheet) is only used for one copy.
    private func startCopies(_ count: Int, customName: String? = nil, customBundleID: String? = nil) {
        isDownloading = true
        isRepeating = true
        Task {
            await MainActor.run { store.installError = nil }
            for _ in 0..<max(count, 1) {
                await store.download(
                    app,
                    asAdditionalCopy: true,
                    customName: customName,
                    customBundleID: customBundleID
                )
                // Stop if the download failed or was cancelled.
                let started = await MainActor.run {
                    store.activeInstallID != nil && store.downloadError == nil && store.installError == nil
                }
                if !started { break }
                // Wait for signing + installing of this copy before the next one.
                while await MainActor.run(body: { store.activeInstallID != nil }) {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    if Task.isCancelled { break }
                }
                let failed = await MainActor.run { store.installError != nil || store.downloadError != nil }
                if failed { break }
            }
            await MainActor.run {
                isDownloading = false
                isRepeating = false
            }
        }
    }

    private var appIcon: some View {
        AsyncImage(url: app.iconURL) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: .fill)
            default:
                Image(systemName: "app.fill")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundColor(T.accent2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white)
            }
        }
        .frame(width: 98, height: 98)
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 23, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
        }
    }
}

struct ScreenshotViewerItem: Identifiable {
    let id = UUID()
    let index: Int
}

/// Full-screen screenshot viewer: black background, "n / total" counter
/// on the left, close button on the right, swipe between all screenshots.
struct ScreenshotViewer: View {
    let urls: [URL]
    let startIndex: Int

    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @State private var selection: Int

    init(urls: [URL], startIndex: Int) {
        self.urls = urls
        self.startIndex = startIndex
        // Open directly on the tapped screenshot so the counter shows its
        // real position (tap the 3rd → "3 / N"), not always "1".
        let safe = urls.isEmpty ? 0 : min(max(startIndex, 0), urls.count - 1)
        _selection = State(initialValue: safe)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            TabView(selection: $selection) {
                ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                        case .failure:
                            Image(systemName: "photo")
                                .font(.system(size: 40))
                                .foregroundColor(.gray)
                        case .empty:
                            ProgressView().tint(.white)
                        @unknown default:
                            EmptyView()
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 70)
                    .padding(.bottom, 20)
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // Next screenshot comes in by swiping from right to left.
            .environment(\.layoutDirection, .leftToRight)

            HStack {
                // Counter: neutral glass capsule, no app accent colors.
                Text("\(selection + 1) / \(urls.count)")
                    .font(.system(size: 17, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .viewerGlass(Capsule())

                Spacer()

                // Close: round glass X instead of the tinted text button.
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .viewerGlass(Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AppLanguage.usesArabicScript(languageCode) ? "إغلاق" : "Close")
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 18)
            .padding(.top, 8)
        }
    }
}


/// Colorless glass for the screenshot viewer controls. Uses native Liquid
/// Glass on iOS 26+, and a dark frosted material with a soft rim before that.
/// Deliberately ignores the app accent color.
private struct ViewerGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !reduceTransparency {
            content
                .glassEffect(.clear.interactive(), in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay {
                    shape.fill(
                        LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.03)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .allowsHitTesting(false)
                }
                .overlay {
                    shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                }
                .environment(\.colorScheme, .dark)
        }
    }
}

private extension View {
    func viewerGlass<S: InsettableShape>(_ shape: S) -> some View {
        modifier(ViewerGlassModifier(shape: shape))
    }
}

// MARK: - Repeat > Customize sheet

/// "Customize" sheet opened from the Repeat menu: edit the app name and the
/// Bundle ID of the copy, then Save starts the download.
struct RepeatCustomizeSheet: View {
    let defaultName: String
    let originalBundleID: String
    let onSave: (_ name: String, _ bundleID: String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var name = ""
    @State private var bundleID = ""

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var glyph: Color { T.isDark ? .white : .black }
    private var cardFill: Color {
        T.isDark ? Color(red: 0.17, green: 0.17, blue: 0.18) : Color(white: 0.93)
    }
    private var sheetFill: Color {
        T.isDark ? Color(red: 0.11, green: 0.11, blue: 0.12) : Color(red: 0.95, green: 0.95, blue: 0.97)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            VStack(spacing: 12) {
                Text(tr("Customize", "تخصيص", "ڕێکخستن"))
                    .font(T.sans(17, .semibold))
                    .foregroundColor(T.ink3)
                    .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
                    .padding(.horizontal, 36)
                    .environment(\.layoutDirection, .leftToRight)

                VStack(spacing: 0) {
                    TextField(defaultName, text: $name)
                        .font(T.sans(16, .medium))
                        .foregroundColor(T.ink)
                        .autocorrectionDisabled()
                        .frame(height: 48)
                    Rectangle()
                        .fill(T.rule)
                        .frame(height: 1)
                    TextField(originalBundleID.isEmpty ? "com.example.app" : originalBundleID, text: $bundleID)
                        .font(T.sans(16, .medium))
                        .foregroundColor(T.ink)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .frame(height: 48)
                }
                .padding(.horizontal, 18)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(cardFill))
                .padding(.horizontal, 18)
                .environment(\.layoutDirection, .leftToRight)

                Text(tr("You can edit the app name and Bundle ID as you like.",
                        "يمكنك تعديل اسم التطبيق و Bundle ID حسب ما تريد",
                        "دەتوانیت ناوی بەرنامە و Bundle ID بگۆڕیت"))
                    .font(T.sans(13, .medium))
                    .foregroundColor(T.ink3)
                    .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
                    .padding(.horizontal, 36)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .padding(.top, 22)
            Spacer(minLength: 0)
        }
        .background(sheetFill.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationCornerRadius(34)
        .onAppear {
            if name.isEmpty { name = defaultName }
            if bundleID.isEmpty { bundleID = originalBundleID }
        }
    }

    private var topBar: some View {
        let cancelButton = glassButton(tr("Cancel", "إلغاء", "پاشگەزبوونەوە")) { dismiss() }
        let saveButton = glassButton(tr("Save", "حفظ", "پاشەکەوتکردن")) { saveChanges() }
        return ZStack {
            Text(tr("Customize", "تخصيص", "ڕێکخستن"))
                .font(T.sans(16.5, .bold))
                .foregroundColor(T.ink)
            HStack {
                // Arabic: Save on the left, Cancel on the right. English: mirrored.
                if isArabic {
                    saveButton
                    Spacer(minLength: 8)
                    cancelButton
                } else {
                    cancelButton
                    Spacer(minLength: 8)
                    saveButton
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 18)
        .padding(.top, 18)
    }

    private func glassButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(T.sans(17, .bold))
                .foregroundColor(glyph)
                .padding(.horizontal, 15)
                .frame(height: 39)
                .fLiquidGlassPill(in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }

    private func saveChanges() {
        let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let typedBundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        // Keeping the original Bundle ID would overwrite the original app, so in
        // that case a unique copy identifier is generated automatically.
        let customBundle = (typedBundle.isEmpty || typedBundle == originalBundleID) ? nil : typedBundle
        dismiss()
        onSave(finalName.isEmpty ? defaultName : finalName, customBundle)
    }
}


// MARK: - Liquid Glass backdrop for the app-detail top bar
// Glass lives in a background layer that never takes touches, so the buttons
// on top keep working. iOS 26+ = native Liquid Glass, older = ultra-thin material.

private struct DetailGlassBackdrop<S: InsettableShape>: View {
    let shape: S
    let fallbackFill: Color
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if #available(iOS 26.0, *), !reduceTransparency {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(fallbackFill))
                    .overlay(shape.stroke(Color.white.opacity(0.12), lineWidth: 0.5))
            }
        }
        .allowsHitTesting(false)
    }
}
