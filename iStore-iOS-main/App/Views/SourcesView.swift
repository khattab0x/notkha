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

    private var isArabic: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredRepos: [Repository] {
        guard !query.isEmpty else { return store.repositories }
        return store.repositories.filter {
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
                    Section {
                        if query.isEmpty {
                            yourSourcesRow
                        }
                        ForEach(filteredFeatured) { featuredRow($0) }
                        repositoriesHeader
                        if filteredRepos.isEmpty {
                            emptyState
                        } else {
                            ForEach(filteredRepos) { repoRow($0) }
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

    private var titleHeader: some View {
        let title = Text(tr("Sources", "المصادر", "سەرچاوەکان"))
            .font(T.sans(40, .bold))
            .foregroundColor(T.ink)
        let plus = Button {
            showAddSheet = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 44, height: 44)
                .fNavigationGlass(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(tr("Add Source", "إضافة مصدر", "زیادکردنی سەرچاوە"))
        let pill = TopActionPill(
            onSettings: { showSettings = true },
            onLibrary: { showLibrary = true }
        )
        return HStack(spacing: 8) {
            // Arabic: [+] [pill] … title (right). English: mirrored.
            if isArabic {
                plus
                pill
                Spacer(minLength: 8)
                title
            } else {
                title
                Spacer(minLength: 8)
                pill
                plus
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, T.pad)
        .padding(.top, 24)
        .padding(.bottom, 16)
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

    private var yourSourcesRow: some View {
        sourceRowShell(
            icon: AnyView(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.gray.opacity(0.55))
                    .frame(width: 54, height: 54)
                    .overlay {
                        Image(systemName: "globe")
                            .font(.system(size: 28, weight: .regular))
                            .foregroundColor(.white.opacity(0.9))
                    }
            ),
            title: tr("Your Sources", "مصادرك", "سەرچاوەکانت"),
            subtitle: tr("View all apps from your sources",
                         "عرض جميع التطبيقات من مصادرك",
                         "پیشاندانی هەموو بەرنامەکان لە سەرچاوەکانت"),
            showsPlus: false,
            onPlus: {},
            action: {
                onShowAllApps()
                dismiss() // no-op in the tab, closes the sheet opened from Sign
            }
        )
    }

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
        .contextMenu {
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
            Text("\(store.repositories.count)")
                .font(T.sans(16, .semibold))
                .foregroundColor(T.ink3)
                .padding(.horizontal, 12)
                .frame(minWidth: 36, minHeight: 30)
                .background(Capsule().fill(T.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.07)))
        }
        .padding(.horizontal, T.pad)
        .padding(.top, 28)
        .padding(.bottom, 8)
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

    private let peach = Color(hex: "F4B8A0")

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
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Source URL", "رابط المصدر", "بەستەری سەرچاوە"))
                        .font(T.sans(22, .bold))
                        .foregroundColor(T.ink)
                        .padding(.horizontal, 19)
                        .padding(.top, 8)

                    urlField

                    if let errorText {
                        Text(errorText)
                            .font(T.sans(12, .medium))
                            .foregroundColor(T.bad)
                            .padding(.horizontal, 19)
                    }

                    footnote(tr("The only supported repositories are AltStore repositories.",
                                "المستودعات المدعومة الوحيدة هي مستودعات AltStore.",
                                "تەنها کۆگاکانی AltStore پشتگیری دەکرێن."))

                    actionsCard
                        .padding(.top, 14)

                    footnote(tr("Import is supported from KravaSign/MapleSign and ESign.",
                                "يدعم الاستيراد من KravaSign/MapleSign و ESign.",
                                "هاوردەکردن لە KravaSign/MapleSign و ESign پشتگیری دەکرێت."))
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(sheetColor.ignoresSafeArea())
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
            Text(tr("Add Source", "اضافة مصدر", "زیادکردنی سەرچاوە"))
                .font(T.sans(16, .bold))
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
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 10)
    }

    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 40, height: 40)
                .fNavigationGlass(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(tr("Close", "إغلاق", "داخستن"))
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(tr("Save", "حفظ", "پاشەکەوتکردن"))
                .font(T.sans(16, .bold))
                .foregroundColor((T.isDark ? Color.white : Color.black).opacity(isEmpty ? 0.35 : 1))
                .padding(.horizontal, 16)
                .frame(height: 40)
                .fNavigationGlass(in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isEmpty)
    }

    private var urlField: some View {
        ZStack(alignment: .leading) {
            if urlText.isEmpty {
                Text(tr("Enter source URL", "أدخل رابط المصدر", "بەستەری سەرچاوە بنووسە"))
                    .font(T.sans(16, .medium))
                    .foregroundColor(T.ink3)
                    .allowsHitTesting(false)
            }
            TextField("", text: $urlText)
                .font(T.sans(16, .semibold))
                .foregroundColor(T.ink)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($fieldFocused)
                .onSubmit { if !isEmpty { save() } }
                .onChange(of: urlText) { _ in errorText = nil }
        }
        .padding(.horizontal, 19)
        .frame(height: 48)
        .background(Capsule().fill(cardFill))
    }

    private var actionsCard: some View {
        VStack(spacing: 0) {
            actionRow(symbol: "square.and.arrow.down",
                      title: tr("Import", "استيراد", "هاوردەکردن")) {
                fieldFocused = false
                showImporter = true
            }
            Rectangle()
                .fill(T.rule)
                .frame(height: 1)
                .padding(.leading, 20 + 22 + 12)
                .padding(.trailing, 18)
            actionRow(symbol: "doc.on.doc",
                      title: tr("Export", "تصدير", "هەناردەکردن")) {
                fieldFocused = false
                exportSources()
            }
        }
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(cardFill))
    }

    private func actionRow(symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundColor(peach)
                    .frame(width: 22)
                Text(title)
                    .font(T.sans(16, .semibold))
                    .foregroundColor(peach)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(T.sans(12, .medium))
            .foregroundColor(T.ink3)
            .padding(.horizontal, 19)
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
                : tr("No new sources found", "لم يتم العثور على مصادر جديدة", "هیچ سەرچاوەیەکی نوێ نەدۆزرایەوە")
        )
        if added > 0 { dismiss() }
    }

    private func exportSources() {
        guard !store.repositories.isEmpty else {
            TopBannerCenter.shared.show(tr("No sources to export", "لا توجد مصادر للتصدير", "هیچ سەرچاوەیەک نییە بۆ هەناردەکردن"))
            return
        }
        let payload: [String: Any] = [
            "sources": store.repositories.map { ["name": $0.name, "url": $0.url.absoluteString] }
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

/// Sheet listing one repository's apps with a per-app download ("Get") action.
struct RepoDetailSheet: View {
    let repo: Repository

    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var selectedApp: RepoApp?

    var body: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    VStack(spacing: 0) {
                        content
                    }
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .background { ForgeBackdrop() }
                .navigationTitle(repo.name)
                .navigationBarTitleDisplayMode(.inline)
                .refreshable { await store.refresh(repo) }
                .sheet(item: $selectedApp) { app in
                    RepoAppDetailSheet(app: app)
                }
            }
        }
        .floatingGlassBackButton(action: { dismiss() })
        .presentationDetents([.large])
        .task { if store.catalog[repo.id] == nil { await store.refresh(repo) } }
    }

    @ViewBuilder
    private var content: some View {
        if let source = store.catalog[repo.id] {
            if source.apps.isEmpty {
                message(icon: "tray", "This source has no apps.")
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(source.apps) { app in
                        appRow(app)
                    }
                }
                .padding(.horizontal, T.pad)
                .padding(.top, 8)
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

    private func appRow(_ app: RepoApp) -> some View {
        HStack(spacing: 14) {
            Button {
                selectedApp = app
            } label: {
                HStack(spacing: 14) {
                    CachedAppIcon(url: app.iconURL, size: 54, cornerRadius: 13)

                    Text(app.name)
                        .font(T.sans(20, .bold))
                        .foregroundColor(T.ink)
                        .lineLimit(1)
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

    private func installButton(_ app: RepoApp) -> some View {
        let isLoading = store.activeInstallID == app.id
        let isArabic = AppLanguage.usesArabicScript(languageCode)
        let isDisabled = app.downloadURL == nil ||
            (store.activeInstallID != nil && store.activeInstallID != app.id)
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
                    InstallLoadingAnimation(color: .white)
                } else {
                    Text(isArabic ? "تثبيت" : "GET")
                        .font(T.sans(isArabic ? 18 : 16, .bold))
                }
            }
            .foregroundColor(.white)
            .frame(width: 70, height: 32)
            .background(Color(red: 0.15, green: 0.35, blue: 0.93), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.52 : 1)
    }
}

/// Detail page for a source app. Sizes are measured from the reference
/// design (iPhone, 393pt wide): hero 200pt, icon 98pt, 30pt capsule buttons,
/// 32pt info boxes, 361x203 screenshot cards.
struct RepoAppDetailSheet: View {
    let app: RepoApp

    @EnvironmentObject private var store: RepositoryStore
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @AppStorage("favorites.ids") private var favoritesRaw = ""

    @State private var isDownloading = false
    @State private var isRepeating = false
    @State private var showReinstallConfirmation = false
    @State private var viewerStartIndex: ScreenshotViewerItem?

    private let lavender = Color(red: 0.67, green: 0.58, blue: 0.86)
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
        .alert(
            AppLanguage.usesArabicScript(languageCode) ? "تكرار التطبيق" : "Repeat app",
            isPresented: $showReinstallConfirmation
        ) {
            Button(AppLanguage.usesArabicScript(languageCode) ? "تكرار" : "Repeat") {
                startDownload(asAdditionalCopy: true)
            }
            Button(AppLanguage.usesArabicScript(languageCode) ? "إلغاء" : "Cancel", role: .cancel) {}
        } message: {
            Text(AppLanguage.usesArabicScript(languageCode)
                 ? "سيتم إنشاء نسخة مستقلة جديدة بمعرّف مختلف عن التطبيق الأصلي. يمكنك تكرارها أكثر من مرة."
                 : "A new independent copy with a different bundle identifier will be created. You can repeat it multiple times.")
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
        return ZStack {
            Text(app.name.isEmpty ? "Untitled" : app.name)
                .font(T.sans(17, .bold))
                .foregroundColor(primaryText)
                .lineLimit(1)
                .padding(.horizontal, 90)

            HStack {
                HStack(spacing: 22) {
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
                .background { DetailGlassBackdrop(shape: Capsule(), fallbackFill: chipFill) }

                Spacer(minLength: 0)

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(primaryText)
                        .frame(width: 39, height: 39)
                        .background { DetailGlassBackdrop(shape: Circle(), fallbackFill: chipFill) }
                        .contentShape(Circle())
                }
                .buttonStyle(GlassTactileButtonStyle())
                .accessibilityLabel("Back")
            }
            .padding(.horizontal, 18)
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
                if isInstalling && !isRepeating {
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
        return Button {
            guard !isBusy else { return }
            ForgeInteractionFeedback.playLightHaptic()
            ForgeInteractionFeedback.playPressSound()
            showReinstallConfirmation = true
        } label: {
            Group {
                if isRepeating {
                    InstallLoadingAnimation(color: .white)
                } else {
                    Text(localized("Repeat", "تكرار"))
                        .font(T.sans(17, .bold))
                        .lineLimit(1)
                }
            }
            .foregroundColor(.white)
            .padding(.horizontal, 13)
            .frame(minWidth: 56)
            .frame(height: 30)
            .background(Capsule().fill(lavender))
            .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .disabled(isBusy)
        .opacity(isBusy ? 0.48 : 1)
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
    @State private var selection: Int = 0

    private let lavender = Color(red: 0.67, green: 0.58, blue: 0.86)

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
            .environment(\.layoutDirection, .leftToRight)

            HStack {
                Text("\(selection + 1) / \(urls.count)")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.14), in: Capsule())

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Text(AppLanguage.usesArabicScript(languageCode) ? "إغلاق" : "Close")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(lavender)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 18)
            .padding(.top, 8)
        }
        .onAppear { selection = startIndex }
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
