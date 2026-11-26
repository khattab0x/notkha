import SwiftUI

/// Small Liquid Glass pill shown at the top of the Apps tab:
/// Settings (gear) + App Library (grid) as two separate buttons.
struct TopActionPill: View {
    let onSettings: () -> Void
    let onLibrary: () -> Void
    /// Width of each of the two buttons, total height and icon size.
    /// Defaults give the reference size (about 113 x 44 pt).
    var buttonWidth: CGFloat = 52.5
    var height: CGFloat = 44
    var iconSize: CGFloat = 20

    @Environment(\.forgeTheme) private var T

    var body: some View {
        HStack(spacing: 0) {
            pillButton(symbol: "gearshape.2", label: "Settings", action: onSettings)
            pillButton(symbol: "square.grid.2x2", label: "App Library", action: onLibrary)
        }
        .padding(.horizontal, 4)
        .frame(height: height)
        .fNavigationGlass(in: Capsule())
        // Keep gear on the physical left and grid on the physical right in
        // every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func pillButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: buttonWidth, height: height)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(label)
    }
}

/// Presents Settings and the App Library as sheets. Shared by every screen
/// that shows `TopActionPill`.
private struct TopActionSheetsModifier: ViewModifier {
    @Binding var showSettings: Bool
    @Binding var showLibrary: Bool
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var installer: InstallController

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showSettings) {
                SettingsView(showsCloseButton: true)
                    .liquidGlassSheet()
            }
            .sheet(isPresented: $showLibrary) {
                LibraryView { record in
                    installer.install(ipa: history.outputURL(for: record),
                                      bundleId: record.bundleId,
                                      version: record.version)
                }
                .liquidGlassSheet()
            }
    }
}

extension View {
    func topActionSheets(showSettings: Binding<Bool>, showLibrary: Binding<Bool>) -> some View {
        modifier(TopActionSheetsModifier(showSettings: showSettings, showLibrary: showLibrary))
    }
}
