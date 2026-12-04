import SwiftUI
import UIKit

/// Sizes shared by the custom tab bar and the screens that sit above it.
enum ForgeTabBarMetrics {
    /// Height of the capsule itself (+ its bottom gap).
    static let height: CGFloat = 70
    /// Bottom padding for full-screen overlays (Library / Settings) so the
    /// bar stays visible and tappable underneath them.
    static let clearance: CGFloat = 84
}

struct ForgeTabBarItem: Identifiable, Equatable {
    enum Icon: Equatable {
        case system(String)
        case asset(String)
    }
    let id: Int          // same value as the TabView tag
    let title: String
    let icon: Icon
}

/// Floating glass capsule tab bar (like the iOS 26 one) with its own fixed
/// tint: translucent, but its colour does not follow the page behind it.
struct ForgeCapsuleTabBar: View {
    let items: [ForgeTabBarItem]
    @Binding var selection: Int
    var accent: Color

    @Environment(\.colorScheme) private var scheme
    @Namespace private var pillNamespace

    private var isDark: Bool { scheme == .dark }

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    // ── Colours: change these to restyle the bar ───────────────────────
    /// Fixed tint of the glass. Same colour whatever is behind the bar.
    private var glassTint: Color { isDark ? Color(white: 0.16).opacity(0.38) : Color.white.opacity(0.35) }
    private var selectedPill: Color { isDark ? Color.black.opacity(0.32) : Color.black.opacity(0.07) }
    private var idleColor: Color { isDark ? Color.white.opacity(0.92) : Color(white: 0.25) }
    // ───────────────────────────────────────────────────────────────────

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                button(for: item)
            }
        }
        .padding(6)
        .background(barBackground)
        .padding(.horizontal, 22)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var barBackground: some View {
        let shape = Capsule(style: .continuous)
        if #available(iOS 26.0, *), !reduceTransparency {
            // Real Liquid Glass, but with a fixed tint so it keeps its own
            // colour instead of changing with the page behind it.
            Color.clear
                .glassEffect(.regular.tint(glassTint), in: shape)
                .overlay(edge(shape))
                .shadow(color: .black.opacity(isDark ? 0.35 : 0.12), radius: 16, x: 0, y: 6)
        } else {
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(glassTint))
                .overlay(edge(shape))
                .shadow(color: .black.opacity(isDark ? 0.35 : 0.12), radius: 16, x: 0, y: 6)
        }
    }

    private func edge(_ shape: Capsule) -> some View {
        shape
            .strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(isDark ? 0.28 : 0.8), .white.opacity(0.04)],
                    startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 0.7)
            .allowsHitTesting(false)
    }

    private func button(for item: ForgeTabBarItem) -> some View {
        let selected = item.id == selection
        return Button {
            guard !selected else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            selection = item.id
        } label: {
            VStack(spacing: 3) {
                icon(for: item.icon)
                    .frame(height: 24)
                Text(item.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(selected ? accent : idleColor)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background {
                if selected {
                    Capsule(style: .continuous)
                        .fill(selectedPill)
                        .matchedGeometryEffect(id: "selectedPill", in: pillNamespace)
                }
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    @ViewBuilder
    private func icon(for icon: ForgeTabBarItem.Icon) -> some View {
        switch icon {
        case .system(let name):
            Image(systemName: name)
                .font(.system(size: 21, weight: .semibold))
        case .asset(let name):
            Image(name)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
        }
    }
}
