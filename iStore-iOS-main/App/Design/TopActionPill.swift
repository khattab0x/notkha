import SwiftUI

/// Small Liquid Glass pill shown at the top of the Apps tab:
/// Settings (gear) + App Library (grid) as two separate buttons.
struct TopActionPill: View {
    let onSettings: () -> Void
    let onLibrary: () -> Void

    @Environment(\.forgeTheme) private var T

    var body: some View {
        HStack(spacing: 0) {
            pillButton(symbol: "gearshape.2", label: "Settings", action: onSettings)
            pillButton(symbol: "square.grid.2x2", label: "App Library", action: onLibrary)
        }
        .padding(.horizontal, 4)
        .frame(height: 44)
        .fNavigationGlass(in: Capsule())
        // Keep gear on the physical left and grid on the physical right in
        // every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func pillButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(T.isDark ? .white : .black)
                .frame(width: 50, height: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
        .accessibilityLabel(label)
    }
}
