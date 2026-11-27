import SwiftUI

/// Small Liquid Glass pill shown at the top of the Apps tab:
/// Settings (gear) + App Library (grid) as two separate buttons.
struct TopActionPill: View {
    let onSettings: () -> Void
    let onLibrary: () -> Void
    /// Width of each of the two buttons, total height and icon size.
    /// Defaults match the reference screenshot (about 118 x 46 pt).
    var buttonWidth: CGFloat = 55
    var height: CGFloat = 46
    var iconSize: CGFloat = 22

    @Environment(\.forgeTheme) private var T

    var body: some View {
        HStack(spacing: 0) {
            pillButton(symbol: "gearshape.2", label: "Settings", action: onSettings)
            pillButton(symbol: "square.grid.2x2", label: "App Library", action: onLibrary)
        }
        .padding(.horizontal, 4)
        .frame(height: height)
        .fLiquidGlassPill()
        // Keep gear on the physical left and grid on the physical right in
        // every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func pillButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: iconSize, weight: .bold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: buttonWidth, height: height)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(label)
    }
}

/// Presents Settings as a sheet and opens the full-screen Library through
/// `LibraryRouter`. Shared by every screen that shows `TopActionPill`.
private struct TopActionSheetsModifier: ViewModifier {
    @Binding var showSettings: Bool
    @Binding var showLibrary: Bool
    @EnvironmentObject private var router: LibraryRouter

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showSettings) {
                SettingsView(showsCloseButton: true)
                    .liquidGlassSheet()
            }
            .onChange(of: showLibrary) { isShown in
                guard isShown else { return }
                showLibrary = false
                router.isPresented = true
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


// MARK: - Liquid Glass pill (Settings / Library)

/// Fallback (iOS < 26 or Reduce Transparency): opaque dark-gray capsule with a faint top-to-bottom gradient and a thin
/// light rim, matching the reference screenshot (about #373737 in dark mode).
/// Real iOS 26 Liquid Glass for the pill only. The project-wide flag in
/// GlassEffects.swift is off, so this local flag controls just this control.
/// Set it to false to go back to the gray fallback everywhere.
private let pillNativeGlassEnabled = true

private struct LiquidGlassPillModifier: ViewModifier {
    @Environment(\.forgeTheme) private var T
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if pillNativeGlassEnabled, #available(iOS 26.0, *), !reduceTransparency {
            content.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            fallback(content)
        }
    }

    private func fallback(_ content: Content) -> some View {
        let dark = T.isDark
        return content
            .background {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: dark
                                ? [Color(white: 0.26), Color(white: 0.205)]
                                : [Color(white: 0.94), Color(white: 0.88)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .allowsHitTesting(false)
            }
            .overlay {
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(dark ? 0.28 : 0.70),
                                .white.opacity(dark ? 0.05 : 0.15),
                                .white.opacity(dark ? 0.10 : 0.30)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(dark ? 0.25 : 0.10), radius: 6, y: 2)
    }
}

extension View {
    func fLiquidGlassPill() -> some View {
        modifier(LiquidGlassPillModifier())
    }
}
