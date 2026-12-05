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
        .fLiquidGlassPill(in: Capsule())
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
            .onChange(of: showSettings) { isShown in
                guard isShown else { return }
                showSettings = false
                router.isPresented = false
                router.isSettingsPresented = true
            }
            .onChange(of: showLibrary) { isShown in
                guard isShown else { return }
                showLibrary = false
                router.isSettingsPresented = false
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


// MARK: - Gray glass (same look as the Apps-tab capsule)

/// Frosted gray glass matching the Apps-tab capsule in the reference
/// screenshot: a thin material, a gray tint that goes from lighter on the
/// left (about #585858) to darker on the right (about #353535), a soft top
/// sheen and a thin bright rim. Used by the round "+" button in Sources.
private struct GrayGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.forgeTheme) private var T

    func body(content: Content) -> some View {
        let dark = T.isDark
        content
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(
                        // Horizontal gray tint: lighter -> darker.
                        shape.fill(
                            LinearGradient(
                                colors: dark
                                    ? [Color.white.opacity(0.30), Color.white.opacity(0.17)]
                                    : [Color.white.opacity(0.55), Color.white.opacity(0.30)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    )
                    .overlay(
                        // Soft light at the top edge.
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(dark ? 0.10 : 0.25), location: 0.0),
                                    .init(color: .clear, location: 0.55)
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
                                .white.opacity(dark ? 0.50 : 0.80),
                                .white.opacity(dark ? 0.10 : 0.20),
                                .white.opacity(dark ? 0.24 : 0.40)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(dark ? 0.22 : 0.08), radius: 6, y: 2)
    }
}

extension View {
    func fGrayGlass<S: InsettableShape>(in shape: S) -> some View {
        modifier(GrayGlassModifier(shape: shape))
    }
}


// MARK: - Glass pill (every capsule / circle button)

/// Real, colorless iOS 26 Liquid Glass for every capsule and circle button
/// (bell, download, filter, Settings / Library pill, "+", back, Edit ...).
///
/// It uses `.clear` glass: no dark tint and no manual fill, so the button is
/// truly transparent and only shows the system refraction + edge light.
/// Below iOS 26 (or with Reduce Transparency) a light frosted material with a
/// thin rim is used instead - never a solid dark-gray fill.
private let pillNativeGlassEnabled = true

private struct LiquidGlassPillModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.forgeTheme) private var T
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if pillNativeGlassEnabled, #available(iOS 26.0, *), !reduceTransparency {
            content.glassEffect(.clear.interactive(), in: shape)
        } else {
            fallback(content)
        }
    }

    /// Transparent frosted glass: thin material + a soft top sheen + a thin
    /// bright rim. No opaque gray/black fill.
    private func fallback(_ content: Content) -> some View {
        let dark = T.isDark
        return content
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(dark ? 0.14 : 0.30), location: 0.0),
                                    .init(color: .white.opacity(dark ? 0.03 : 0.08), location: 0.55),
                                    .init(color: .clear, location: 1.0)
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
                                .white.opacity(dark ? 0.38 : 0.70),
                                .white.opacity(dark ? 0.06 : 0.15),
                                .white.opacity(dark ? 0.18 : 0.32)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(dark ? 0.18 : 0.08), radius: 6, y: 2)
    }
}

extension View {
    func fLiquidGlassPill<S: InsettableShape>(in shape: S) -> some View {
        modifier(LiquidGlassPillModifier(shape: shape))
    }
}
