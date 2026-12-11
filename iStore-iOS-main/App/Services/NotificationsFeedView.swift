import SwiftUI

/// Notifications screen opened by the bell button in the Apps tab.
///
/// Compact centered title, round glass back button, then one row per event:
/// app icon on the right (Arabic / Kurdish) or left (English), bold title with
/// a one-line description under it, and the relative time with a chevron on the
/// opposite side. A new app or a new version found in a source adds a row.
struct NotificationsFeedView: View {
    @EnvironmentObject private var repositories: RepositoryStore
    @ObservedObject private var feed = NotificationFeed.shared
    @Environment(\.forgeTheme) private var T
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue

    @State private var selectedApp: RepoApp?

    private let iconSize: CGFloat = 46
    private let iconGap: CGFloat = 13
    private let sidePadding: CGFloat = 20

    private var isRTL: Bool { AppLanguage.usesArabicScript(languageCode) }

    private func tr(_ en: String, _ ar: String, _ ku: String? = nil) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar, ku: ku)
    }

    private var allApps: [RepoApp] {
        repositories.repositories.flatMap { repositories.catalog[$0.id]?.apps ?? [] } + TodayStore.cachedApps()
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, sidePadding)
                        .padding(.bottom, 11)

                    if feed.items.isEmpty {
                        emptyState
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(feed.items) { item in
                                row(item)
                            }
                            divider
                        }
                        .padding(.horizontal, sidePadding)
                    }
                }
                .padding(.top, 1)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden)
            .background { ForgeBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $selectedApp) { app in
                RepoAppDetailSheet(app: app)
            }
            .onAppear {
                feed.pruneExpired()
                feed.markAllRead()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                feed.pruneExpired()
            }
        }
    }

    // MARK: Header

    private var header: some View {
        let back = GlassBackButton(action: { dismiss() })

        return ZStack {
            Text(tr("Notifications", "الإشعارات", "ئاگادارکردنەوەکان"))
                .font(T.sans(18, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)

            HStack {
                // Arabic: back button on the right. English: on the left.
                if isRTL {
                    Spacer(minLength: 8)
                    back
                } else {
                    back
                    Spacer(minLength: 8)
                }
            }
        }
        .frame(height: 44)
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: Rows

    private var divider: some View {
        Rectangle()
            .fill(T.rule)
            .frame(height: AppStroke.hairline)
            // The line stops under the text, not under the icon.
            .padding(isRTL ? .trailing : .leading, iconSize + iconGap)
            .environment(\.layoutDirection, .leftToRight)
    }

    private func row(_ item: FeedNotification) -> some View {
        let icon = CachedAppIcon(url: item.iconURL, size: iconSize, cornerRadius: 11)

        let texts = VStack(alignment: isRTL ? .trailing : .leading, spacing: 0) {
            Text(verbatim: title(for: item))
                .font(T.sans(18, .bold))
                .foregroundColor(T.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(verbatim: message(for: item))
                .font(T.sans(15, .medium))
                .foregroundColor(T.ink3)
                .lineLimit(2)
                .multilineTextAlignment(isRTL ? .trailing : .leading)
        }

        let trailingInfo = HStack(spacing: 12) {
            if isRTL {
                Image(systemName: "chevron.left")
                Text(verbatim: relativeTime(item.date))
            } else {
                Text(verbatim: relativeTime(item.date))
                Image(systemName: "chevron.right")
            }
        }
        .font(T.sans(12, .semibold))
        .foregroundColor(T.ink3)
        .lineLimit(1)
        .fixedSize()

        return VStack(spacing: 0) {
            divider
            Button {
                ForgeInteractionFeedback.playLightHaptic()
                selectedApp = allApps.first { $0.favoriteKey == item.appKey }
            } label: {
                HStack(spacing: iconGap) {
                    if isRTL {
                        trailingInfo
                        Spacer(minLength: 8)
                        texts
                        icon
                    } else {
                        icon
                        texts
                        Spacer(minLength: 8)
                        trailingInfo
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.vertical, 14)
                .frame(minHeight: 92)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button(role: .destructive) {
                    feed.remove(item)
                } label: {
                    Label(tr("Delete", "حذف", "سڕینەوە"), systemImage: "trash")
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "bell")
                .font(.system(size: 30, weight: .semibold))
                .foregroundColor(T.ink3)
            Text(tr("No notifications yet", "لا توجد إشعارات", "هیچ ئاگادارکردنەوەیەک نییە"))
                .font(T.sans(18, .bold))
                .foregroundColor(T.ink)
            Text(tr("New apps and updates from your sources will appear here.",
                    "التطبيقات الجديدة والتحديثات من مصادرك ستظهر هنا.",
                    "بەرنامە نوێکان و نوێکارییەکان لێرە دەردەکەون."))
                .font(T.sans(15, .medium))
                .foregroundColor(T.ink3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.top, 120)
    }

    // MARK: Text

    private func title(for item: FeedNotification) -> String {
        switch item.kind {
        case .appAdded:
            return "📦 " + tr("New app available", "تطبيق جديد متاح", "بەرنامەیەکی نوێ بەردەستە")
        case .appUpdated:
            return "🔄 " + tr("Update available", "تحديث جديد متاح", "نوێکارییەک بەردەستە")
        }
    }

    private func message(for item: FeedNotification) -> String {
        switch item.kind {
        case .appAdded:
            return tr("\(item.appName) was added to the store",
                      "تم إضافة \(item.appName) إلى المتجر",
                      "\(item.appName) زیادکرا بۆ فرۆشگا")
        case .appUpdated:
            let version = item.version ?? ""
            return tr("\(item.appName) was updated to version \(version)",
                      "تم تحديث \(item.appName) إلى الإصدار \(version)",
                      "\(item.appName) نوێکرایەوە بۆ وەشانی \(version)")
        }
    }

    private func relativeTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = (AppLanguage(rawValue: languageCode) ?? .english).locale
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
