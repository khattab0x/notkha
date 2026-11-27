import SwiftUI
import UIKit

/// Top banner in the style of a system notification ("iStore" + message).
/// It lives in its own transparent window, so it shows above sheets too.
/// Swipe it up (or tap it) to dismiss; touches outside it go to the app.
@MainActor
final class TopBannerCenter: ObservableObject {
    static let shared = TopBannerCenter()

    /// غيّرها إلى true إذا تريد الشعارات ترجع.
    /// تنبيه: false تخفي كل الشعارات، حتى رسائل الأخطاء (مثل فشل التثبيت أو التصدير).
    private static let isEnabled = false

    @Published fileprivate(set) var message: String?

    private var window: BannerWindow?
    private var hideTask: Task<Void, Never>?

    /// Shows `text`. Pass `autoHide: nil` to keep it until the next call.
    func show(_ text: String, autoHide: TimeInterval? = 2.5) {
        guard Self.isEnabled else { return }
        hideTask?.cancel()
        installWindowIfNeeded()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            message = text
        }
        guard let autoHide else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(autoHide * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    func hide() {
        hideTask?.cancel()
        withAnimation(.easeInOut(duration: 0.25)) {
            message = nil
        }
    }

    private func installWindowIfNeeded() {
        guard window == nil else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            return
        }
        let newWindow = BannerWindow(windowScene: scene)
        newWindow.owner = self
        let host = UIHostingController(rootView: TopBannerHost(center: self))
        host.view.backgroundColor = .clear
        newWindow.rootViewController = host
        newWindow.backgroundColor = .clear
        newWindow.windowLevel = .alert + 1
        newWindow.isHidden = false
        window = newWindow
    }
}

/// Only the strip at the top (where the banner sits) receives touches, and
/// only while a banner is visible. Everything else passes through to the app.
private final class BannerWindow: UIWindow {
    weak var owner: TopBannerCenter?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard owner?.message != nil else { return nil }
        guard point.y <= safeAreaInsets.top + 100 else { return nil }
        return super.hitTest(point, with: event)
    }
}

private struct TopBannerHost: View {
    @ObservedObject var center: TopBannerCenter

    var body: some View {
        VStack(spacing: 0) {
            if let text = center.message {
                BannerCard(text: text) { center.hide() }
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct BannerCard: View {
    let text: String
    let onDismiss: () -> Void

    @State private var dragOffset: CGFloat = 0

    var body: some View {
        VStack(spacing: 2) {
            Text("iStore")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary)
            Text(text)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 0.5)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .offset(y: dragOffset)
        .contentShape(Rectangle())
        .onTapGesture { onDismiss() }
        .gesture(
            DragGesture()
                .onChanged { value in
                    // Follow the finger upward only; a small pull down is ignored.
                    dragOffset = min(0, value.translation.height)
                }
                .onEnded { value in
                    if value.translation.height < -20 || value.predictedEndTranslation.height < -60 {
                        onDismiss()
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            dragOffset = 0
                        }
                    }
                }
        )
    }
}
