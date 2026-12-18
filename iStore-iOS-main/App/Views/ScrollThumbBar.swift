import SwiftUI
import UIKit

// MARK: - Controller

/// Follows the vertical UIScrollView behind a SwiftUI ScrollView and drives a slim scroll bar:
/// - appears while the content scrolls (up or down)
/// - disappears 1 second after the finger leaves the screen and the scrolling stops
/// - long-press on the bar makes it thick, and it stays visible until the finger is released
/// - while held, dragging the bar scrolls the content
@MainActor
final class DetailScrollController: ObservableObject {
    @Published private(set) var thumbTop: CGFloat = 0
    @Published private(set) var thumbHeight: CGFloat = 0
    @Published private(set) var isVisible = false
    @Published private(set) var canScroll = false
    @Published private(set) var isHolding = false

    private weak var scrollView: UIScrollView?
    private var observations: [NSKeyValueObservation] = []
    private var hideTask: Task<Void, Never>?
    private var isTouching = false
    private var attachedAt = Date()
    private var lastOffsetY: CGFloat = 0

    // Geometry cached for dragging the thumb.
    private var trackHeight: CGFloat = 0
    private var scrollRange: CGFloat = 1
    private var minOffsetY: CGFloat = 0
    private var dragStartProgress: CGFloat = 0

    // MARK: Attach

    func attach(_ scrollView: UIScrollView) {
        guard self.scrollView !== scrollView else { return }
        self.scrollView = scrollView
        attachedAt = Date()
        lastOffsetY = scrollView.contentOffset.y
        observations = [
            scrollView.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.offsetChanged() }
            },
            scrollView.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.updateMetrics() }
            },
            scrollView.panGestureRecognizer.observe(\.state, options: [.new]) { [weak self] _, change in
                guard let state = change.newValue else { return }
                Task { @MainActor in self?.panStateChanged(state) }
            }
        ]
        updateMetrics()
    }

    // MARK: Showing / hiding

    private var isSettled: Bool { Date().timeIntervalSince(attachedAt) > 0.6 }

    private func offsetChanged() {
        guard let sv = scrollView else { return }
        let y = sv.contentOffset.y
        let moved = abs(y - lastOffsetY) > 0.5
        lastOffsetY = y
        updateMetrics()
        // Ignore the layout adjustments that happen right after the page opens.
        guard moved, isSettled else { return }
        show()
        scheduleHide()
    }

    private func panStateChanged(_ state: UIGestureRecognizer.State) {
        switch state {
        case .began, .changed:
            isTouching = true
            if isSettled {
                show()
                hideTask?.cancel()
            }
        case .ended, .cancelled, .failed:
            isTouching = false
            scheduleHide()
        default:
            break
        }
    }

    private func show() {
        if !isVisible { isVisible = true }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        guard isVisible, !isHolding, !isTouching else { return }
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, let self, !self.isHolding, !self.isTouching else { return }
            self.isVisible = false
        }
    }

    /// Called by the bar when the long-press starts / ends.
    func setHolding(_ holding: Bool) {
        guard holding != isHolding else { return }
        isHolding = holding
        if holding {
            hideTask?.cancel()
            show()
        } else {
            scheduleHide()
        }
    }

    // MARK: Metrics

    private func updateMetrics() {
        guard let sv = scrollView else { return }
        let inset = sv.adjustedContentInset
        let safe = sv.safeAreaInsets
        let viewport = sv.bounds.height
        let total = sv.contentSize.height + inset.top + inset.bottom
        let range = total - viewport

        guard viewport > 0, range > 1 else {
            if canScroll { canScroll = false }
            return
        }
        if !canScroll { canScroll = true }

        let top = safe.top + 2
        let track = max(1, viewport - top - safe.bottom - 2)
        let height = min(track, max(40, track * (viewport / total)))
        let progress = min(1, max(0, (sv.contentOffset.y + inset.top) / range))

        trackHeight = track
        scrollRange = range
        minOffsetY = -inset.top

        let newTop = top + progress * (track - height)
        if abs(newTop - thumbTop) > 0.01 { thumbTop = newTop }
        if abs(height - thumbHeight) > 0.01 { thumbHeight = height }
    }

    // MARK: Dragging the thumb

    func beginThumbDrag() {
        guard let sv = scrollView else { return }
        updateMetrics()
        dragStartProgress = min(1, max(0, (sv.contentOffset.y - minOffsetY) / scrollRange))
    }

    func dragThumb(by translation: CGFloat) {
        guard let sv = scrollView else { return }
        let travel = max(1, trackHeight - thumbHeight)
        let progress = min(1, max(0, dragStartProgress + translation / travel))
        sv.setContentOffset(
            CGPoint(x: sv.contentOffset.x, y: minOffsetY + progress * scrollRange),
            animated: false
        )
    }
}

// MARK: - Finds the UIScrollView behind a SwiftUI ScrollView

struct DetailScrollFinder: UIViewRepresentable {
    let controller: DetailScrollController

    func makeUIView(context: Context) -> FinderView {
        let view = FinderView()
        view.isUserInteractionEnabled = false
        view.controller = controller
        return view
    }

    func updateUIView(_ view: FinderView, context: Context) {
        view.controller = controller
        view.attachIfNeeded()
    }

    final class FinderView: UIView {
        weak var controller: DetailScrollController?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachIfNeeded()
        }

        func attachIfNeeded() {
            guard window != nil, let controller else { return }
            var current: UIView? = superview
            while let view = current {
                if let scrollView = view as? UIScrollView {
                    controller.attach(scrollView)
                    return
                }
                current = view.superview
            }
        }
    }
}

// MARK: - The bar

/// Slim bar on the physical left edge (same as the Apps list). Long-press it to make it thick
/// and drag to scroll; it stays on screen until the finger is released.
struct DetailScrollBar: View {
    @Environment(\.forgeTheme) private var T
    @ObservedObject var controller: DetailScrollController

    @GestureState private var isPressing = false
    @State private var dragStarted = false

    private let thinWidth: CGFloat = 3
    private let thickWidth: CGFloat = 9
    private let edgeGap: CGFloat = 3
    private let hitWidth: CGFloat = 26

    var body: some View {
        let shown = controller.isVisible && controller.canScroll
        let thick = controller.isHolding

        ZStack(alignment: .leading) {
            Capsule()
                .fill((T.isDark ? Color.white : Color.black).opacity(T.isDark ? 0.46 : 0.40))
                .frame(width: thick ? thickWidth : thinWidth, height: controller.thumbHeight)
                .padding(.leading, edgeGap)
                .animation(.spring(response: 0.25, dampingFraction: 0.78), value: thick)
        }
        .frame(width: hitWidth, height: controller.thumbHeight, alignment: .leading)
        .contentShape(Rectangle())
        .gesture(thumbGesture)
        .offset(y: controller.thumbTop)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(shown ? 1 : 0)
        .animation(.easeOut(duration: 0.25), value: shown)
        .allowsHitTesting(shown)
        .ignoresSafeArea()
        // The bar stays on the physical left in every language.
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: isPressing) { pressing in
            controller.setHolding(pressing)
            if pressing {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } else {
                dragStarted = false
            }
        }
    }

    /// Long press first (the bar becomes thick), then drag to scroll.
    private var thumbGesture: some Gesture {
        LongPressGesture(minimumDuration: 0.25)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .updating($isPressing) { value, state, _ in
                if case .second(true, _) = value { state = true }
            }
            .onChanged { value in
                guard case .second(true, let drag?) = value else { return }
                if !dragStarted {
                    dragStarted = true
                    controller.beginThumbDrag()
                }
                controller.dragThumb(by: drag.translation.height)
            }
            .onEnded { _ in
                dragStarted = false
            }
    }
}
