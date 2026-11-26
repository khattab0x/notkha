import SwiftUI

/// Small Liquid Glass pill shown at the top of the Apps tab:
/// Settings (gear) + App Library (grid) as two separate buttons.
struct TopActionPill: View {
    let onSettings: () -> Void
    let onLibrary: () -> Void
    /// Width of each of the two buttons, total height and icon size.
    /// Defaults give the bigger reference size (about 132 x 52 pt).
    var buttonWidth: CGFloat = 62
    var height: CGFloat = 52
    var iconSize: CGFloat = 24

    @Environment(\.forgeTheme) private var T

    var body: some View {
        HStack(spacing: 0) {
            pillButton(symbol: "gearshape.2", label: "Settings", action: onSettings)
            pillButton(symbol: "square.grid.2x2", label: "App Library", action: onLibrary)
        }
        .padding(.horizontal, 4)
        .frame(height: height)
        .fTranslucentGlass(in: Capsule())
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


// MARK: - Translucent gray glass (top buttons)

/// Translucent gray glass like the reference: a thin material with a soft
/// white tint, a light sheen at the top and a thin bright rim. Used by the
/// Settings / Library pill and the "+" button.
private struct TranslucentGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.forgeTheme) private var T

    func body(content: Content) -> some View {
        let dark = T.isDark
        content
            .background {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(Color.white.opacity(dark ? 0.10 : 0.35)))
                    .overlay(
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(dark ? 0.10 : 0.20), location: 0.0),
                                    .init(color: .clear, location: 0.6)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    )
                    .allowsHitTesting(false)
            }
            .overlay {
                shape
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(dark ? 0.32 : 0.55),
                                .white.opacity(dark ? 0.06 : 0.12),
                                .white.opacity(dark ? 0.16 : 0.28)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(dark ? 0.30 : 0.10), radius: 8, y: 3)
    }
}

extension View {
    func fTranslucentGlass<S: InsettableShape>(in shape: S) -> some View {
        modifier(TranslucentGlassModifier(shape: shape))
    }
}
